//
//  AIChatModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import UIKit

/// 对话消息角色
enum AIChatRole {
    /// 用户
    case user
    /// 小杰 AI
    case assistant
}

/// 用户对 AI 回复的反馈状态
enum AIChatFeedback: Equatable {
    case none
    case like
    case unlike
}

/// 用户回合提示状态（告诉用户当前是否该开口）
enum AIChatTurnPrompt: Equatable {
    /// 设备已就绪，等待用户说话
    case readyToSpeak
    /// 正在拾取用户语音
    case listening
}

/// AI 对话消息
struct AIChatMessage {
    let messageId: String
    let role: AIChatRole
    let content: String
    let createdAt: Date
    /// 会话分组标识：同一会话内保持一致，跨会话变化
    let conversationId: String
    /// 是否为尚未提交最终答复的 AI 回答
    var isPending: Bool
    /// 当前反馈状态（点赞/点踩）
    var feedback: AIChatFeedback
    /// 附件图片（图文消息；UI 阶段由预览/真实数据填充，无附件时为 nil）
    var image: UIImage?

    init(messageId: String,
         role: AIChatRole,
         content: String,
         createdAt: Date,
         conversationId: String,
         isPending: Bool,
         feedback: AIChatFeedback,
         image: UIImage? = nil) {
        self.messageId = messageId
        self.role = role
        self.content = content
        self.createdAt = createdAt
        self.conversationId = conversationId
        self.isPending = isPending
        self.feedback = feedback
        self.image = image
    }
}

/// 列表展示行
enum AIChatRow {
    /// 普通消息（用户 / AI）
    case message(AIChatMessage)
    /// AI 生成中的加载气泡（携带当前处理进度文案）
    case loading(text: String)
    /// 顶部加载历史中的加载提示
    case loadingMore
    /// 居中时间提示
    case time(String)
    /// 用户回合状态提示（右侧气泡）
    case turnPrompt(AIChatTurnPrompt)
    /// 底部「内容由 AI 生成」
    case footer
}

/// 操作后的 toast 类型
enum AIChatToastType {
    case copied
    case liked
    case likeRemoved
    case disliked
    case dislikeRemoved
    /// 旧应答已打断
    case interrupted
    /// 对话已结束
    case sessionEnded
    /// 设备未连接
    case deviceUnavailable
    /// 设备端异常导致动作未完成
    case deviceFailure
    /// 云端认证凭证不可用（需重新扫码）
    case authRequired
    /// 网络异常
    case networkError
    /// 请求超时
    case requestTimeout
    /// 设备拍照/推图超时
    case deviceImageTimeout
    /// 设备图片读取失败
    case deviceReadFailed
    /// 图片过大
    case imageTooLarge
    /// 服务端拒绝请求
    case serverRejected
    /// 未知错误
    case unknownError
}
