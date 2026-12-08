//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation

enum TranslationMode: String, CaseIterable {
    case machine
    case voiceV2 = "v2"

    var displayName: String {
        switch self {
        case .machine: return "机器翻译"
        case .voiceV2: return "同传 2.0"
        }
    }

    var badgeText: String {
        switch self {
        case .machine: return "机器翻译模式"
        case .voiceV2: return "同声传译 2.0"
        }
    }

    var description: String {
        switch self {
        case .machine: return "语音 → 文本\n仅文字翻译输出"
        case .voiceV2: return "语音 → 文本\n语音识别 + 文字翻译同步"
        }
    }
}

enum SpeechSpeed: String, CaseIterable {
    case slow = "较慢"
    case normal = "正常"
    case fast = "较快"
}

struct LanguageOption: Identifiable, Equatable {
    let id = UUID()
    let code: String
    let name: String

    static let chinese = LanguageOption(code: "zh", name: "中文（简体）")
    static let english = LanguageOption(code: "en", name: "English")
}
