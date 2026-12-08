//
//  ChatLLMModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

// MARK: - 请求模型

/// LLM 请求（Responses API）
struct ChatLLMRequest {

    /// 模型名（来自 TranslateKeyManager.chatModel）
    var model: String
    /// 接入点（来自 TranslateKeyManager.chatBaseURL）
    var baseURL: String
    /// 输入消息（system prompt 由上游从 ChatConfig 注入）
    var input: [ChatLLMMessage]
    /// 上一轮响应 ID（服务端多轮上下文）
    var previousResponseId: String?
    /// 是否流式
    var stream: Bool = true
    /// 最大输出 token
    var maxOutputTokens: Int = 1024
    /// 采样温度
    var temperature: Double = 0.7
    /// 是否启用 thinking
    var thinkingEnabled: Bool = false
    /// 是否由服务端保存响应（供 previous_response_id 回读）
    var store: Bool = true
    /// Function Calling 工具定义（空数组表示不启用工具）
    var tools: [[String: Any]] = []
    /// 本轮需要回填的工具结果
    var toolOutputs: [ChatToolResult] = []

    /// 请求体 JSON 对象
    func jsonObject() -> [String: Any] {
        var inputItems: [[String: Any]] = input.map { $0.jsonObject() }
        inputItems.append(contentsOf: toolOutputs.map { $0.jsonObject() })
        var body: [String: Any] = [
            "model": model,
            "input": inputItems,
            "stream": stream,
            "max_output_tokens": maxOutputTokens,
            "temperature": temperature,
            "thinking": ["type": thinkingEnabled ? "enabled" : "disabled"],
            "store": store
        ]
        if !tools.isEmpty {
            body["tools"] = tools
        }
        if let previousResponseId = previousResponseId, !previousResponseId.isEmpty {
            body["previous_response_id"] = previousResponseId
        }
        return body
    }
}


extension ChatLLMRequest {

    /// 文本单轮便捷构造：自动注入 system prompt 与 user 文本
    static func textTurn(model: String,
                         baseURL: String,
                         systemPrompt: String,
                         userText: String,
                         previousResponseId: String?,
                         stream: Bool,
                         maxOutputTokens: Int,
                         temperature: Double,
                         thinkingEnabled: Bool) -> ChatLLMRequest {
        var input: [ChatLLMMessage] = []
        if !systemPrompt.isEmpty {
            input.append(ChatLLMMessage(role: .system, content: [.text(systemPrompt)]))
        }
        input.append(ChatLLMMessage(role: .user, content: [.text(userText)]))
        return ChatLLMRequest(
            model: model,
            baseURL: baseURL,
            input: input,
            previousResponseId: previousResponseId,
            stream: stream,
            maxOutputTokens: maxOutputTokens,
            temperature: temperature,
            thinkingEnabled: thinkingEnabled
        )
    }
}

/// 单条输入消息
struct ChatLLMMessage {
    let role: ChatRole
    let content: [ChatContentPart]

    func jsonObject() -> [String: Any] {
        [
            "role": role.rawValue,
            "content": content.map { $0.jsonObject() }
        ]
    }
}

extension ChatContentPart {

    /// 原始图片字节数（用于请求日志）
    var imageBytes: Int {
        switch self {
        case .image(let data, _), .uploadedImage(let data, _, _):
            return data.count
        case .text:
            return 0
        }
    }

    /// 编码为 Responses API 的 content 元素
    func jsonObject() -> [String: Any] {
        switch self {
        case .text(let text):
            return ["type": "input_text", "text": text]
        case .image(let data, let mimeType):
            // 兜底路径：调用方已完成压缩与阈值判断，正常不会走到这里
            let base64 = data.base64EncodedString()
            return [
                "type": "input_image",
                "image_url": "data:\(mimeType);base64,\(base64)",
                "detail": "high"
            ]
        case .uploadedImage(_, _, let uploaded):
            switch uploaded.kind {
            case .fileId:
                return [
                    "type": "input_image",
                    "file_id": uploaded.value,
                    "detail": "high"
                ]
            case .base64DataURL, .remoteURL:
                return [
                    "type": "input_image",
                    "image_url": uploaded.value,
                    "detail": "high"
                ]
            }
        }
    }
}

extension ChatLLMMessage {
    /// 单条消息内图片原始字节数
    var imageBytes: Int {
        return content.reduce(0) { $0 + $1.imageBytes }
    }
}

extension ChatLLMRequest {
    /// 整个请求内图片原始字节数
    var imageBytes: Int {
        return input.reduce(0) { $0 + $1.imageBytes }
    }
}

extension ChatToolResult {

    /// 编码为 Responses API 的 function_call_output 元素
    func jsonObject() -> [String: Any] {
        [
            "type": "function_call_output",
            "call_id": callId,
            "output": content
        ]
    }
}

// MARK: - 响应模型

/// LLM 响应
struct ChatLLMResponse {
    /// 本轮 response_id（供 previous_response_id 续接）
    let responseId: String?
    /// 汇总文本
    let text: String
    /// 工具调用（无则为空）
    let toolCalls: [ChatToolCall]
    /// token 用量
    let usage: ChatLLMUsage?
    /// 结构化回答（reply/action/slots），无法解析时为 nil
    let structuredReply: ChatStructuredReply?
}

/// token 用量
struct ChatLLMUsage: Codable {
    let inputTokens: Int
    let outputTokens: Int
    let totalTokens: Int

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case totalTokens = "total_tokens"
    }
}

// MARK: - 非流式响应解析

enum ChatLLMResponseParser {

    /// 解析非流式 Responses API JSON
    static func parsePlain(_ data: Data, statusCode: Int = 0) -> Result<ChatLLMResponse, ChatError> {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(.serverRejected(statusCode: statusCode, message: "invalid json response"))
        }
        if let errorObject = json["error"] as? [String: Any] {
            return .failure(Self.chatError(from: errorObject, statusCode: statusCode))
        }
        let responseId = json["id"] as? String
        var text = ""
        var toolCalls: [ChatToolCall] = []

        if let output = json["output"] as? [[String: Any]] {
            for item in output {
                let type = item["type"] as? String
                if type == "message" {
                    text += Self.textFromMessageContent(item["content"])
                } else if type == "function_call" {
                    if let call = Self.toolCall(from: item) {
                        toolCalls.append(call)
                    }
                }
            }
        }
        if text.isEmpty, let outputText = json["output_text"] as? String {
            text = outputText
        }
        let usage = Self.parseUsage(json["usage"] as? [String: Any])
        let structuredReply = Self.parseStructuredReply(from: text)
        return .success(ChatLLMResponse(responseId: responseId, text: text, toolCalls: toolCalls, usage: usage, structuredReply: structuredReply))
    }

    /// 从 output 数组解析汇总文本与工具调用（流式 completed 事件也复用）
    static func parseOutputItems(_ output: Any?) -> (text: String, toolCalls: [ChatToolCall]) {
        guard let items = output as? [[String: Any]] else { return ("", []) }
        var text = ""
        var toolCalls: [ChatToolCall] = []
        for item in items {
            let type = item["type"] as? String
            if type == "message" {
                text += Self.textFromMessageContent(item["content"])
            } else if type == "function_call" {
                if let call = Self.toolCall(from: item) {
                    toolCalls.append(call)
                }
            }
        }
        return (text, toolCalls)
    }

    /// 解析 usage 对象
    static func parseUsage(_ usageObject: [String: Any]?) -> ChatLLMUsage? {
        guard let usageObject = usageObject,
              let data = try? JSONSerialization.data(withJSONObject: usageObject),
              let usage = try? JSONDecoder().decode(ChatLLMUsage.self, from: data) else {
            return nil
        }
        return usage
    }

    /// 错误对象 → ChatError
    static func chatError(from errorObject: [String: Any], statusCode: Int = 0) -> ChatError {
        let code = errorObject["code"] as? String ?? ""
        let message = errorObject["message"] as? String ?? ""
        if code.contains("authentication") || code.contains("401") {
            return .missingLLMKey
        }
        if code.contains("timeout") {
            return .llmTimeout
        }
        JLLogManager.logLevel(.ERROR, content: "[AIChatLLM] 云端错误 status=\(statusCode) code=\(code) message=\(message)")
        return .serverRejected(statusCode: statusCode, message: message.isEmpty ? code : message)
    }

    // MARK: - 私有

    private static func textFromMessageContent(_ content: Any?) -> String {
        guard let parts = content as? [[String: Any]] else { return "" }
        var text = ""
        for part in parts {
            let type = part["type"] as? String
            if type == "output_text" || type == "text" {
                text += part["text"] as? String ?? ""
            }
        }
        return text
    }

    private static func toolCall(from item: [String: Any]) -> ChatToolCall? {
        guard let name = item["name"] as? String else { return nil }
        let callId = (item["call_id"] as? String) ?? (item["id"] as? String) ?? name
        let argumentsString = item["arguments"] as? String ?? "{}"
        let arguments = Self.parseArguments(argumentsString)
        return ChatToolCall(id: callId, name: name, arguments: arguments)
    }

    /// 从回答文本解析结构化 reply/action/slots
    /// 优先解析 JSON；JSON 缺失时兜底解析 <KEEP>/<END> 控制标签
    static func parseStructuredReply(from text: String) -> ChatStructuredReply? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 优先 JSON
        if let data = trimmed.data(using: .utf8),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let reply = json["reply"] as? String,
           let action = json["action"] as? String {
            let decision: ChatTurnDecision
            switch action.lowercased() {
            case "clarify":
                decision = .clarify
            case "continue", "continue_turn", "continueturn":
                decision = .continueTurn
            case "end_turn", "endturn":
                decision = .endTurn
            case "end":
                decision = .end
            default:
                decision = .answer
            }
            return ChatStructuredReply(
                reply: Self.stripControlTags(reply),
                decision: decision,
                slots: json["slots"] as? [String: Any]
            )
        }

        // 兜底：<KEEP>/<END> 控制标签
        let stripped = Self.stripControlTags(trimmed)
        if trimmed.contains("<END>") {
            return ChatStructuredReply(reply: stripped, decision: .end, slots: nil)
        }
        if trimmed.contains("<KEEP>") {
            return ChatStructuredReply(reply: stripped, decision: .clarify, slots: nil)
        }
        return nil
    }

    /// 剥离 <KEEP>/<END> 控制标签（不下发设备、不落库）
    private static func stripControlTags(_ text: String) -> String {
        text.replacingOccurrences(of: "<KEEP>", with: "")
            .replacingOccurrences(of: "<END>", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// arguments JSON 字符串 → 字典（轻量容错，解析失败返回空字典）
    static func parseArguments(_ string: String) -> [String: Any] {
        guard let data = string.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [:]
        }
        return object
    }
}

// MARK: - SSE 解析

/// SSE 事件（响应流）
enum ChatSSEEvent {
    case textDelta(String)
    case toolCallArgumentsDelta(index: Int, itemId: String?, delta: String)
    case completed(responseId: String?, output: Any?, usage: ChatLLMUsage?)
    case failed(message: String?)
    case ignored
}

enum ChatSSEParser {

    /// 解析一行 SSE；仅处理 `data:` 行，其余行返回 nil
    static func parse(line: String) -> ChatSSEEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            return .ignored
        }
        guard let data = payload.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = json["type"] as? String else {
            return .ignored
        }
        switch type {
        case "response.text.delta", "response.output_text.delta":
            return .textDelta(json["delta"] as? String ?? "")
        case "response.function_call_arguments.delta":
            return .toolCallArgumentsDelta(
                index: json["output_index"] as? Int ?? 0,
                itemId: json["item_id"] as? String,
                delta: json["delta"] as? String ?? ""
            )
        case "response.completed":
            let response = json["response"] as? [String: Any]
            return .completed(
                responseId: response?["id"] as? String,
                output: response?["output"],
                usage: ChatLLMResponseParser.parseUsage(response?["usage"] as? [String: Any])
            )
        case "response.failed":
            let error = json["error"] as? [String: Any]
            return .failed(message: error?["message"] as? String)
        case "error":
            return .failed(message: json["message"] as? String)
        default:
            return .ignored
        }
    }
}
