//
//  FunctionCardModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

// MARK: - 录音状态

/// 录音功能状态枚举
enum RecordingState: Equatable {
    /// 默认待机
    case idle
    /// 录音进行中
    case recording
    /// 录音暂停（未来扩展）
    case paused
}

// MARK: - 全局功能互斥

/// 全局活跃功能（用于功能互斥）
enum ActiveFunction: Equatable {
    /// 录音活跃中
    case recording
    /// 相机活跃中
    case camera
}

// MARK: - CollectionView 卡片类型

/// 功能卡片类型（用于 CollectionView cell 注册和复用）
enum CardType: String, CaseIterable, Equatable {
    /// 相机
    case camera
    /// 语音助手
    case voiceAssistant
    /// 手势设置
    case gesture
    /// 翻译交流
    case translate
    /// 日程提醒
    case schedule
    /// 步数
    case stepCount
}

// MARK: - 功能卡片数据模型

/// CollectionView 中的功能卡片数据项
struct FeatureCardItem: Equatable {
    /// 卡片类型
    let cardType: CardType
    /// 卡片标题
    let title: String
    /// 卡片图标（R.swift 资源引用）
    let icon: RswiftResources.ImageResource
    /// 是否可交互
    var isEnabled: Bool
    /// 排序权重
    var sortOrder: Int

    init(cardType: CardType, title: String, icon: RswiftResources.ImageResource, isEnabled: Bool = true, sortOrder: Int = 0) {
        self.cardType = cardType
        self.title = title
        self.icon = icon
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
    }

    static func == (lhs: FeatureCardItem, rhs: FeatureCardItem) -> Bool {
        return lhs.cardType == rhs.cardType
            && lhs.title == rhs.title
            && lhs.isEnabled == rhs.isEnabled
            && lhs.sortOrder == rhs.sortOrder
    }
}
