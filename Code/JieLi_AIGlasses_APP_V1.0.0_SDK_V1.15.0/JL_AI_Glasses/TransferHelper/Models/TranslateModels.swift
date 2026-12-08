//
//  TranslateModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - SpeechTranslate 响应模型

/// WebSocket 下行的正常响应
struct SpeechTranslateResponse: Codable {
    let subtitle: Subtitle
    let responseMetaData: ResponseMetaData

    enum CodingKeys: String, CodingKey {
        case subtitle = "Subtitle"
        case responseMetaData = "ResponseMetaData"
    }
}

struct Subtitle: Codable {
    let text: String
    let beginTime: Int
    let endTime: Int
    let definite: Bool
    let language: String
    let sequence: Int

    enum CodingKeys: String, CodingKey {
        case text = "Text"
        case beginTime = "BeginTime"
        case endTime = "EndTime"
        case definite = "Definite"
        case language = "Language"
        case sequence = "Sequence"
    }
}

struct ResponseMetaData: Codable {
    let requestId: String
    let action: String
    let version: String
    let service: String
    let region: String

    enum CodingKeys: String, CodingKey {
        case requestId = "RequestId"
        case action = "Action"
        case version = "Version"
        case service = "Service"
        case region = "Region"
    }
}

// MARK: - 错误响应模型

let kErrorCodeInternalError = "-500"

struct TranslateErrorResponse: Codable {
    let subtitle: String?
    let responseMetaData: TranslateErrorResponseMetaData

    enum CodingKeys: String, CodingKey {
        case subtitle = "Subtitle"
        case responseMetaData = "ResponseMetaData"
    }
}

struct TranslateErrorResponseMetaData: Codable {
    let requestId: String
    let action: String
    let version: String
    let service: String
    let region: String
    let error: ErrorDetail

    enum CodingKeys: String, CodingKey {
        case requestId = "RequestId"
        case action = "Action"
        case version = "Version"
        case service = "Service"
        case region = "Region"
        case error = "Error"
    }
}

struct ErrorDetail: Codable {
    let code: String
    let message: String

    enum CodingKeys: String, CodingKey {
        case code = "Code"
        case message = "Message"
    }
}

// MARK: - 语言选项

struct LanguageOption: Identifiable, Equatable {
    let id = UUID()
    let code: String
    let name: String

    static let chinese = LanguageOption(code: "zh", name: "中文（简体）")
    static let english = LanguageOption(code: "en", name: "English")
    static let japanese = LanguageOption(code: "ja", name: "日本語")
    static let korean = LanguageOption(code: "ko", name: "한국어")

    static let all: [LanguageOption] = [.chinese, .english, .japanese, .korean]
}

// MARK: - 翻译模式

enum TranslationMode: String, CaseIterable {
    case machine
    case voiceV2 = "v2"

    var displayName: String {
        switch self {
        case .machine: return "机器翻译"
        case .voiceV2: return "同传 2.0"
        }
    }
}
