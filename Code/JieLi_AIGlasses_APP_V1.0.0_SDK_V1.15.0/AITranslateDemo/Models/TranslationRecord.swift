
//
//  TranslationRecord.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 翻译历史记录 — 核心模型
///
/// # 扩展性说明
/// 固定高频字段（sourceText / targetText / createdAt）为独立列用于搜索和排序，
/// 所有可扩展业务参数统一归入 `extras` JSON 字段。新增参数只需在 `TranslationExtras`
/// 中加可选属性，**无需改表结构、无需数据迁移**。
struct TranslationRecord: Identifiable, Codable {
    let id: Int64
    let sourceText: String
    let targetText: String
    let createdAt: TimeInterval
    var extras: TranslationExtras

    /// 格式化后的时间字符串
    var formattedDate: String {
        let date = Date(timeIntervalSince1970: createdAt)
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        fmt.locale = Locale(identifier: "zh_CN")
        return fmt.string(from: date)
    }

    /// 语言方向描述（如 "中文 → English"）
    var languageDirection: String {
        let src = extras.sourceLanguageName ?? extras.sourceLanguage ?? "?"
        let tgt = extras.targetLanguageName ?? extras.targetLanguage ?? "?"
        return "\(src) → \(tgt)"
    }

    /// 翻译模式名
    var modeDisplayName: String {
        guard let raw = extras.translationMode else { return "" }
        return TranslationMode(rawValue: raw)?.displayName ?? raw
    }
}

// MARK: - 可扩展参数

/// 所有可扩展的业务参数集中于此
///
/// 后续新增参数只需在此 struct 声明可选属性，DB `extras` 字段的 JSON 自动兼容。
struct TranslationExtras: Codable {
    var sourceLanguage: String?
    var targetLanguage: String?
    var sourceLanguageName: String?
    var targetLanguageName: String?
    var translationMode: String?
    var audioFilePath: String?

    /// 构造核心必要参数，其余默认为 nil 等待后续扩展填充
    init(
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil,
        sourceLanguageName: String? = nil,
        targetLanguageName: String? = nil,
        translationMode: String? = nil
    ) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.sourceLanguageName = sourceLanguageName
        self.targetLanguageName = targetLanguageName
        self.translationMode = translationMode
    }
}
