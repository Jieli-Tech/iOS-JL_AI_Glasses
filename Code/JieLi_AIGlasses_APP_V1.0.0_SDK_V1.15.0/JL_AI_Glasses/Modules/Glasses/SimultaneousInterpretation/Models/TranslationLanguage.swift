//
//  TranslationLanguage.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/5.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

/// 翻译语言模型
struct TranslationLanguage: Equatable {
    let code: String
    /// 本地化语言名（跟随系统语言）
    var name: String {
        switch code {
        case "zh": return R.string.localizable.chinese()
        case "en": return R.string.localizable.english()
        case "pt": return R.string.localizable.portuguese()
        case "es": return R.string.localizable.spanish()
        case "ja": return R.string.localizable.japanese()
        case "id": return R.string.localizable.indonesian()
        case "de": return R.string.localizable.german()
        case "fr": return R.string.localizable.french()
        default: return code
        }
    }
    let pinyin: String

    static func == (lhs: TranslationLanguage, rhs: TranslationLanguage) -> Bool {
        return lhs.code == rhs.code
    }

    /// 可用语言列表（仅 8 种）
    static let availableLanguages: [TranslationLanguage] = [
        TranslationLanguage(code: "zh", pinyin: "zhong wen"),
        TranslationLanguage(code: "en", pinyin: "ying yu"),
        TranslationLanguage(code: "pt", pinyin: "pu tao ya yu"),
        TranslationLanguage(code: "es", pinyin: "xi ban ya yu"),
        TranslationLanguage(code: "ja", pinyin: "ri yu"),
        TranslationLanguage(code: "id", pinyin: "yin ni yu"),
        TranslationLanguage(code: "de", pinyin: "de yu"),
        TranslationLanguage(code: "fr", pinyin: "fa yu")
    ]

    /// 常用语种（在列表顶部展示）
    static let commonLanguages: [TranslationLanguage] = {
        guard let zh = availableLanguages.first(where: { $0.code == "zh" }),
              let en = availableLanguages.first(where: { $0.code == "en" }) else {
            return []
        }
        return [zh, en]
    }()

    /// 全部语种按拼音首字母分组
    static let groupedLanguages: [(letter: String, languages: [TranslationLanguage])] = {
        let sorted = availableLanguages.sorted { $0.pinyin.localizedCompare($1.pinyin) == .orderedAscending }
        var result: [(letter: String, languages: [TranslationLanguage])] = []
        var currentLetter = ""
        var currentGroup: [TranslationLanguage] = []

        for lang in sorted {
            guard let firstChar = lang.pinyin.uppercased().first else { continue }
            let letter = String(firstChar)
            if letter != currentLetter {
                if !currentGroup.isEmpty {
                    result.append((currentLetter, currentGroup))
                }
                currentLetter = letter
                currentGroup = [lang]
            } else {
                currentGroup.append(lang)
            }
        }
        if !currentGroup.isEmpty {
            result.append((currentLetter, currentGroup))
        }
        return result
    }()
}
