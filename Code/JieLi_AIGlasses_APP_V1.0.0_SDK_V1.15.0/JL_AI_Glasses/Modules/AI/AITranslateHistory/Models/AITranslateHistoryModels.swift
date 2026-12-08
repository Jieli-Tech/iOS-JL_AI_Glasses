//
//  AITranslateHistoryModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 翻译历史类型
enum AITranslateHistoryType: Int {
    case faceToFace = 0
    case simultaneous = 1
}

/// 历史页 Tab
enum AITranslateHistoryTab: Int, CaseIterable {
    case all = 0
    case faceToFace = 1
    case simultaneous = 2
}

/// 统一的历史会话条目
struct AITranslateHistoryItem {
    let type: AITranslateHistoryType
    let sessionId: String
    let createdAt: Date
    let sourcePreview: String
    let targetPreview: String
}
