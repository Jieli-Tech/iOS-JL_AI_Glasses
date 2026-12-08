//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import Combine

/// 流式字幕分流 — 按 language 字段将原文/译文分别路由，支持累积显示
class TranslateSubtitleDispatcher {

    /// 字幕输出快照（原文或译文）
    struct SubtitleOutput {
        /// 流式中间结果（未确定的句子片段，持续刷新）
        var subtitleText: String = ""
        /// 已确定文本（Definite 为 true 的句子累积拼接）
        var definiteText: String = ""
    }

    /// 原文输出
    @Published var sourceOutput = SubtitleOutput()
    /// 译文输出
    @Published var targetOutput = SubtitleOutput()

    private var sourceLanguage: String = "zh"
    private var targetLanguages: Set<String> = []

    // MARK: - Configuration

    /// 配置语言分流规则
    func configure(sourceLanguage: String, targetLanguages: [String]) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguages = Set(targetLanguages)
    }

    // MARK: - Dispatch

    /// 处理每次收到的字幕，按 language 字段路由到原文/译文输出
    func dispatch(_ response: SpeechTranslateResponse) {
        let sub = response.subtitle
        let lang = sub.language

        if lang == sourceLanguage {
            sourceOutput.subtitleText = sub.text
            if sub.definite {
                sourceOutput.definiteText += sub.text
            }
        } else if targetLanguages.contains(lang) {
            targetOutput.subtitleText = sub.text
            if sub.definite {
                targetOutput.definiteText += sub.text
            }
        }
    }

    // MARK: - Reset

    /// 清空状态
    func reset() {
        sourceOutput = SubtitleOutput()
        targetOutput = SubtitleOutput()
    }
}
