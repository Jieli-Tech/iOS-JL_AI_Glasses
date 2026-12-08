//
//  StreamingASRMgr.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import Starscream
import JLLogHelper

/// 大模型 ASR 单向流式 WebSocket 管理器（SAUC 二进制协议）
final class StreamingASRMgr: NSObject {

    enum State: Equatable {
        case disconnected
        case connecting
        case sessionReady
        case error(String)
    }

    typealias ResultBlock = (ASRResult) -> Void

    private(set) var state: State = .disconnected
    private var socket: WebSocket?
    private var config: StreamingASRConfig?

    private var onResult: ResultBlock?
    private var onStateChange: ((State) -> Void)?

    /// sessionReady 前收到的 PCM 缓存
    private var pendingAudio = Data()
    /// sessionReady 前最多缓存 30 秒 PCM（连续灌入时避免连接建立期间丢音频）
    private let maxPendingAudioBytes = 16000 * 2 * 30

    /// 会话就绪前收到的断句请求：挂起到会话就绪、缓存音频补齐后再发负包
    private var pendingFinish = false
    /// 本轮是否已发送末包：断句与设备停止事件会各触发一次 finish，重复发送无意义
    private var hasSentLastPacket = false

    private var retryCount = 0
    private var responseLogCount = 0
    private var finalLogCount = 0
    private let maxRetries = 3
    private var retryTimer: Timer?

    // MARK: - 链路性能统计（区分线程调度与网络/服务端滞后）

    private var metricsStartTime: CFAbsoluteTime = 0
    private var sentAudioBytes = 0
    private var sentAudioChunks = 0
    private var maxWriteCostMs = 0.0
    private var lastServerFrameTime: CFAbsoluteTime = 0
    private var serverFrameCount = 0
    private var lastAckAudioMs = 0
    private var maxServerGapMs = 0.0

    /// 服务端「未收到音频」错误码
    private static let noAudioReceivedCode = 45000002

    // MARK: - Public

    func start(
        config: StreamingASRConfig,
        onResult: @escaping ResultBlock,
        onStateChange: @escaping (State) -> Void
    ) {
        self.config = config
        self.onResult = onResult
        self.onStateChange = onStateChange
        self.retryCount = 0
        self.responseLogCount = 0
        self.finalLogCount = 0
        self.pendingAudio.removeAll()
        self.pendingFinish = false
        self.hasSentLastPacket = false
        self.metricsStartTime = CFAbsoluteTimeGetCurrent()
        self.sentAudioBytes = 0
        self.sentAudioChunks = 0
        self.maxWriteCostMs = 0
        self.lastServerFrameTime = 0
        self.serverFrameCount = 0
        self.lastAckAudioMs = 0
        self.maxServerGapMs = 0

        guard let key = TranslateKeyManager.shared.asrKey else {
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] 缺少 ASR 凭证")
            transition(.error("Missing ASR credentials"))
            return
        }

        guard let url = URL(string: config.endpoint.wsURL) else {
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] 无效的 WebSocket URL")
            transition(.error("Invalid WebSocket URL"))
            return
        }

        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 🚀 连接 \(config.endpoint.rawValue), resource=\(key.resourceId)")

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(key.apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue(key.resourceId, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")
        request.setValue("-1", forHTTPHeaderField: "X-Api-Sequence")
        if !key.appId.isEmpty {
            request.setValue(key.appId, forHTTPHeaderField: "X-Api-App-Id")
        }

        transition(.connecting)

        socket = WebSocket(request: request)
        socket?.delegate = self
        socket?.connect()
    }

    func sendAudio(_ pcmData: Data) {
        guard !pcmData.isEmpty else { return }
        switch state {
        case .sessionReady:
            writeAudio(pcmData)
        case .connecting:
            if pendingAudio.count < maxPendingAudioBytes {
                pendingAudio.append(pcmData)
            }
        default:
            break
        }
    }

    func finish() {
        switch state {
        case .sessionReady:
            sendLastPacket()
        case .connecting:
            // 握手未完成时写入会被底层直接丢弃，挂起到会话就绪、缓存音频补齐后再补发
            pendingFinish = true
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ⏹ 会话未就绪，负包挂起待发")
        default:
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ⏹ 会话未就绪，忽略负包")
        }
    }

    func cancel() {
        retryTimer?.invalidate()
        retryTimer = nil
        pendingFinish = false
        hasSentLastPacket = false
        pendingAudio.removeAll()
        socket?.disconnect()
        socket = nil
        transition(.disconnected)
    }

    // MARK: - Private

    private func writeAudio(_ pcmData: Data) {
        let frame = SAUCBinaryProtocol.encodeAudioOnly(pcmData, isLast: false)
        let writeStart = CFAbsoluteTimeGetCurrent()
        socket?.write(data: frame)
        let writeCostMs = (CFAbsoluteTimeGetCurrent() - writeStart) * 1000
        sentAudioBytes += pcmData.count
        sentAudioChunks += 1
        maxWriteCostMs = max(maxWriteCostMs, writeCostMs)
        if writeCostMs > 50 {
            JLLogManager.logLevel(.WARN, content: "[ASRMgr] socket.write 耗时 \(String(format: "%.1f", writeCostMs))ms chunks=\(sentAudioChunks)")
        }
        if sentAudioChunks % 100 == 0 {
            let sentSeconds = Double(sentAudioBytes) / 32000
            let elapsed = CFAbsoluteTimeGetCurrent() - metricsStartTime
            let speed = elapsed > 0 ? sentSeconds / elapsed : 0
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 发送统计 chunks=\(sentAudioChunks) sentAudio=\(String(format: "%.1f", sentSeconds))s elapsed=\(String(format: "%.1f", elapsed))s speed=\(String(format: "%.2f", speed))x maxWriteMs=\(String(format: "%.1f", maxWriteCostMs))")
        }
    }

    /// 发送负包（末包）：服务端据此收口并回定稿结果
    ///
    /// 断开延迟留 1.5s，保证「由负包触发定稿」时服务端有时间把结果回传。
    private func sendLastPacket() {
        guard !hasSentLastPacket else {
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ⏹ 末包已发送，忽略重复请求")
            return
        }
        hasSentLastPacket = true
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ⏹ 发送负包")
        let last = SAUCBinaryProtocol.encodeAudioOnly(Data(), isLast: true)
        socket?.write(data: last)

        let oldSocket = socket
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak oldSocket] in
            oldSocket?.disconnect()
        }
    }

    private func sendStartRequest() {
        guard let config = config else {
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] 缺少配置")
            return
        }
        let json = buildStartJSON(config)
        if let jsonString = String(data: json, encoding: .utf8) {
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 📤 full client request JSON: \(jsonString)")
        }
        let frame = SAUCBinaryProtocol.encodeFullClientJSON(json)
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 📤 发送 full client request \(json.count) bytes")
        socket?.write(data: frame)
    }

    private func buildStartJSON(_ config: StreamingASRConfig) -> Data {
        var request: [String: Any] = [
            "model_name": "bigmodel",
            "enable_itn": config.enableITN,
            "enable_punc": config.enablePunc,
            "enable_ddc": config.enableDDC,
            "show_utterances": config.showUtterances,
            "result_type": config.resultType.rawValue
        ]
        if config.enableSpeakerInfo {
            request["enable_speaker_info"] = true
        }
        if config.enableNonstream {
            request["enable_nonstream"] = true
        }
        if config.enableAgeDetection {
            request["enable_age_detection"] = true
        }
        if !config.ssdVersion.isEmpty {
            request["ssd_version"] = config.ssdVersion
        }
        if config.endWindowSize > 0 {
            request["end_window_size"] = config.endWindowSize
        }
        if config.forceToSpeechTime > 0 {
            request["force_to_speech_time"] = config.forceToSpeechTime
        }
        if config.vadSegmentDuration > 0 {
            request["vad_segment_duration"] = config.vadSegmentDuration
        }
        if !config.hotwords.isEmpty {
            let words = config.hotwords.map { ["word": $0] }
            if let contextData = try? JSONSerialization.data(withJSONObject: ["hotwords": words], options: []),
               let contextString = String(data: contextData, encoding: .utf8) {
                request["corpus"] = ["context": contextString]
            }
        }

        let audio: [String: Any] = [
            "format": config.format,
            "rate": config.sampleRate,
            "bits": config.bits,
            "channel": config.channels,
            "language": config.language
        ]
        let user: [String: Any] = [
            "uid": "jl_asr_ios",
            "did": "ios",
            "platform": "iOS"
        ]
        let body: [String: Any] = [
            "user": user,
            "audio": audio,
            "request": request
        ]
        return (try? JSONSerialization.data(withJSONObject: body, options: [])) ?? Data()
    }

    private func transition(_ newState: State) {
        state = newState
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 🔄 状态: \(String(describing: newState))")
        onStateChange?(newState)
    }

    private func scheduleRetry() {
        guard retryCount < maxRetries else {
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] 已达最大重试次数")
            transition(.disconnected)
            return
        }
        let delay = pow(2.0, Double(retryCount))
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] \(delay)s 后重试 (第 \(retryCount + 1) 次)")
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self, let config = self.config else { return }
            self.retryCount += 1
            self.start(config: config, onResult: self.onResult ?? { _ in }, onStateChange: self.onStateChange ?? { _ in })
        }
    }

    private func flushPendingAudio() {
        guard !pendingAudio.isEmpty else { return }
        let data = pendingAudio
        pendingAudio.removeAll()
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ⏳ 补齐启动窗口缓存音频 \(data.count) bytes")
        writeAudio(data)
    }

    /// 握手完成：发起会话 → 补发连接期间缓存的音频 → 若此前已断句，再补发负包
    private func handleConnected() {
        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] ✅ WebSocket 已连接")
        retryCount = 0
        sendStartRequest()
        transition(.sessionReady)
        flushPendingAudio()
        if pendingFinish {
            pendingFinish = false
            sendLastPacket()
        }
    }

    private func handleServerFrame(_ frame: SAUCFrame) {
        switch frame.messageType {
        case SAUCBinaryProtocol.fullServerResponse:
            let isFinal = (frame.flags == 0x2) || (frame.flags == 0x3)
            if let result = ASRResultParser.parse(data: frame.payload, isFinal: isFinal) {
                if result.text.isEmpty && result.utterances.isEmpty {
                    // 控制帧，忽略
                } else {
                    if responseLogCount < 8 {
                        responseLogCount += 1
                        if let raw = String(data: frame.payload, encoding: .utf8) {
                            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 📥 原始响应#\(responseLogCount): \(raw)")
                        }
                        let speakers = result.utterances.map { $0.speaker ?? "nil" }
                        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 🗣 解析结果#\(responseLogCount): speakers=\(speakers) texts=\(result.utterances.map { $0.text.prefix(12) })")
                    }

                    let hasDefinite = result.utterances.contains { $0.definite }
                    if (hasDefinite || isFinal), finalLogCount < 20 {
                        finalLogCount += 1
                        if let raw = String(data: frame.payload, encoding: .utf8) {
                            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 🏁 定稿响应#\(finalLogCount) isFinal=\(isFinal): \(raw)")
                        }
                    }

                    // 服务端进度与响应间隔：用于区分网络/服务端滞后与本地线程调度
                    let now = CFAbsoluteTimeGetCurrent()
                    if lastServerFrameTime > 0 {
                        let gapMs = (now - lastServerFrameTime) * 1000
                        maxServerGapMs = max(maxServerGapMs, gapMs)
                        if gapMs > 2000 {
                            let sentMs = sentAudioBytes / 32
                            JLLogManager.logLevel(.WARN, content: "[ASRMgr] 服务端响应间隔 \(String(format: "%.0f", gapMs))ms ackAudio=\(lastAckAudioMs)ms sentAudio=\(sentMs)ms")
                        }
                    }
                    lastServerFrameTime = now
                    serverFrameCount += 1
                    if result.audioDurationMs > 0 {
                        lastAckAudioMs = result.audioDurationMs
                    }
                    if serverFrameCount % 20 == 0 {
                        let sentMs = sentAudioBytes / 32
                        let lagMs = max(0, sentMs - lastAckAudioMs)
                        JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 服务端进度 frames=\(serverFrameCount) ackAudio=\(lastAckAudioMs)ms sentAudio=\(sentMs)ms lag=\(lagMs)ms maxGap=\(String(format: "%.0f", maxServerGapMs))ms")
                    }

                    onResult?(result)
                }
            }
        case SAUCBinaryProtocol.errorResponse:
            let message = String(data: frame.payload, encoding: .utf8) ?? ""
            let code = frame.errorCode ?? 0
            // 「无音频可识别」是本轮没有有效人声时的正常收口，不作为错误上报
            if code == Self.noAudioReceivedCode {
                JLLogManager.logLevel(.WARN, content: "[ASRMgr] 本轮无有效音频，服务端未返回识别结果")
                transition(.disconnected)
                return
            }
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] ❌ 服务端错误 code=\(code) msg=\(message)")
            transition(.error(message.isEmpty ? "ASR server error \(code)" : message))
        default:
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 忽略帧 type=\(frame.messageType) flags=\(frame.flags)")
        }
    }
}

// MARK: - WebSocketDelegate

extension StreamingASRMgr: WebSocketDelegate {
    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected:
            handleConnected()

        case .disconnected(let reason, let code):
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 🔌 WebSocket 断开: \(reason) code=\(code)")
            if code != 1000 {
                scheduleRetry()
            }

        case .binary(let data):
            guard let frame = SAUCBinaryProtocol.parseServerFrame(data) else {
                JLLogManager.logLevel(.ERROR, content: "[ASRMgr] 帧解析失败（可能为 gzip）")
                return
            }
            handleServerFrame(frame)

        case .text(let string):
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 收到文本帧: \(String(string.prefix(200)))")

        case .cancelled:
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] WebSocket 取消")
            transition(.disconnected)

        case .error(let error):
            let msg = error?.localizedDescription ?? "unknown"
            JLLogManager.logLevel(.ERROR, content: "[ASRMgr] ❌ WebSocket 错误: \(msg)")
            transition(.error(msg))

        case .peerClosed:
            JLLogManager.logLevel(.DEBUG, content: "[ASRMgr] 服务端关闭连接")
            transition(.disconnected)

        case .ping, .pong, .viabilityChanged, .reconnectSuggested:
            break
        }
    }
}
