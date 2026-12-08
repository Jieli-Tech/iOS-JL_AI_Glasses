//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import Starscream
import os.log

/// 翻译流式管理器 — 封装火山引擎 SpeechTranslate WebSocket
/// 支持 ASR + 翻译：识别源语言并翻译为目标语言
class VolcesTranslateMgr: NSObject {

    // MARK: - Types

    /// 连接状态
    enum TranslateState: Equatable {
        case disconnected
        case connecting
        case connected
        case error(String)

        /// Helper: create error from any Error
        static func from(_ error: Error) -> TranslateState {
            .error(error.localizedDescription)
        }
    }

    typealias ResponseBlock = (SpeechTranslateResponse) -> Void

    // MARK: - Properties

    private(set) var state: TranslateState = .disconnected
    private var socket: WebSocket?
    private let signer = SpeechSigner()

    private var sourceLanguage: String = "zh"
    private var targetLanguages: [String] = ["en"]

    private var onResponse: ResponseBlock?
    private var onConnectionChange: ((TranslateState) -> Void)?

    // Retry
    private var retryCount = 0
    private let maxRetries = 3
    private var retryTimer: Timer?

    // MARK: - Public API

    /// 启动翻译连接（ASR + 翻译模式）
    /// - Parameters:
    ///   - sourceLanguage: 源语言代码（如 "zh", "en", "ja"）
    ///   - targetLanguages: 目标语言代码数组
    ///   - onResponse: 识别/翻译结果回调
    ///   - onConnectionChange: 连接状态变化回调
    func startTranslation(
        sourceLanguage: String,
        targetLanguages: [String],
        onResponse: @escaping ResponseBlock,
        onConnectionChange: @escaping (TranslateState) -> Void
    ) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguages = targetLanguages
        self.onResponse = onResponse
        self.onConnectionChange = onConnectionChange
        retryCount = 0
        connect()
    }

    /// 发送 PCM 音频数据
    func sendAudioData(_ pcmData: Data) {
        guard state == .connected else {
            os_log(.debug, "translate websocket is not connected, ignoring audio data")
            return
        }
        let pcmBase64 = pcmData.base64EncodedString()
        let json = "{\"AudioData\": \"\(pcmBase64)\"}"
        socket?.write(string: json)
    }

    /// 发送结束标记（触发服务端返回未确定文本的最终结果）
    func endAudioData() {
        guard state == .connected else { return }
        let json = "{\"End\": true}"
        socket?.write(string: json)
    }

    /// 停止并断开连接
    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        state = .disconnected
        socket?.disconnect()
        socket = nil
    }

    /// 切换翻译语言（发送新配置）
    func changeLanguage(source: String, targets: [String]) {
        sourceLanguage = source
        targetLanguages = targets
        guard state == .connected else { return }
        let cfg = configMessage()
        socket?.write(string: cfg)
    }

    // MARK: - Private

    private func connect() {
        state = .connecting
        onConnectionChange?(.connecting)

        guard let translationKey = KeyAuthManager.shared.translationKey else {
            let err = NSError(domain: "VolcesTranslateMgr", code: -1,
                              userInfo: [NSLocalizedDescriptionKey: "Missing translation credentials"])
            state = .error(err.localizedDescription)
            onConnectionChange?(.error(err.localizedDescription))
            return
        }

        do {
            let url = try signer.generateWebSocketURL(
                accessKey: translationKey.accessKey,
                secretKey: translationKey.secretKey
            )
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            socket = WebSocket(request: request)
            socket?.delegate = self
            socket?.connect()
        } catch {
            os_log(.error, "Failed to generate WebSocket URL: %{public}@", error.localizedDescription)
            let nsError = error as NSError
            state = .error(nsError.localizedDescription)
            onConnectionChange?(.error(nsError.localizedDescription))
        }
    }

    private func configMessage() -> String {
        let targetsJSON = targetLanguages.map { "\"\($0)\"" }.joined(separator: ",")
        return """
        {"Configuration": {"SourceLanguage": "\(sourceLanguage)", "TargetLanguages": [\(targetsJSON)]}}
        """
    }

    private func scheduleRetry() {
        guard retryCount < maxRetries else {
            os_log(.error, "Max retries reached, giving up")
            onConnectionChange?(.disconnected)
            return
        }
        let delay = pow(2.0, Double(retryCount))  // 1s, 2s, 4s
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.retryCount += 1
            self?.connect()
        }
    }
}

// MARK: - WebSocketDelegate

extension VolcesTranslateMgr: WebSocketDelegate {
    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected(let headers):
            state = .connected
            retryCount = 0
            os_log(.info, "translate websocket connected: %{public}@", headers.description)
            socket?.write(string: configMessage())
            onConnectionChange?(.connected)

        case .disconnected(let reason, let code):
            os_log(.info, "translate websocket disconnected: %{public}@ code: %d", reason, code)
            if code == 1000 {
                state = .disconnected
                onConnectionChange?(.disconnected)
            } else {
                scheduleRetry()
            }

        case .text(let string):
            guard let jsonData = string.data(using: .utf8) else { return }
            do {
                let response = try JSONDecoder().decode(SpeechTranslateResponse.self, from: jsonData)
                onResponse?(response)
            } catch {
                os_log(.error, "Failed to decode text response: %{public}@", error.localizedDescription)
            }

        case .binary(let data):
            if let response = try? JSONDecoder().decode(SpeechTranslateResponse.self, from: data) {
                onResponse?(response)
            } else if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data),
                      errorResponse.responseMetaData.error.code == kErrorCodeInternalError {
                os_log(.error, "volces translate error: %{public}@", errorResponse.responseMetaData.error.message)
                NotificationCenter.default.post(
                    name: NSNotification.Name("kNotificationVolcesTranslateError"),
                    object: nil
                )
            }

        case .cancelled:
            state = .disconnected
            onConnectionChange?(.disconnected)
            os_log(.info, "translate websocket cancelled")

        case .error(let error):
            let msg = error?.localizedDescription ?? "unknown"
            state = .error(msg)
            os_log(.error, "translate websocket error: %{public}@", msg)
            onConnectionChange?(.error(msg))

        case .peerClosed:
            state = .disconnected
            onConnectionChange?(.disconnected)

        case .ping, .pong, .viabilityChanged, .reconnectSuggested:
            break
        }
    }
}
