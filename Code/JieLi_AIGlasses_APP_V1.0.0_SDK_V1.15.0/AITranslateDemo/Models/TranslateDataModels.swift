//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation

// MARK: - 火山引擎 SpeechTranslate 响应模型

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

struct ErrorResponse: Codable {
    let subtitle: String?
    let responseMetaData: ErrorResponseMetaData

    enum CodingKeys: String, CodingKey {
        case subtitle = "Subtitle"
        case responseMetaData = "ResponseMetaData"
    }
}

struct ErrorResponseMetaData: Codable {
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
