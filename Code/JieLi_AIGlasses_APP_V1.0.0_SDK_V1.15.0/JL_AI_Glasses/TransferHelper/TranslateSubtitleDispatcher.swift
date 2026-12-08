//
//  TranslateSubtitleDispatcher.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

// MARK: - 字幕输出快照

struct SubtitleOutput: Equatable {
    var subtitleText: String = ""
    var definiteText: String = ""
}

// MARK: - 流式字幕分流器

class TranslateSubtitleDispatcher {

    let sourceOutput = BehaviorRelay<SubtitleOutput>(value: SubtitleOutput())
    let targetOutput = BehaviorRelay<SubtitleOutput>(value: SubtitleOutput())

    private var sourceLanguage: String = "zh"
    private var targetLanguages: Set<String> = []

    // MARK: - Configuration

    func configure(sourceLanguage: String, targetLanguages: [String]) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguages = Set(targetLanguages)
        JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] ⚙ configure src=\(sourceLanguage) tgt=\(targetLanguages)")
        reset()
    }

    // MARK: - Dispatch

    private var dispatchCount = 0

    func dispatch(_ response: SpeechTranslateResponse) {
        let sub = response.subtitle
        let lang = sub.language

        dispatchCount += 1
        if dispatchCount <= 3 {
            let text = String(sub.text.prefix(20))
            JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] 📍 dispatch#\(dispatchCount) lang=\(lang) def=\(sub.definite) text='\(text)'")
        }

        if lang == sourceLanguage {
            var source = sourceOutput.value
            source.subtitleText = sub.text
            if sub.definite {
                source.definiteText += sub.text
                JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] ✅ 原文确定: '\(String(source.definiteText.suffix(20)))'")
            }
            sourceOutput.accept(source)
            JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] 📤 原文输出 sourceOutput sub='\(String(sub.text.prefix(20)))' def=\(sub.definite) definite='\(String(source.definiteText.prefix(20)))'")
        } else if targetLanguages.contains(lang) {
            var target = targetOutput.value
            target.subtitleText = sub.text
            if sub.definite {
                target.definiteText += sub.text
                JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] ✅ 译文确定: '\(String(target.definiteText.suffix(20)))'")
            }
            targetOutput.accept(target)
            JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] 📤 译文输出 targetOutput sub='\(String(sub.text.prefix(20)))' def=\(sub.definite) definite='\(String(target.definiteText.prefix(20)))'")
        } else {
            JLLogManager.logLevel(.DEBUG, content: "[Dispatcher] ⚠ 未知语言 lang='\(lang)' src='\(sourceLanguage)' tgt=\(targetLanguages)")
        }
    }

    // MARK: - Reset

    func reset() {
        dispatchCount = 0
        sourceOutput.accept(SubtitleOutput())
        targetOutput.accept(SubtitleOutput())
    }
}
