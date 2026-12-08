//
//  ChatConfig.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// AI 对话全局配置（会话 / ASR / LLM / TTS / VAD / 图片 / 语言策略）
struct ChatConfig {

    // MARK: - 会话

    struct Session {
        /// 单轮结束后继续等待还是主动退出
        var continueAfterAnswer: ChatContinuePolicy
        /// 多轮上下文模式
        var contextMode: ChatContextMode
    }

    // MARK: - ASR

    struct ASR {
        /// 识别语言（自动/多语；ASR 只返回识别原文，不强制转写/翻译）
        var language: String
        /// 上行 PCM 增益补偿（设备解码电平偏低，按 1.5 倍放大，防溢出）
        var gain: Double
    }

    // MARK: - LLM

    struct LLM {
        /// 模型名（默认取 TranslateKeyManager.chatModel）
        var model: String
        /// 接入点（默认取 TranslateKeyManager.chatBaseURL）
        var baseURL: String
        /// 最大输出 token
        var maxOutputTokens: Int
        /// 采样温度
        var temperature: Double
        /// 是否流式输出
        var stream: Bool
        /// 是否启用 thinking（对话默认关闭以降低时延）
        var thinkingEnabled: Bool
        /// 系统 prompt（统一注入，业务层不允许散落改写语言约束）
        var systemPrompt: String
        /// Function Calling 最大循环轮数
        var maxToolRounds: Int
        /// 新一轮与上一轮话题相似度阈值：低于该值时重置 previous_response_id，不关联上下文
        var contextResetSimilarityThreshold: Double
    }

    // MARK: - TTS

    struct TTS {
        /// 资源 ID
        var resourceId: String
        /// 发音人
        var voiceType: String
        /// 音频格式
        var format: String
        /// 采样率
        var sampleRate: Int
        /// 码率
        var bitRate: Int
        /// 声道数
        var channel: Int
        /// 是否开启语种自动检测
        var enableLanguageDetector: Bool
        /// 语种策略
        var explicitLanguage: String
        /// 默认播报位置：false 本地播放 / true 设备播放（设备 Cfg1 协商优先）
        var ttsToDevice: Bool
    }

    // MARK: - VAD

    struct VAD {
        /// 语音开始阈值（RMS）
        var startThreshold: Double
        /// 语音结束阈值（RMS）
        var endThreshold: Double
        /// 最短语音时长（ms）
        var minSpeechMs: Int
        /// 最大静音时长（ms）
        var maxSilenceMs: Int
        /// 端点延迟确认时长（ms）
        var hangoverMs: Int
        /// 语音开始前保留缓冲（ms）
        var preSpeechBufferMs: Int
        /// 单句最长时长（ms）
        var maxUtteranceMs: Int
    }

    // MARK: - 图片

    struct Image {
        /// Base64 data URL 单图上限（字节）；超过则走 Files API
        var base64MaxBytes: Int
        /// 单次请求体上限（字节），用于限制上传前压缩结果
        var requestBodyMaxBytes: Int
        /// 图片解析精度
        var detail: String
        /// 图片最长边像素上限（压缩目标）
        var imagePixelLimit: Int?
    }

    // MARK: - 语言策略

    struct LanguagePolicy {
        /// ASR 只返回识别原文，不强制转写/翻译（固定）
        var asrReturnsOriginalText: Bool
        /// LLM 输出跟随用户输入语言（固定）
        var llmFollowsInputLanguage: Bool
    }

    // MARK: - 字段

    var inputMode: ChatInputMode
    var session: Session
    var asr: ASR
    var llm: LLM
    var tts: TTS
    var vad: VAD
    var image: Image
    var languagePolicy: LanguagePolicy

    // MARK: - 默认配置

    /// 默认配置：模型/接入点/音色从 TranslateKeyManager 注入，业务参数使用默认值
    static func `default`(inputMode: ChatInputMode = .device) -> ChatConfig {
        let keys = TranslateKeyManager.shared
        return ChatConfig(
            inputMode: inputMode,
            session: Session(
                continueAfterAnswer: .continuous,
                contextMode: .multi
            ),
            asr: ASR(language: "crosslingual", gain: 1.5),
            llm: LLM(
                model: keys.llmKey?.chatModel ?? TranslateKeyManager.chatModel,
                baseURL: keys.llmKey?.baseURL ?? TranslateKeyManager.chatBaseURL,
                maxOutputTokens: 1024,
                temperature: 0.7,
                stream: true,
                thinkingEnabled: false,
                systemPrompt: Self.defaultSystemPrompt,
                maxToolRounds: 4,
                contextResetSimilarityThreshold: 0.1
            ),
            tts: TTS(
                resourceId: keys.ttsKey?.resourceId ?? TranslateKeyManager.ttsResourceId,
                voiceType: keys.ttsKey?.voiceType ?? TranslateKeyManager.ttsVoiceType,
                format: "pcm",
                sampleRate: 16000,
                bitRate: 16000,
                channel: 1,
                enableLanguageDetector: true,
                explicitLanguage: "crosslingual",
                ttsToDevice: false
            ),
            vad: VAD(
                startThreshold: 0.012,
                endThreshold: 0.006,
                minSpeechMs: 120,
                maxSilenceMs: 520,
                hangoverMs: 160,
                preSpeechBufferMs: 300,
                maxUtteranceMs: 30000
            ),
            image: Image(
                base64MaxBytes: 1 * 1024 * 1024,
                requestBodyMaxBytes: 10 * 1024 * 1024,
                detail: "high",
                imagePixelLimit: 2048
            ),
            languagePolicy: LanguagePolicy(
                asrReturnsOriginalText: true,
                llmFollowsInputLanguage: true
            )
        )
    }

    /// 默认系统 prompt：语言策略 + 结构化 action 决策固化在配置，业务层不散落改写
    static let defaultSystemPrompt = """
你是眼镜里的语音助手“小杰 AI”。用户通过眼镜语音或文本提问，可能使用任意语言。
请理解用户的意图，并用与用户输入一致的语言自然、简洁地回答；不要强制翻译成其他语言。
如无法确定事实，如实说明，不要编造。
只有在本 App 已具备完成请求所需能力、且仅缺少必要信息时，才允许向用户追问补充信息，不要擅自填写默认参数。
如果当前不具备完成请求所需的能力（例如实时天气、航班、股票、新闻等），不得追问补充信息，也不得假装能够完成，必须用 action=end 直接说明暂不支持。
每次回答必须只输出以下 JSON 结构，不要输出其他内容：
{
  "reply": "要播报给用户的话（纯文本，用于语音播报）",
  "action": "answer 或 continue 或 clarify 或 end_turn 或 end",
  "slots": {}
}
action 规则：
- answer：已给出一次性完整答复，用户没有继续参与的必要；书籍简介、知识问答、事实说明等默认使用 answer，播报结束后结束对话；
- continue：当前是持续性互动或需要用户接着参与，例如成语接龙、猜谜、猜词、角色扮演、连续问答、双人游戏等。即使 reply 已包含本轮内容，只要用户接下来需要接话，就必须使用 continue；
- clarify：仅在本 App 具备所需能力、且完成当前请求必须补充信息时追问，reply 中放追问的话；
- end_turn：用户明确要求结束当前轮，例如“停止说话”“别说了”“先别说了”“安静一下”，但并未要求结束整个对话；reply 用简短确认语；
- end：用户明确说再见/结束对话，或当前不具备完成请求所需的能力。
如需调用工具，请先完成工具调用，最终回答仍按上述 JSON 结构输出。
若因格式限制无法输出 JSON，则必须在回答末尾添加 <KEEP>（需要用户继续补充）或 <END>（对话结束）标签；标签不要出现在 reply 正文中。
"""
}
