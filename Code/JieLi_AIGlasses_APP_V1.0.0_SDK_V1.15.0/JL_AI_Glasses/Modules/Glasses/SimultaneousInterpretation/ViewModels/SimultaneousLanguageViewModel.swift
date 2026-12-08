//
//  SimultaneousLanguageViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/5.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

/// 同声传译语言选择 ViewModel
final class SimultaneousLanguageViewModel {

    // MARK: - 模式

    enum TranslationMode {
        case play
        case receive
    }

    // MARK: - 输出

    /// 当前翻译模式（播放/接收）
    let translationMode = BehaviorRelay<TranslationMode>(value: .play)

    /// 源语言
    let sourceLanguage = BehaviorRelay<TranslationLanguage?>(value: nil)

    /// 目标语言
    let targetLanguage = BehaviorRelay<TranslationLanguage?>(value: nil)

    /// 是否已选择双语言（确定按钮可用条件）
    let isReady = BehaviorRelay<Bool>(value: false)

    private let disposeBag = DisposeBag()

    // MARK: - 初始化

    init() {
        if let zh = TranslationLanguage.availableLanguages.first(where: { $0.code == "zh" }),
           let en = TranslationLanguage.availableLanguages.first(where: { $0.code == "en" }) {
            sourceLanguage.accept(zh)
            targetLanguage.accept(en)
            isReady.accept(true)
        }
    }

    // MARK: - 操作

    /// 切换翻译模式
    func switchMode(_ mode: TranslationMode) {
        translationMode.accept(mode)
        JLLogManager.logLevel(.DEBUG, content: "[SimultaneousLangVM] 模式切换: \(mode)")
    }

    /// 选择源语言
    func selectSourceLanguage(_ lang: TranslationLanguage) {
        sourceLanguage.accept(lang)
        validateReady()
        JLLogManager.logLevel(.DEBUG, content: "[SimultaneousLangVM] 源语言: \(lang.name)")
    }

    /// 选择目标语言
    func selectTargetLanguage(_ lang: TranslationLanguage) {
        targetLanguage.accept(lang)
        validateReady()
        JLLogManager.logLevel(.DEBUG, content: "[SimultaneousLangVM] 目标语言: \(lang.name)")
    }

    /// 交换源语言与目标语言
    func swapLanguages() {
        let src = sourceLanguage.value
        let tgt = targetLanguage.value
        sourceLanguage.accept(tgt)
        targetLanguage.accept(src)
        JLLogManager.logLevel(.DEBUG, content: "[SimultaneousLangVM] 语言交换")
    }

    /// 确认选择
    func confirm() {
        guard let src = sourceLanguage.value, let tgt = targetLanguage.value else { return }
        JLLogManager.logLevel(.DEBUG, content: "[SimultaneousLangVM] 确认 - 源:\(src.code) 目标:\(tgt.code) 模式:\(translationMode.value)")
    }

    // MARK: - Private

    private func validateReady() {
        isReady.accept(sourceLanguage.value != nil && targetLanguage.value != nil)
    }
}
