//
//  SimulInterpretMgr.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import Starscream
import os.log

/// AST 同声传译 2.0 WebSocket 管理器
/// 回调统一为 SpeechTranslateResponse，与 VolcesTranslateMgr 保持一致
class SimulInterpretMgr: NSObject {

    enum State: Equatable {
        case disconnected
        case connecting
        case sessionReady
        case error(String)
    }

    typealias ResponseBlock = (SpeechTranslateResponse) -> Void

    // MARK: - Properties

    private(set) var state: State = .disconnected
    private var socket: WebSocket?
    private var sessionId = ""

    private var onResponse: ResponseBlock?
    private var onStateChange: ((State) -> Void)?

    private(set) var accumulatedAudio = Data()

    private var retryCount = 0
    private let maxRetries = 3
    private var retryTimer: Timer?

    private var pendingSourceLang: String?
    private var pendingTargetLang: String?
    private var pendingMode: String?

    // 桥接用语言标识
    private var bridgeSourceLang = "zh"
    private var bridgeTargetLang = "en"

    // MARK: - Public API

    func start(
        sourceLanguage: String,
        targetLanguage: String,
        mode: String,
        onResponse: @escaping ResponseBlock,
        onStateChange: @escaping (State) -> Void
    ) {
        self.onResponse = onResponse
        self.onStateChange = onStateChange
        self.retryCount = 0
        self.accumulatedAudio.removeAll()

        self.pendingSourceLang = sourceLanguage
        self.pendingTargetLang = targetLanguage
        self.pendingMode = mode
        self.bridgeSourceLang = sourceLanguage
        self.bridgeTargetLang = targetLanguage

        guard let key = KeyAuthManager.shared.simulInterpretKey else {
            os_log(.error, "[SimulMgr] 缺少同传凭证")
            transition(.error("Missing simul interpretation credentials"))
            return
        }

        sessionId = UUID().uuidString
        let connectId = UUID().uuidString

        let urlString = "wss://openspeech.bytedance.com/api/v4/ast/v2/translate"
        guard let url = URL(string: urlString) else {
            os_log(.error, "[SimulMgr] 无效的 WebSocket URL")
            transition(.error("Invalid WebSocket URL"))
            return
        }

        os_log(.info, "[SimulMgr] ========== 开始连接 ==========")
        os_log(.info, "[SimulMgr] URL: %{public}@", urlString)
        os_log(.info, "[SimulMgr] SessionID: %{public}@", sessionId)
        os_log(.info, "[SimulMgr] Mode: %{public}@, Src: %{public}@ → Tgt: %{public}@", mode, sourceLanguage, targetLanguage)

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(key.appId, forHTTPHeaderField: "X-Api-App-Key")
        request.setValue(key.accessToken, forHTTPHeaderField: "X-Api-Access-Key")
        request.setValue(key.resourceId, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(connectId, forHTTPHeaderField: "X-Api-Connect-Id")

        os_log(.info, "[SimulMgr] Headers: AppKey=%@, AccessKey=%@***, ResourceId=%@, ConnectId=%@",
               key.appId, String(key.accessToken.prefix(8)), key.resourceId, connectId)

        transition(.connecting)

        socket = WebSocket(request: request)
        socket?.delegate = self
        socket?.connect()
    }

    func sendAudioData(_ pcmData: Data) {
        guard state == .sessionReady else {
            os_log(.debug, "[SimulMgr] 未就绪，忽略音频 %d bytes (state=%@)", pcmData.count, String(describing: state))
            return
        }
        let msg = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .taskRequest,
            sourceAudioData: pcmData
        )
        socket?.write(data: msg)
    }

    func stop() {
        os_log(.info, "[SimulMgr] → 发送 FinishSession")
        let finish = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .finishSession
        )
        socket?.write(data: finish)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            os_log(.info, "[SimulMgr] → 断开 WebSocket")
            self?.socket?.disconnect()
            self?.socket = nil
            self?.transition(.disconnected)
        }
    }

    // MARK: - Private

    private func sendStartSession() {
        guard let src = pendingSourceLang,
              let tgt = pendingTargetLang,
              let mode = pendingMode else {
            os_log(.error, "[SimulMgr] StartSession 参数缺失")
            return
        }

        let msg = ASTProtobuf.encodeTranslateRequest(
            sessionId: sessionId,
            event: .startSession,
            mode: mode,
            sourceLanguage: src,
            targetLanguage: tgt
        )
        os_log(.info, "[SimulMgr] → 发送 StartSession (mode=%@, %@→%@) protobuf: %d bytes",
               mode, src, tgt, msg.count)
        socket?.write(data: msg)
    }

    private func transition(_ newState: State) {
        state = newState
        os_log(.info, "[SimulMgr] 状态变更: %{public}@", String(describing: newState))
        onStateChange?(newState)
    }

    private func scheduleRetry() {
        guard retryCount < maxRetries else {
            os_log(.error, "[SimulMgr] 已达最大重试次数")
            transition(.disconnected)
            return
        }
        let delay = pow(2.0, Double(retryCount))
        os_log(.info, "[SimulMgr] %.0fs 后重试 (第 %d 次)", delay, retryCount + 1)
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.retryCount += 1
        }
    }

    // MARK: - Response Handling

    private func dispatchResponse(_ ast: ASTTranslateResponse) {
        // 字幕事件 → 桥接为 SpeechTranslateResponse → 回调上层
        if let speechResp = ASTToSpeechBridge.convert(ast, sourceLanguage: bridgeSourceLang, targetLanguage: bridgeTargetLang) {
            os_log(.info, "[SimulMgr] ◀ 桥接 lang=%@ definite=%d text='%@'",
                   speechResp.subtitle.language, speechResp.subtitle.definite ? 1 : 0, speechResp.subtitle.text)
            onResponse?(speechResp)
        }

        // 状态事件
        switch ast.event {
        case .sessionStarted:
            os_log(.info, "[SimulMgr] ★ 会话已就绪 (SessionStarted)")
            transition(.sessionReady)

        case .sessionFailed:
            let msg = ast.message.isEmpty ? "Session failed" : ast.message
            os_log(.error, "[SimulMgr] ★ 会话失败: %{public}@ (code=%d)", msg, ast.statusCode)
            transition(.error(msg))

        case .sessionFinished:
            os_log(.info, "[SimulMgr] ★ 会话结束 (SessionFinished)")

        case .ttsResponse:
            if !ast.data.isEmpty {
                accumulatedAudio.append(ast.data)
            }
            os_log(.info, "[SimulMgr] ◀ TTS 音频 %d bytes (累积 %d bytes)", ast.data.count, accumulatedAudio.count)

        default:
            os_log(.debug, "[SimulMgr] ◀ event=%d text='%@' data=%d bytes",
                   ast.event.rawValue, ast.text, ast.data.count)
        }
    }
}

// MARK: - WebSocketDelegate

extension SimulInterpretMgr: WebSocketDelegate {
    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected(let headers):
            os_log(.info, "[SimulMgr] ◉ WebSocket 已连接 (headers: %{public}@)", headers.description)
            retryCount = 0
            sendStartSession()

        case .disconnected(let reason, let code):
            os_log(.info, "[SimulMgr] ◉ WebSocket 断开: %{public}@ code=%d", reason, code)
            if code != 1000 {
                scheduleRetry()
            }

        case .binary(let data):
            let ast = ASTProtobuf.decodeTranslateResponse(from: data)
            os_log(.debug, "[SimulMgr] ◀ binary %d bytes → event=%d text='%@'",
                   data.count, ast.event.rawValue, ast.text)
            dispatchResponse(ast)

        case .text(let string):
            if let data = string.data(using: .utf8) {
                let ast = ASTProtobuf.decodeTranslateResponse(from: data)
                dispatchResponse(ast)
            }

        case .cancelled:
            os_log(.info, "[SimulMgr] ◉ WebSocket 取消")
            transition(.disconnected)

        case .error(let error):
            let msg = error?.localizedDescription ?? "unknown"
            os_log(.error, "[SimulMgr] ◉ WebSocket 错误: %{public}@", msg)
            transition(.error(msg))

        case .peerClosed:
            os_log(.info, "[SimulMgr] ◉ 服务端关闭连接")
            transition(.disconnected)

        case .ping, .pong, .viabilityChanged, .reconnectSuggested:
            break
        }
    }
}

// MARK: - Hex Helper

private extension Data {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
