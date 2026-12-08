//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import Starscream

/// 文本翻译协议 — 将原文文字翻译为目标语言
protocol TextTranslateProtocol {
    func translate(
        text: String,
        sourceLanguage: LanguageOption,
        targetLanguage: LanguageOption,
        completion: @escaping (Result<String, Error>) -> Void
    )
}

/// 文本翻译管理器 — 复用火山引擎 WebSocket 翻译能力
class TextTranslateMgr: NSObject {

    private var completionBlock: ((Result<String, Error>) -> Void)?
    private let signer = SpeechSigner()
    private var socket: WebSocket?

    /// 翻译文本
    func translate(
        text: String,
        sourceLanguage: LanguageOption,
        targetLanguage: LanguageOption,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        completionBlock = completion

        guard let translationKey = KeyAuthManager.shared.translationKey else {
            completion(.failure(NSError(domain: "TextTranslateMgr", code: -1,
                                        userInfo: [NSLocalizedDescriptionKey: "Missing credentials"])))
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

            // Store text to send after connection
            self.pendingText = text
            self.sourceLang = sourceLanguage.code
            self.targetLang = targetLanguage.code
        } catch {
            completion(.failure(error))
        }
    }

    private var pendingText: String?
    private var sourceLang: String = "zh"
    private var targetLang: String = "en"
    private var translatedText: String = ""
}

// MARK: - WebSocketDelegate

extension TextTranslateMgr: WebSocketDelegate {
    func didReceive(event: WebSocketEvent, client: any WebSocketClient) {
        switch event {
        case .connected:
            // Send config with both source and target languages for translation
            let config = """
            {"Configuration": {"SourceLanguage": "\(sourceLang)", "TargetLanguages": ["\(targetLang)"]}}
            """
            socket?.write(string: config)

            // Send text as AudioData (encoded as Base64)
            if let text = pendingText, let textData = text.data(using: .utf8) {
                let base64 = textData.base64EncodedString()
                let audioMsg = "{\"AudioData\": \"\(base64)\"}"
                socket?.write(string: audioMsg)
                // Send End signal
                let endMsg = "{\"End\": true}"
                socket?.write(string: endMsg)
            }

        case .text(let string):
            guard let jsonData = string.data(using: .utf8) else { return }
            if let response = try? JSONDecoder().decode(SpeechTranslateResponse.self, from: jsonData) {
                let sub = response.subtitle
                // Collect target language definite text
                if sub.language == targetLang && sub.definite {
                    translatedText += sub.text
                }
            }

        case .binary(let data):
            if let response = try? JSONDecoder().decode(SpeechTranslateResponse.self, from: data) {
                let sub = response.subtitle
                if sub.language == targetLang && sub.definite {
                    translatedText += sub.text
                }
                print("[TextTranslateMgr] \(sub.text), definite=\(sub.definite), language=\(sub.language)")
            }

        case .disconnected(let reason, let code):
            if code == 1000 || reason.isEmpty {
                // Normal close → deliver result
                completionBlock?(.success(translatedText))
            } else {
                completionBlock?(.failure(NSError(domain: "TextTranslateMgr", code: Int(code),
                                                   userInfo: [NSLocalizedDescriptionKey: reason])))
            }
            socket?.disconnect()
            socket = nil

        case .error(let error):
            completionBlock?(.failure(error ?? NSError(domain: "TextTranslateMgr", code: -2)))
            socket?.disconnect()
            socket = nil

        case .cancelled, .peerClosed:
            completionBlock?(.success(translatedText))
            socket?.disconnect()
            socket = nil

        case .ping, .pong, .viabilityChanged, .reconnectSuggested:
            break
        }
    }
}
