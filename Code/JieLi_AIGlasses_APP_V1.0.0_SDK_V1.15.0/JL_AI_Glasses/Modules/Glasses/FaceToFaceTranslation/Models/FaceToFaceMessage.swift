//
//  FaceToFaceMessage.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 面对面翻译说话方
enum FaceToFaceSpeaker: Int {
    /// 手机端
    case phone = 0
    /// 眼镜端
    case glasses = 1
}

/// 单条面对面翻译消息（一次说话对应一条，原文+译文+双方音频）
struct FaceToFaceMessage {
    let id: String
    let speaker: FaceToFaceSpeaker
    var sourceLang: String
    var targetLang: String

    /// 原文（实时更新）
    var sourceText: String
    /// 译文（实时更新）
    var targetText: String

    /// 原文音频（统一 PCM）
    var sourceAudio: Data
    /// 译文音频（统一 PCM）
    var targetAudio: Data

    let timestamp: Date
    var isCompleted: Bool
    var sortOrder: Int

    var isEmpty: Bool {
        sourceText.isEmpty && targetText.isEmpty
    }
}

/// 面对面翻译会话（一次进入至退出为一个会话）
struct FaceToFaceSession {
    let id: String
    /// 会话创建时间（来自 DB created_at）
    let createdAt: Date
    var messages: [FaceToFaceMessage] = []

    init(id: String, createdAt: Date = Date()) {
        self.id = id
        self.createdAt = createdAt
    }

    var isEmpty: Bool {
        messages.isEmpty
    }

    /// 已定稿消息（按 sortOrder 排序）
    var completedMessages: [FaceToFaceMessage] {
        messages.filter { $0.isCompleted }.sorted { $0.sortOrder < $1.sortOrder }
    }
}
