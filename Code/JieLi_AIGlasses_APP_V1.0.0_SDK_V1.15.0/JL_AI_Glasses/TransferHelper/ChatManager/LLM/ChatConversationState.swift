//
//  ChatConversationState.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 服务端多轮上下文状态：维护 previous_response_id 链
///
/// 在线对话上下文由 Responses API 服务端管理，App 只维护该 ID 链；
/// 本地数据库仅保存 UI 历史与 response 链回显，不再手工重组全量 LLM messages。
/// 对话话题相似度：判断新一轮是否应沿用上一轮上下文
enum ChatContextSimilarity {

    /// 短句沿用上下文的最大字数：低于该长度的输入多为对上一轮的接续
    /// （如接龙答案「顺风顺水」、补充槽位「北京」），bigram 相似度天然偏低，
    /// 走相似度判断会被误判为话题切换而丢失上下文
    private static let shortUtteranceMaxLength = 12

    /// 是否保留上一轮上下文（clarify 强制保留；短句接续保留；否则按 bigram Jaccard 阈值判断）
    static func shouldKeepContext(
        currentUserText: String,
        previousUserText: String?,
        previousAnswerText: String?,
        forceKeep: Bool,
        threshold: Double
    ) -> Bool {
        if forceKeep {
            return true
        }
        let previous = [previousUserText, previousAnswerText]
            .compactMap { $0 }
            .joined(separator: " ")
        guard !previous.isEmpty else {
            return false
        }
        if currentUserText.count <= shortUtteranceMaxLength {
            return true
        }
        return jaccardSimilarity(currentUserText, previous) >= threshold
    }

    /// 字符 bigram Jaccard 相似度（忽略空白与标点）
    static func jaccardSimilarity(_ lhs: String, _ rhs: String) -> Double {
        let left = bigrams(lhs)
        let right = bigrams(rhs)
        guard !left.isEmpty, !right.isEmpty else {
            return 0
        }
        let intersectionCount = left.intersection(right).count
        let unionCount = left.union(right).count
        return unionCount == 0 ? 0 : Double(intersectionCount) / Double(unionCount)
    }

    private static func bigrams(_ text: String) -> Set<String> {
        let chars = Array(text.filter { character in
            !character.isWhitespace && !character.isPunctuation
        })
        guard chars.count >= 2 else {
            return chars.isEmpty ? [] : [String(chars)]
        }
        var result = Set<String>()
        for index in 0..<(chars.count - 1) {
            result.insert(String(chars[index]) + String(chars[index + 1]))
        }
        return result
    }
}

final class ChatConversationState {

    private(set) var previousResponseId: String?

    /// 上下文模式：multi 携带 previous_response_id（默认），single 不带
    var contextMode: ChatContextMode

    // MARK: - 初始化

    init(contextMode: ChatContextMode = .multi) {
        self.contextMode = contextMode
    }

    // MARK: - Public

    /// 一轮成功完成后推进上下文链
    func update(with responseId: String?) {
        guard contextMode == .multi else {
            previousResponseId = nil
            return
        }
        previousResponseId = responseId
        JLLogManager.logLevel(.DEBUG, content: "[AIChatConv] previous_response_id=\(responseId ?? "nil")")
    }

    /// 会话中断 / 新会话时复位
    func reset() {
        previousResponseId = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatConv] 上下文链已复位")
    }
}
