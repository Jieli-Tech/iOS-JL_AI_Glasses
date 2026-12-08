//
//  TranslateKeyManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 火山引擎语音/翻译凭证统一管理器。
///
/// 凭证唯一来源为「AI 认证二维码」扫码内容（AES 加密存于沙盒，有效期由 AIAuthStore 统一判定），
/// 不再内置任何默认密钥。业务使用前通过 `hasValidKey()` 查询可用性，
/// 凭证缺失或过期时需引导用户重新扫码。
///
/// 凭证构成：
/// 1. 大模型 ASR（新版控制台 `X-Api-Key`）：apiKey + resourceId
/// 2. 同传（旧版 `X-Api-App-Key` + `X-Api-Access-Key`）：appId + accessToken + resourceId
/// 3. 机器翻译（旧版 `X-Api-App-Key` + `X-Api-Access-Key`）：复用同传 appId/accessToken，resourceId 固定为 volc.speech.mt
/// 4. LLM 对话（方舟 Responses API）：apiKey + baseURL + chatModel
/// 5. TTS 合成（新版控制台 `X-Api-Key`，兼容旧版 AppId/AccessToken）：apiKey + resourceId + voiceType
final class TranslateKeyManager {

    static let shared = TranslateKeyManager()

    // MARK: - Key Types

    /// 大模型 ASR 凭证（v2 X-Api-Key）
    struct ASRKey: Codable {
        let apiKey: String
        let appId: String
        let resourceId: String
    }

    /// 同传 / 机器翻译凭证（旧版控制台 AppId + AccessToken）
    struct SimulInterpretKey: Codable {
        let appId: String
        let accessToken: String
        let resourceId: String
    }

    /// LLM 对话配置（apiKey 来自扫码 chat 凭证；baseURL/chatModel 由本管理器集中提供）
    struct LLMKey: Codable {
        let apiKey: String
        let baseURL: String
        let chatModel: String
    }

    /// TTS 合成配置（新版控制台 X-Api-Key，兼容旧版 AppId/AccessToken）
    struct TTSKey: Codable {
        let apiKey: String
        let resourceId: String
        let voiceType: String
        let appId: String
        let accessToken: String
    }

    // MARK: - 平台资源标识（非密钥，固定值）

    /// 大模型 ASR 资源 ID
    static let asrResourceId = "volc.seedasr.sauc.duration"

    /// 同传资源 ID
    static let simulResourceId = "volc.service_type.10053"

    /// 机器翻译资源 ID
    static let machineTranslationResourceId = "volc.speech.mt"

    /// LLM 对话接入点（集中管理，业务层禁止硬编码）
    static let chatBaseURL = "https://ark.cn-beijing.volces.com/api/v3"

    /// LLM 对话默认模型（集中管理，业务层禁止硬编码）
    static let chatModel = "doubao-seed-2-1-pro-260628"

    /// TTS 资源 ID
    static let ttsResourceId = "seed-tts-1.0"

    /// TTS 默认音色（可按业务配置在 ChatConfig 运行时覆盖）
    static let ttsVoiceType = "zh_female_cancan_mars_bigtts"

    /// 认证信息沙盒存储的密钥派生因子（SHA256 后作为 AES-256 密钥）
    static let storageSecret = "JL_AI_Glasses.AuthStore.Secret.v1"

    // MARK: - 属性

    /// 大模型 ASR 凭证；无有效扫码凭证时为 nil
    private(set) var asrKey: ASRKey?

    /// 同传 / 机器翻译凭证；无有效扫码凭证时为 nil
    private(set) var simulInterpretKey: SimulInterpretKey?

    /// LLM 对话配置；无有效扫码凭证时为 nil
    private(set) var llmKey: LLMKey?

    /// TTS 合成配置；无有效扫码凭证时为 nil
    private(set) var ttsKey: TTSKey?

    // MARK: - Init

    private init() {
        refreshFromAuthStore()
    }

    // MARK: - Public

    /// 查询凭证是否可用：重新校验扫码凭证时效（过期自动清空），ASR、同传与 LLM 凭证均就绪才返回 true
    @discardableResult
    func hasValidKey() -> Bool {
        refreshFromAuthStore()
        return asrKey != nil && simulInterpretKey != nil && llmKey != nil
    }

    /// 读取 LLM 对话凭证（读取前重新校验时效，过期返回 nil）
    ///
    /// 供业务在每次请求时实时取值：长会话期间凭证过期时能立即暴露为凭证错误，
    /// 而不是带着旧凭证请求后收到服务端拒绝。
    func currentLLMKey() -> LLMKey? {
        refreshFromAuthStore()
        return llmKey
    }

    /// 读取 TTS 合成凭证（读取前重新校验时效，过期返回 nil）
    func currentTTSKey() -> TTSKey? {
        refreshFromAuthStore()
        return ttsKey
    }

    /// 从沙盒扫码认证凭证刷新（扫码入库后、或业务使用前校验时效时调用）
    /// - Returns: 是否成功应用了有效期内的扫码凭证；凭证缺失/过期时会清空现有凭证
    @discardableResult
    func refreshFromAuthStore() -> Bool {
        guard let message = AIAuthStore.shared.loadCurrent(),
              let tts = message.ttsInfo,
              tts.apiKey.isEmpty == false,
              let chat = message.chatInfo,
              chat.apiKey.isEmpty == false else {
            if asrKey != nil || simulInterpretKey != nil || llmKey != nil || ttsKey != nil {
                asrKey = nil
                simulInterpretKey = nil
                llmKey = nil
                ttsKey = nil
                JLLogManager.logLevel(.DEBUG, content: "[TranslateKey] 扫码凭证已过期或不存在，凭证已清空，需重新扫码")
            }
            return false
        }
        // 扫码内容映射：语音侧 apiKey → ASR 凭证；旧版 appId/accessToken → 同传/机翻凭证；
        // 方舟 apiKey（chat）→ LLM 对话配置；TTS 由语音侧凭证构造。
        // LLM 的 baseURL/chatModel 为平台配置，由本管理器集中提供，不在业务层硬编码。
        asrKey = ASRKey(apiKey: tts.apiKey, appId: "", resourceId: Self.asrResourceId)
        simulInterpretKey = SimulInterpretKey(
            appId: tts.appId,
            accessToken: tts.accessToken,
            resourceId: Self.simulResourceId
        )
        llmKey = LLMKey(apiKey: chat.apiKey, baseURL: Self.chatBaseURL, chatModel: Self.chatModel)
        ttsKey = TTSKey(
            apiKey: tts.apiKey,
            resourceId: Self.ttsResourceId,
            voiceType: Self.ttsVoiceType,
            appId: tts.appId,
            accessToken: tts.accessToken
        )
        JLLogManager.logLevel(.DEBUG, content: "[TranslateKey] 已应用扫码认证凭证")
        return true
    }
}
