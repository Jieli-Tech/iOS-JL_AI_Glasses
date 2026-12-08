//
//  RecognitionModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 翻译模式（兼容 s2t / s2s）

enum ASTTranslateMode: String {
    case s2t
    case s2s
}

// MARK: - 识别模式

enum RecognitionMode {
    case asrOnly
    case translate(ASTTranslateMode)

    /// DB `recognition_sessions.mode` 值
    var storageMode: String {
        switch self {
        case .asrOnly:
            return "asr"
        case .translate(.s2t):
            return "translate_s2t"
        case .translate(.s2s):
            return "translate_s2s"
        }
    }

    var hasTranslation: Bool {
        if case .translate = self { return true }
        return false
    }
}

// MARK: - 统一分段模型

struct RecognitionSegment {
    var id: String
    var sessionId: String
    var userId: Int64
    var sortOrder: Int
    var startMs: Int
    var endMs: Int
    var sourceText: String
    var targetText: String
    var speaker: String
    var hasTranslation: Bool
    var targetAudio: Data
    var isFinal: Bool
}

// MARK: - 统一会话模型

struct RecognitionSession {
    var id: String
    var userId: Int64
    var mode: String
    var title: String
    var sourceLang: String
    var targetLang: String
    var audioFilePath: String
    var durationMs: Int
    var createdAt: Date
    var segments: [RecognitionSegment]
    var recordItemId: String

    init(
        id: String,
        userId: Int64 = 0,
        mode: String,
        title: String = "",
        sourceLang: String = "",
        targetLang: String = "",
        audioFilePath: String = "",
        durationMs: Int = 0,
        createdAt: Date = Date(),
        segments: [RecognitionSegment] = [],
        recordItemId: String = ""
    ) {
        self.id = id
        self.userId = userId
        self.mode = mode
        self.title = title
        self.sourceLang = sourceLang
        self.targetLang = targetLang
        self.audioFilePath = audioFilePath
        self.durationMs = durationMs
        self.createdAt = createdAt
        self.segments = segments
        self.recordItemId = recordItemId
    }
}
