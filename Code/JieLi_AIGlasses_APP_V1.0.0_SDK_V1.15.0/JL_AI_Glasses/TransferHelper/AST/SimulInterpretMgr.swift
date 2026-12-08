//
//  SimulInterpretMgr.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import Starscream
import JLLogHelper

/// AST 同声传译 2.0 WebSocket 管理器
class SimulInterpretMgr: NSObject {

    enum State: Equatable {
        case disconnected
        case connecting
        case sessionReady
        case error(String)
    }

    typealias ResponseBlock = (SpeechTranslateResponse) -> Void
    typealias TTSBlock = (Data) -> Void

    // MARK: - Properties

    private(set) var state: State = .disconnected
    private var socket: WebSocket?
    private var sessionId = ""

    private var onResponse: ResponseBlock?
    private var onStateChange: ((State) -> Void)?
    private var onTTSData: TTSBlock?
    private var onTTSSentenceEnd: (() -> Void)?

    private(set) var accumulatedAudio = Data()

    /// sessionReady 前收到的 PCM 缓存（避免启动窗口丢帧触发 AudioSendSlow）
    private var pendingAudio = Data()
    /// 最多缓存约 3 秒 PCM（16k/16bit/mono）
    private let maxPendingAudioBytes = 16000 * 2 * 3

    private var retryCount = 0
    private let maxRetries = 3
    private var retryTimer: Timer?

    private var pendingSourceLang: String?
    private var pendingTargetLang: String?
    private var pendingMode: String?

    private var bridgeSourceLang = "zh"
    private var bridgeTargetLang = "en"

    private var sendAudioCount = 0

    // MARK: - Public API

    func start(
        sourceLanguage: String,
        targetLanguage: String,
        mode: String,
        onResponse: @escaping ResponseBlock,
        onStateChange: @escaping (State) -> Void,
        onTTSData: TTSBlock? = nil,
        onTTSSentenceEnd: (() -> Void)? = nil
    ) {
        self.onResponse = onResponse
        self.onStateChange = onStateChange
        self.onTTSData = onTTSData
        self.onTTSSentenceEnd = onTTSSentenceEnd
        self.retryCount = 0
        self.accumulatedAudio.removeAll()
        self.pendingAudio.removeAll()
        self.sendAudioCount = 0

        self.pendingSourceLang = sourceLanguage
        self.pendingTargetLang = targetLanguage
        self.pendingMode = mode
        self.bridgeSourceLang = sourceLanguage
        self.bridgeTargetLang = targetLanguage

        guard let key = TranslateKeyManager.shared.simulInterpretKey else {
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] 缺少同传凭证")
            transition(.error("Missing simul interpretation credentials"))
            return
        }

        sessionId = UUID().uuidString
        let connectId = UUID().uuidString

        let urlString = "wss://openspeech.bytedance.com/api/v4/ast/v2/translate"
        guard let url = URL(string: urlString) else {
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] 无效的 WebSocket URL")
            transition(.error("Invalid WebSocket URL"))
            return
        }

        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🚀 开始连接, SessionID: \(sessionId), Mode: \(mode), \(sourceLanguage)→\(targetLanguage)")

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(key.appId, forHTTPHeaderField: "X-Api-App-Key")
        request.setValue(key.accessToken, forHTTPHeaderField: "X-Api-Access-Key")
        request.setValue(key.resourceId, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(connectId, forHTTPHeaderField: "X-Api-Connect-Id")

        transition(.connecting)

        socket = WebSocket(request: request)
        socket?.delegate = self
        socket?.connect()
    }

    func sendAudioData(_ pcmData: Data) {
        guard !pcmData.isEmpty else { return }
        switch state {
        case .sessionReady:
            writeAudio(pcmData)
        case .connecting:
            // 服务端 StartSession 未就绪前先缓存，避免丢帧
            if pendingAudio.count < maxPendingAudioBytes {
                pendingAudio.append(pcmData)
            }
        default:
            break
        }
    }

    func stop() {
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] ⏹ 发送 FinishSession")
        let finish = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .finishSession
        )
        let oldSocket = socket
        socket?.write(data: finish)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak oldSocket] in
            oldSocket?.disconnect()
        }
        transition(.disconnected)
    }

    // MARK: - Private

    private func writeAudio(_ pcmData: Data) {
        let msg = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .taskRequest,
            sourceAudioData: pcmData
        )
        socket?.write(data: msg)
        sendAudioCount += 1
        if sendAudioCount % 50 == 1 {
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🎙 发送音频块#\(sendAudioCount) size=\(pcmData.count)")
        }
    }

    private func flushPendingAudio() {
        guard !pendingAudio.isEmpty else { return }
        let data = pendingAudio
        pendingAudio.removeAll()
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] ⏳ 补齐启动窗口缓存音频 \(data.count)bytes")
        writeAudio(data)
    }

    private func sendStartSession() {
        guard let src = pendingSourceLang,
              let tgt = pendingTargetLang,
              let mode = pendingMode else {
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] StartSession 参数缺失")
            return
        }

        let speakerId = ASTSpeakerConfig.speakerId(for: tgt)
        let msg = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .startSession,
            mode: mode,
            sourceLanguage: src,
            targetLanguage: tgt,
            speakerId: speakerId
        )
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 📤 发送 StartSession mode=\(mode) \(src)→\(tgt) speaker=\(speakerId ?? "default") protobuf: \(msg.count) bytes")
        socket?.write(data: msg)
    }

    private func transition(_ newState: State) {
        state = newState
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🔄 状态变更: \(String(describing: newState))")
        onStateChange?(newState)
    }

    private func scheduleRetry() {
        guard retryCount < maxRetries else {
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] 已达最大重试次数")
            transition(.disconnected)
            return
        }
        let delay = pow(2.0, Double(retryCount))
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] \(delay)s 后重试 (第 \(retryCount + 1) 次)")
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.retryCount += 1
        }
    }

    // MARK: - Response Handling

    private func dispatchResponse(_ ast: ASTTranslateResponse) {
        JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 📥 事件 event=\(ast.event.rawValue) text=\(ast.text.prefix(20)) start=\(ast.startTime) end=\(ast.endTime)")
        if let speechResp = ASTToSpeechBridge.convert(ast, sourceLanguage: bridgeSourceLang, targetLanguage: bridgeTargetLang) {
            onResponse?(speechResp)
        }

        switch ast.event {
        case .sessionStarted:
            transition(.sessionReady)
            flushPendingAudio()
        case .sessionFailed:
            let msg = ast.message.isEmpty ? "Session failed" : ast.message
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] ❌ 会话失败: \(msg)")
            transition(.error(msg))
        case .sessionFinished:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 会话结束")
        case .ttsSentenceStart:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🎵 TTS 句子开始")
        case .ttsResponse:
            if !ast.data.isEmpty {
                accumulatedAudio.append(ast.data)
                onTTSData?(ast.data)
            }
        case .ttsSentenceEnd:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🎵 TTS 句子结束")
            onTTSSentenceEnd?()
        default:
            break
        }
    }
}

// MARK: - WebSocketDelegate

extension SimulInterpretMgr: WebSocketDelegate {
    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] ✅ WebSocket 已连接")
            retryCount = 0
            sendStartSession()

        case .disconnected(let reason, let code):
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 🔌 WebSocket 断开: \(reason) code=\(code)")
            if code != 1000 {
                scheduleRetry()
            }

        case .binary(let data):
            let ast = ASTProtobuf.decodeTranslateResponse(from: data)
            dispatchResponse(ast)

        case .text(let string):
            if let data = string.data(using: .utf8) {
                let ast = ASTProtobuf.decodeTranslateResponse(from: data)
                dispatchResponse(ast)
            }

        case .cancelled:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] WebSocket 取消")
            transition(.disconnected)

        case .error(let error):
            let msg = error?.localizedDescription ?? "unknown"
            JLLogManager.logLevel(.ERROR, content: "[SimulMgr] ❌ WebSocket 错误: \(msg)")
            transition(.error(msg))

        case .peerClosed:
            JLLogManager.logLevel(.DEBUG, content: "[SimulMgr] 服务端关闭连接")
            transition(.disconnected)

        case .ping, .pong, .viabilityChanged, .reconnectSuggested:
            break
        }
    }
}
