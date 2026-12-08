//
//  ChatLLMClient.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

// MARK: - 取消协议

/// 可取消的 LLM 请求
protocol ChatCancellable {
    func cancel()
}

/// 空取消对象（未发起请求时返回）
private struct EmptyChatCancellable: ChatCancellable {
    func cancel() {}
}

/// 基于 URLSessionTask 的取消对象
private final class ChatTaskCancellable: ChatCancellable {
    private let task: URLSessionTask
    init(task: URLSessionTask) {
        self.task = task
    }
    func cancel() {
        task.cancel()
    }
}

/// 流式请求取消对象：取消任务并断开 delegate 回调，避免打断后旧响应继续输出
private final class ChatStreamCancellable: ChatCancellable {
    private let task: URLSessionDataTask
    private let delegate: ChatStreamTaskDelegate
    init(task: URLSessionDataTask, delegate: ChatStreamTaskDelegate) {
        self.task = task
        self.delegate = delegate
    }
    func cancel() {
        delegate.detach()
        task.cancel()
    }
}

// MARK: - 客户端协议

/// LLM 客户端抽象
protocol ChatLLMClientProtocol {

    /// 流式/非流式对话请求
    @discardableResult
    func streamChat(request: ChatLLMRequest,
                    onDelta: @escaping (String) -> Void,
                    onToolCalls: @escaping (String?, [ChatToolCall]) -> Void,
                    completion: @escaping (Result<ChatLLMResponse, ChatError>) -> Void) -> ChatCancellable
}

// MARK: - 流式会话委托

/// 流式 dataTask 委托：把增量数据与完成事件转发给客户端
final class ChatStreamTaskDelegate: NSObject, URLSessionDataDelegate {

    var onData: ((Data) -> Void)?
    var onResponse: ((HTTPURLResponse) -> Void)?
    var onComplete: ((Error?) -> Void)?

    func detach() {
        onData = nil
        onResponse = nil
        onComplete = nil
    }

    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse {
            onResponse?(http)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        onData?(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        onComplete?(error)
    }
}

// MARK: - 客户端实现

/// Doubao Ark Responses API 客户端（流式 + 非流式，服务端多轮上下文）
final class ChatLLMClient: NSObject, ChatLLMClientProtocol {

    /// 凭证提供者：每次请求时实时读取，避免长期持有构建期的旧快照
    private let keyProvider: () -> TranslateKeyManager.LLMKey?

    // MARK: - 初始化

    init(keyProvider: @escaping () -> TranslateKeyManager.LLMKey? = { TranslateKeyManager.shared.currentLLMKey() }) {
        self.keyProvider = keyProvider
    }

    // MARK: - ChatLLMClientProtocol

    @discardableResult
    func streamChat(request: ChatLLMRequest,
                    onDelta: @escaping (String) -> Void,
                    onToolCalls: @escaping (String?, [ChatToolCall]) -> Void,
                    completion: @escaping (Result<ChatLLMResponse, ChatError>) -> Void) -> ChatCancellable {
        guard let apiKey = keyProvider()?.apiKey, !apiKey.isEmpty else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 缺少 LLM 凭证")
            completion(.failure(.missingLLMKey))
            return EmptyChatCancellable()
        }
        guard let urlRequest = Self.makeURLRequest(request: request, apiKey: apiKey) else {
            completion(.failure(.network))
            return EmptyChatCancellable()
        }
        Self.logRequest(request)
        let bodyBytes = urlRequest.httpBody?.count ?? 0
        JLLogManager.logLevel(.DEBUG, content: "[AIChatLLM] 请求体 bodyBytes=\(bodyBytes) imageBytes=\(request.imageBytes)")
        if request.stream {
            return performStream(request: urlRequest, onDelta: onDelta, onToolCalls: onToolCalls, completion: completion)
        }
        return performPlain(request: urlRequest, onDelta: onDelta, onToolCalls: onToolCalls, completion: completion)
    }

    // MARK: - 非流式

    private func performPlain(request: URLRequest,
                              onDelta: @escaping (String) -> Void,
                              onToolCalls: @escaping (String?, [ChatToolCall]) -> Void,
                              completion: @escaping (Result<ChatLLMResponse, ChatError>) -> Void) -> ChatCancellable {
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 请求失败: \(error.localizedDescription)")
                completion(.failure(Self.mapTransportError(error)))
                return
            }
            let httpStatus = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data = data else {
                let bodyPrefix = Self.bodyPrefix(data, limit: 200)
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 非 2xx 响应 status=\(httpStatus) body=\(bodyPrefix)")
                completion(.failure(.serverRejected(statusCode: httpStatus, message: bodyPrefix)))
                return
            }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatLLM] 非流式响应 status=\(http.statusCode) bodyBytes=\(data.count)")
            let result = ChatLLMResponseParser.parsePlain(data, statusCode: http.statusCode)
            if case .success(let chatResponse) = result {
                if !chatResponse.text.isEmpty {
                    onDelta(chatResponse.text)
                }
                if !chatResponse.toolCalls.isEmpty {
                    onToolCalls(chatResponse.responseId, chatResponse.toolCalls)
                }
                let usage = chatResponse.usage.map { "\($0.inputTokens)/\($0.outputTokens)" } ?? "nil"
                let text = "[AIChatLLM] 响应完成 status=\(http.statusCode) text=\(chatResponse.text.prefix(80)) "
                    + "responseId=\(chatResponse.responseId ?? "nil") usage=\(usage)"
                JLLogManager.logLevel(.DEBUG, content: text)
            } else if case .failure(let error) = result {
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 解析失败 error=\(error)")
            }
            completion(result)
        }
        task.resume()
        return ChatTaskCancellable(task: task)
    }

    // MARK: - 流式

    private func performStream(request: URLRequest,
                               onDelta: @escaping (String) -> Void,
                               onToolCalls: @escaping (String?, [ChatToolCall]) -> Void,
                               completion: @escaping (Result<ChatLLMResponse, ChatError>) -> Void) -> ChatCancellable {
        let delegate = ChatStreamTaskDelegate()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)

        let startDate = Date()
        var buffer = Data()
        var accumulatedText = ""
        var completedEventReceived = false
        var deltaCount = 0
        var httpStatusCode: Int?
        var responseBodyPrefix = ""
        JLLogManager.logLevel(.DEBUG, content: "[AIChatLLM] 流式请求已发起")

        func processLine(_ line: Data) {
            guard !completedEventReceived else { return }
            guard let lineString = String(data: line, encoding: .utf8),
                  let event = ChatSSEParser.parse(line: lineString) else {
                return
            }
            switch event {
            case .textDelta(let delta):
                accumulatedText += delta
                deltaCount += 1
                onDelta(delta)
            case .toolCallArgumentsDelta:
                // 工具调用增量在 completed 事件里按完整 output 解析，流式增量聚合放到步骤 8
                break
            case .completed(let responseId, let output, let usage):
                completedEventReceived = true
                let parsed = ChatLLMResponseParser.parseOutputItems(output)
                if !parsed.toolCalls.isEmpty {
                    onToolCalls(responseId, parsed.toolCalls)
                }
                let finalText = parsed.text.isEmpty ? accumulatedText : parsed.text
                let elapsed = Date().timeIntervalSince(startDate)
                let text = "[AIChatLLM] 流式完成 elapsed=\(String(format: "%.2f", elapsed))s delta=\(deltaCount) "
                    + "text=\(finalText.prefix(80)) toolCalls=\(parsed.toolCalls.count) "
                    + "responseId=\(responseId ?? "nil")"
                JLLogManager.logLevel(.DEBUG, content: text)
                completion(.success(ChatLLMResponse(
                    responseId: responseId,
                    text: finalText,
                    toolCalls: parsed.toolCalls,
                    usage: usage,
                    structuredReply: ChatLLMResponseParser.parseStructuredReply(from: finalText)
                )))
            case .failed(let message):
                completedEventReceived = true
                let status = httpStatusCode ?? 200
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 流式失败 status=\(status) message=\(message ?? "unknown")")
                completion(.failure(.serverRejected(statusCode: status, message: message)))
            case .ignored:
                break
            }
        }

        delegate.onResponse = { http in
            httpStatusCode = http.statusCode
            JLLogManager.logLevel(.DEBUG, content: "[AIChatLLM] 流式响应 status=\(http.statusCode)")
        }
        delegate.onData = { data in
            if httpStatusCode.map({ !(200..<300).contains($0) }) ?? false,
               responseBodyPrefix.count < 200 {
                responseBodyPrefix += String(decoding: data.prefix(200), as: UTF8.self)
            }
            buffer.append(data)
            let lines = buffer.split(separator: 0x0A, omittingEmptySubsequences: false)
            guard lines.count > 1 else { return }
            for line in lines.dropLast() {
                processLine(line)
            }
            buffer = Data(lines.last ?? Data())
        }
        delegate.onComplete = { error in
            if let error = error {
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 流式请求失败: \(error.localizedDescription)")
                completion(.failure(Self.mapTransportError(error)))
                return
            }
            guard !completedEventReceived else { return }
            if let status = httpStatusCode, !(200..<300).contains(status) {
                let prefix = responseBodyPrefix.isEmpty ? Self.bodyPrefix(buffer, limit: 200) : responseBodyPrefix
                JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 流式非 2xx status=\(status) body=\(prefix)")
                completion(.failure(.serverRejected(statusCode: status, message: prefix)))
                return
            }
            // 未收到 completed 事件但连接正常结束：有增量文本则容错成功
            if !accumulatedText.isEmpty {
                JLLogManager.logLevel(.WARN, content: "[AIChatLLM] 未收到 completed 事件，使用累积文本完成 len=\(accumulatedText.count)")
                completion(.success(ChatLLMResponse(
                    responseId: nil,
                    text: accumulatedText,
                    toolCalls: [],
                    usage: nil,
                    structuredReply: ChatLLMResponseParser.parseStructuredReply(from: accumulatedText)
                )))
            } else {
                completion(.failure(.network))
            }
        }

        let task = session.dataTask(with: request)
        task.resume()
        return ChatStreamCancellable(task: task, delegate: delegate)
    }

    // MARK: - 请求构造

    /// 请求摘要日志（不打印完整正文与凭证）
    private static func logRequest(_ request: ChatLLMRequest) {
        let userTexts = request.input.compactMap { message -> String? in
            var parts: [String] = []
            for part in message.content {
                if case .text(let text) = part {
                    parts.append(text)
                }
            }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
        let text = "[AIChatLLM] 请求 model=\(request.model) stream=\(request.stream) input=\(request.input.count) "
            + "tools=\(request.tools.count) prev=\(request.previousResponseId ?? "nil") "
            + "userText=\(userTexts.joined(separator: " | ").prefix(80))"
        JLLogManager.logLevel(.DEBUG, content: text)
    }

    private static func makeURLRequest(request: ChatLLMRequest, apiKey: String) -> URLRequest? {
        guard let url = URL(string: request.baseURL + "/responses") else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 无效接入点 \(request.baseURL)")
            return nil
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 60
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.httpBody = try? JSONSerialization.data(withJSONObject: request.jsonObject())
        return urlRequest
    }

    private static func mapTransportError(_ error: Error) -> ChatError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
            return .llmTimeout
        }
        return .network
    }

    /// 响应体前 N 字节，用于错误日志与提示
    private static func bodyPrefix(_ data: Data?, limit: Int) -> String {
        guard let data = data else { return "" }
        return String(decoding: data.prefix(limit), as: UTF8.self)
    }
}
