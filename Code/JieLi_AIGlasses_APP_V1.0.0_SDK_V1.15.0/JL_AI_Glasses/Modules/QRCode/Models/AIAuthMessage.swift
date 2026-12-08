//
//  AIAuthMessage.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// AI 认证二维码顶层消息（与生成脚本 AIAuthMessage JSON 逐字段对应）
struct AIAuthMessage: Codable {

    /// 支持的平台标识
    static let supportedPlatform = "doubao"

    /// 有效期上限（秒），防止异常数据导致时间计算溢出
    private static let maxValiditySeconds: Int64 = 10 * 365 * 24 * 3600

    /// 生成时间允许的超前偏差（毫秒），容忍设备时钟轻微偏差
    private static let maxFutureSkewMillis: Int64 = 24 * 3600 * 1000

    /// 平台标识
    let platform: String

    /// 翻译凭证（内嵌 JSON 字符串）
    let translation: String

    /// 语音合成凭证（内嵌 JSON 字符串）
    let tts: String

    /// 对话凭证（内嵌 JSON 字符串）
    let chat: String

    /// 生成时间（毫秒时间戳）
    let updateTime: Int64

    /// 有效期（秒）
    let validity: Int64

    /// 翻译凭证子结构
    struct Translation: Codable {
        let accessKey: String
        let secretKey: String
        let apiKey: String
    }

    /// 语音合成凭证子结构
    struct TTS: Codable {
        let appId: String
        let accessToken: String
        let secretKey: String
        let apiKey: String
    }

    /// 对话凭证子结构
    struct Chat: Codable {
        let apiKey: String
    }

    /// 解析内嵌翻译凭证
    var translationInfo: Translation? {
        guard let data = translation.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Translation.self, from: data)
    }

    /// 解析内嵌语音合成凭证
    var ttsInfo: TTS? {
        guard let data = tts.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TTS.self, from: data)
    }

    /// 解析内嵌对话凭证
    var chatInfo: Chat? {
        guard let data = chat.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Chat.self, from: data)
    }

    /// 基本有效性：平台匹配、时间字段合法、各子凭证关键字段非空
    var isWellFormed: Bool {
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
        guard platform == Self.supportedPlatform,
              updateTime > 0,
              validity > 0,
              validity <= Self.maxValiditySeconds,
              updateTime <= nowMillis + Self.maxFutureSkewMillis,
              translation.isEmpty == false,
              tts.isEmpty == false,
              chat.isEmpty == false else { return false }
        return translationInfo?.apiKey.isEmpty == false
            && ttsInfo?.apiKey.isEmpty == false
            && chatInfo?.apiKey.isEmpty == false
    }

    /// 二维码自带过期时间（毫秒时间戳），由生成时间 + 有效期推得
    var expireTimeMillis: Int64 {
        return updateTime + validity * 1000
    }

    /// 是否已过期
    /// - Parameter nowMillis: 当前毫秒时间戳，便于校验方统一时间基准
    func isExpired(nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        return nowMillis >= expireTimeMillis
    }
}
