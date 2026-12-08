//
//  ChatModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 角色与内容

/// LLM 回答决策（由对话内容动态判断单轮/多轮/结束）
enum ChatTurnDecision: String {
    /// 已给出完整答复，本轮结束，不需要用户立即继续
    case answer
    /// 信息不足，需要追问；播报 reply 后重新开启录音
    case clarify
    /// 持续性互动（如成语接龙、猜谜、角色扮演），播报后等待用户继续参与
    case continueTurn = "continue"
    /// 用户要求结束当前轮（如停止说话/先别说了），但保持对话会话
    case endTurn = "end_turn"
    /// 用户明确结束整个对话
    case end
}

/// LLM 结构化回答（豆包建议的 reply/action/slots 结构）
struct ChatStructuredReply {
    let reply: String
    let decision: ChatTurnDecision
    let slots: [String: Any]?
}

/// 会话消息反馈状态
enum ChatFeedback: String {
    case none
    case like
    case unlike
}

/// 对话消息角色
enum ChatRole: String {
    case system
    case user
    case assistant
    case tool
}

/// 对话内容片段（文本 / 图片统一表达，服务 Responses API 的 content 数组）
enum ChatContentPart {
    case text(String)
    case image(data: Data, mimeType: String)
    /// 已完成云端上传的图片；保留本地 data 供 UI 与本地持久化使用
    case uploadedImage(data: Data, mimeType: String, uploaded: ChatUploadedImage)
}

// MARK: - 轮次与会话

/// 单轮状态
enum ChatTurnStatus {
    case processing
    case committed
    case cancelled
    case failed
}

/// 一轮对话
struct ChatTurn {
    let turnId: UUID
    let deviceSessionId: UInt8?
    /// UI 分组使用：同一会话内保持一致，跨会话变化
    let conversationId: String
    var userContent: [ChatContentPart]
    var userText: String
    var assistantText: String
    var responseId: String?
    /// 当前 AI 答复的点赞/点踩状态（持久化字段）
    var feedback: ChatFeedback = .none
    var status: ChatTurnStatus
    var toolCalls: [ChatToolCall]
    let createdAt: Date
}

/// 单轮完成令牌：打断控制的核心，任何跨组件回调回落前必须校验
struct ChatTurnToken: Equatable {
    let id: UUID
    /// 每次新语音 / 新会话递增
    let generation: Int
    let deviceSessionId: UInt8?
}

// MARK: - 图片引用

/// 图片落盘引用：内存图片在 commit 时写入沙盒，DB 只存相对路径
struct ChatImageRef {
    let messageId: String
    /// 相对 AIChatImages/{user_id}/{device_uuid}/ 的路径
    let relativePath: String
    let mimeType: String
    let isThumbnail: Bool
}

/// 图片上传到云端后的引用（Base64 data URL / Files API file_id / 公网 URL 三选一）
struct ChatUploadedImage {
    enum Kind {
        case base64DataURL
        case fileId
        case remoteURL
    }
    let kind: Kind
    let value: String
}

// MARK: - 数据隔离

/// 持久化隔离键：所有读写都必须绑定当前用户与设备
struct ChatStorageScope: Equatable {
    /// 当前登录用户 ID（与 DeviceDatabaseManager.currentUserId 一致）
    let userId: Int64
    /// 设备 UUID；本地测试模式用固定 local 占位
    let deviceUuid: String
}

// MARK: - 会话策略

/// 单轮结束后的策略
enum ChatContinuePolicy {
    /// 完成一轮后主动退出对话模式
    case single
    /// 留在对话中继续等待下一轮
    case continuous
}

/// LLM 多轮上下文模式
enum ChatContextMode {
    /// 不携带 previous_response_id
    case single
    /// 携带 previous_response_id（默认）
    case multi
}

// MARK: - 输入模式

/// 音频输入来源
enum ChatInputMode {
    /// 眼镜设备采麦（OPUS 经解码后为 PCM）
    case device
    /// 手机麦克风（本地测试）
    case localMic
}

// MARK: - 流水线状态与事件

/// 对话流水线状态
enum ChatPipelineState {
    case idle
    case waiting
    case recording
    case processing
    case uploading
    case capturing
    case playing
    case exiting
}

/// 处理中的进度阶段（UI 映射为加载气泡文案，让用户知道当前卡在拍照 / 回读 / 分析哪一步）
enum ChatProgressStage {
    /// 云端理解与生成
    case thinking
    /// 拍照前准备（结束云端处理段，等待设备空闲）
    case preparingCapture
    /// 已下发拍照命令，等待设备响应
    case waitingDeviceResponse
    /// 设备主动发起拍照，等待设备回传照片
    case waitingDevicePhoto
    /// 正在从设备回读照片
    case readingPhoto
    /// 照片已回读，等待云端图片理解
    case analyzingPhoto
}

/// 会话层轻提示（UI 映射为 toast 文案，与 ChatError 区分）
enum ChatToastType {
    /// 对话已结束
    case sessionEnded
    /// 旧应答已被打断丢弃
    case interrupted
    /// 设备暂不可用
    case deviceUnavailable
    /// 设备端异常退出导致动作未完成
    case deviceFailure
}

/// 流水线事件：UI 只订阅该事件流，不直接触碰蓝牙/云对象
enum ChatPipelineEvent {
    case state(ChatPipelineState)
    /// 新对话开始（设备重新进入或上下文重置），UI 用于显示时间分隔
    case sessionStarted(sessionId: UInt8?)
    case userTurn(ChatTurn)
    case assistantDelta(text: String, turnToken: ChatTurnToken)
    case assistantCommitted(ChatTurn)
    /// 处理进度变化：用于更新加载气泡文案
    case progress(ChatProgressStage)
    case imageCaptured(thumb: Data)
    case toast(ChatToastType)
    case error(ChatError)
    /// 请求结束会话并启动设备录制（录音 / 录像）
    ///
    /// 设备侧麦克风 / 摄像头资源被录制占用，录制与 AI 对话互斥，
    /// 因此需先结束会话、释放实时录音通道，再下发录制命令。
    case requestEndSessionForRecording(DeviceRecordRequest)
}

// MARK: - 设备录制请求

/// 结束 AI 对话后要启动的设备录制
struct DeviceRecordRequest {

    /// 录制类型
    enum Kind {
        /// 设备录音（AI 录音）
        case audio
        /// 设备录像
        case video
    }

    let kind: Kind
    /// AI 对话会话 ID（AI 对话唤起时复用）
    let sessionId: UInt8?
}

// MARK: - Function Calling

/// 工具调用
struct ChatToolCall {
    let id: String
    let name: String
    let arguments: [String: Any]
}

/// 工具执行结果
struct ChatToolResult {
    let callId: String
    let content: String
    let attachments: [ChatContentPart]
    /// 工具结果是否应直接作为本轮最终回复，不再回填大模型继续生成
    let isTerminal: Bool

    init(callId: String, content: String, attachments: [ChatContentPart], isTerminal: Bool = false) {
        self.callId = callId
        self.content = content
        self.attachments = attachments
        self.isTerminal = isTerminal
    }
}

// MARK: - 错误

/// 对话错误
enum ChatError: Error {
    case missingLLMKey
    case missingASRKey
    case missingTTSKey
    case deviceBusy
    case sessionChanged
    case network
    case llmTimeout
    case toolLimit
    /// 设备拍照/推图超时
    case deviceImageTimeout
    /// 设备图片读取失败
    case deviceReadFailed
    /// 图片压缩后仍超过允许大小
    case imageTooLarge
    /// 服务端返回非 2xx 或错误事件
    case serverRejected(statusCode: Int, message: String?)
}
