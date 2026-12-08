//
//  ChatVolcTTSClient.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift
import Starscream

/// 火山引擎 TTS v3 WebSocket 单向流式客户端
final class ChatVolcTTSClient: ChatTTSService {

    private static let endpoint = "wss://openspeech.bytedance.com/api/v3/tts/unidirectional/stream"

    /// 凭证提供者：每次合成时实时读取，避免长期持有构建期的旧快照
    private let keyProvider: () -> TranslateKeyManager.TTSKey?
    private var socket: WebSocket?
    /// 当前等待音频的合成订阅
    private var currentSubject: PublishSubject<ChatTTSChunk>?
    private var isConnected = false

    // MARK: - 初始化

    init(keyProvider: @escaping () -> TranslateKeyManager.TTSKey? = { TranslateKeyManager.shared.currentTTSKey() }) {
        self.keyProvider = keyProvider
    }

    // MARK: - ChatTTSService

    func synthesize(text: String, config: ChatConfig.TTS) -> Observable<ChatTTSChunk> {
        let subject = PublishSubject<ChatTTSChunk>()
        guard let apiKey = keyProvider()?.apiKey, !apiKey.isEmpty else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] 缺少 TTS 凭证")
            subject.onNext(ChatTTSChunk(kind: .failed(message: "missing TTS key")))
            subject.onCompleted()
            return subject.asObservable()
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 发起合成 text.len=\(text.count) resourceId=\(config.resourceId) voiceType=\(config.voiceType) format=\(config.format) sampleRate=\(config.sampleRate) bitRate=\(config.bitRate) channel=\(config.channel) languageDetector=\(config.enableLanguageDetector) explicitLanguage=\(config.explicitLanguage)")
        ensureConnected(apiKey: apiKey, resourceId: config.resourceId)

        let payload = Self.makeSendTextPayload(text: text, config: config)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 已构造 SendText payload.len=\(payload.count) text=\(String(text.prefix(60)))")
        let frame = ChatTTSFrameCodec.encodeClientSendText(payload: payload)
        currentSubject = subject
        if isConnected {
            socket?.write(data: frame)
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 已发送合成请求 text.len=\(text.count)")
        } else {
            // 连接就绪后由 connected 回调发送；此处先缓存
            pendingPayload = frame
        }
        return subject.asObservable()
    }

    func cancelCurrent() {
        currentSubject?.onCompleted()
        currentSubject = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 已取消当前合成")
    }

    func close() {
        cancelCurrent()
        sendFinishConnection()
        socket?.disconnect()
        socket = nil
        isConnected = false
    }

    // MARK: - 连接

    private var pendingPayload: Data?

    private func ensureConnected(apiKey: String, resourceId: String) {
        if socket != nil && isConnected {
            return
        }
        guard let endpointURL = URL(string: Self.endpoint) else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] 无效 TTS 接入点")
            return
        }
        var request = URLRequest(url: endpointURL)
        request.timeoutInterval = 15
        request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue(resourceId, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")
        let ws = WebSocket(request: request)
        ws.delegate = self
        socket = ws
        ws.connect()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 正在连接 \(Self.endpoint) resourceId=\(resourceId) apiKey.len=\(apiKey.count)")
    }

    private func sendFinishConnection() {
        guard let socket = socket else { return }
        socket.write(data: ChatTTSFrameCodec.encodeFinishConnection())
    }

    // MARK: - 请求构造

    private static func makeSendTextPayload(text: String, config: ChatConfig.TTS) -> Data {
        let additionsObject: [String: Any] = [
            "enable_language_detector": config.enableLanguageDetector,
            "explicit_language": config.explicitLanguage
        ]
        let additionsString: String
        if let additionsData = try? JSONSerialization.data(withJSONObject: additionsObject, options: []),
           let jsonString = String(data: additionsData, encoding: .utf8) {
            additionsString = jsonString
        } else {
            additionsString = ""
        }
        let body: [String: Any] = [
            "user": ["uid": "jl_ai_glasses_ios"],
            "req_params": [
                "text": text,
                "speaker": config.voiceType,
                "audio_params": [
                    "format": config.format,
                    "sample_rate": config.sampleRate,
                    "bit_rate": config.bitRate,
                    "channel": config.channel,
                    "disable_default_bit_rate": true
                ],
                "additions": additionsString
            ]
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
}

// MARK: - WebSocketDelegate

extension ChatVolcTTSClient: WebSocketDelegate {

    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected:
            isConnected = true
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 已连接")
            if let pending = pendingPayload {
                pendingPayload = nil
                socket?.write(data: pending)
            }
        case .disconnected(let reason, let code):
            isConnected = false
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 已断开 reason=\(reason) code=\(code)")
            if let subject = currentSubject {
                subject.onNext(ChatTTSChunk(kind: .failed(message: "disconnected")))
                subject.onCompleted()
                currentSubject = nil
            }
        case .binary(let data):
            handleBinary(data)
        case .error(let error):
            JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] WebSocket 错误: \(error?.localizedDescription ?? "unknown")")
            if let subject = currentSubject {
                subject.onNext(ChatTTSChunk(kind: .failed(message: error?.localizedDescription ?? "ws error")))
                subject.onCompleted()
                currentSubject = nil
            }
        default:
            break
        }
    }

    private func handleBinary(_ data: Data) {
        guard let frame = ChatTTSFrameCodec.decode(data) else {
            JLLogManager.logLevel(.WARN, content: "[AIChatTTS] 无法解析响应帧 \(Self.describeFramePayload(data))")
            return
        }
        switch frame.kind {
        case .sentenceStart:
            currentSubject?.onNext(ChatTTSChunk(kind: .sentenceStart))
        case .audio:
            if !frame.payload.isEmpty {
                currentSubject?.onNext(ChatTTSChunk(kind: .audio(frame.payload)))
            }
        case .sentenceEnd:
            currentSubject?.onNext(ChatTTSChunk(kind: .sentenceEnd))
        case .sessionFinished:
            let meta = Self.parseSessionMeta(frame.payload)
            currentSubject?.onNext(ChatTTSChunk(kind: .finished(statusCode: meta.statusCode, message: meta.message)))
            currentSubject?.onCompleted()
            currentSubject = nil
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 合成完成 statusCode=\(meta.statusCode) message=\(meta.message)")
        case .connectionFinished:
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 连接已结束")
        case .error:
            JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] 错误帧 \(Self.describeFramePayload(frame.payload))")
            currentSubject?.onNext(ChatTTSChunk(kind: .failed(message: "server error")))
            currentSubject?.onCompleted()
            currentSubject = nil
        }
    }

    private static func parseSessionMeta(_ data: Data) -> (statusCode: Int, message: String) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (0, "")
        }
        return (json["status_code"] as? Int ?? 0, json["message"] as? String ?? "")
    }

    private static func describeFramePayload(_ data: Data) -> String {
        let hex = data.map { String(format: "%02x", $0) }.joined()
        let utf8 = String(data: data, encoding: .utf8) ?? "<non-utf8>"
        if let object = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: .prettyPrinted),
           let prettyString = String(data: pretty, encoding: .utf8) {
            return "len=\(data.count) hex=\(hex) utf8=\(utf8) json=\(prettyString)"
        }
        return "len=\(data.count) hex=\(hex) utf8=\(utf8)"
    }
}

// MARK: - 二进制帧编解码

enum ChatTTSFrameCodec {

    // 事件号
    static let eventSessionFinished: UInt32 = 152
    static let eventTTSSentenceStart: UInt32 = 350
    static let eventTTSSentenceEnd: UInt32 = 351
    static let eventTTSResponse: UInt32 = 352
    static let eventConnectionFinished: UInt32 = 52

    /// 客户端 SendText 帧：header(4B) + uint32BE(payloadLen) + payload
    static func encodeClientSendText(payload: Data) -> Data {
        var frame = Data([0x11, 0x10, 0x10, 0x00])
        frame.append(uint32BE(UInt32(payload.count)))
        frame.append(payload)
        return frame
    }

    /// 客户端 FinishConnection 帧
    static func encodeFinishConnection() -> Data {
        var frame = Data([0x11, 0x14, 0x10, 0x00])
        let emptyJSON = Data("{}".utf8)
        frame.append(uint32BE(UInt32(emptyJSON.count)))
        frame.append(emptyJSON)
        return frame
    }

    static func decode(_ data: Data) -> ChatTTSDecodedFrame? {
        guard data.count >= 4 else { return nil }
        let flags = data[1] & 0x0F
        // 错误帧：Byte1 高 4 位为 0xF
        if (data[1] & 0xF0) == 0xF0 {
            guard data.count >= 8 else { return nil }
            return ChatTTSDecodedFrame(kind: .error, sessionId: "", payload: data)
        }
        // 常规事件帧：需要 event number（flags bit2）
        guard flags & 0x04 != 0, data.count >= 12 else { return nil }
        let event = readUInt32BE(data, offset: 4)
        let sessionIdLength = Int(readUInt32BE(data, offset: 8))
        let sessionIdStart = 12
        guard data.count >= sessionIdStart + sessionIdLength + 4 else { return nil }
        let sessionIdData = data.subdata(in: sessionIdStart..<(sessionIdStart + sessionIdLength))
        let payloadLengthOffset = sessionIdStart + sessionIdLength
        let payloadLength = Int(readUInt32BE(data, offset: payloadLengthOffset))
        let payloadStart = payloadLengthOffset + 4
        guard data.count >= payloadStart + payloadLength else { return nil }
        let payload = data.subdata(in: payloadStart..<(payloadStart + payloadLength))
        let sessionId = String(data: sessionIdData, encoding: .utf8) ?? ""

        let kind: ChatTTSDecodedFrame.Kind
        switch event {
        case eventTTSSentenceStart:
            kind = .sentenceStart
        case eventTTSSentenceEnd:
            kind = .sentenceEnd
        case eventTTSResponse:
            kind = .audio
        case eventSessionFinished:
            kind = .sessionFinished
        case eventConnectionFinished:
            kind = .connectionFinished
        default:
            kind = .error
        }
        return ChatTTSDecodedFrame(kind: kind, sessionId: sessionId, payload: payload)
    }

    // MARK: - 工具

    static func uint32BE(_ value: UInt32) -> Data {
        var v = value.bigEndian
        return Data(bytes: &v, count: 4)
    }

    static func readUInt32BE(_ data: Data, offset: Int) -> UInt32 {
        guard data.count >= offset + 4 else { return 0 }
        var value: UInt32 = 0
        for index in 0..<4 {
            value = (value << 8) | UInt32(data[offset + index])
        }
        return value
    }
}

/// 解码后的 TTS 响应帧
struct ChatTTSDecodedFrame {

    enum Kind {
        case sentenceStart
        case sentenceEnd
        case audio
        case sessionFinished
        case connectionFinished
        case error
    }

    let kind: Kind
    let sessionId: String
    let payload: Data
}
