//
//  TranslationModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 单句翻译记录

struct TranslationRecord {
    let id: String
    let sourceText: String
    let targetText: String
    let targetAudio: Data
    let timestamp: Date
    let isCompleted: Bool
}

// MARK: - 翻译会话

struct TranslationSession {
    let id: String
    /// 会话创建时间（来自 DB created_at）
    let createdAt: Date

    /// 当前正在识别（definite: false）的原文
    var currentSource: String = ""
    /// 当前正在识别（definite: false）的译文
    var currentTarget: String = ""
    /// 当前句是否已确定
    var isCurrentDefinite: Bool = false

    /// 是否为空会话（无任何原文/译文/已完成记录）
    var isEmpty: Bool {
        currentSource.isEmpty && currentTarget.isEmpty && records.isEmpty
    }

    /// 已完成的历史记录
    private(set) var records: [TranslationRecord] = []

    init(id: String, createdAt: Date = Date()) {
        self.id = id
        self.createdAt = createdAt
    }

    /// 已完成的原文拼接
    var completedSourceText: String {
        records.map { $0.sourceText }.joined()
    }

    /// 已完成的译文拼接
    var completedTargetText: String {
        records.map { $0.targetText }.joined()
    }

    mutating func appendRecord(_ record: TranslationRecord) {
        records.append(record)
    }

    /// 当前句确定后归档为 Record，清空 current
    mutating func finalizeCurrent(ttsAudio: Data) -> TranslationRecord? {
        guard !currentSource.isEmpty || !currentTarget.isEmpty else { return nil }
        let record = TranslationRecord(
            id: UUID().uuidString,
            sourceText: currentSource,
            targetText: currentTarget,
            targetAudio: ttsAudio,
            timestamp: Date(),
            isCompleted: true
        )
        records.append(record)
        currentSource = ""
        currentTarget = ""
        isCurrentDefinite = true
        return record
    }
}
