//
//  TranslateHelper.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

// MARK: - 翻译助手状态

enum TranslateHelperState: Equatable {
    case idle
    case connecting
    case ready
    case error(String)
}

// MARK: - 翻译助手（RxSwift 响应式门面）

class TranslateHelper {

    static let shared = TranslateHelper()

    // MARK: - RxSwift 输出

    let state = BehaviorRelay<TranslateHelperState>(value: .idle)
    let sourceSubtitle = BehaviorRelay<SubtitleOutput>(value: SubtitleOutput())
    let targetSubtitle = BehaviorRelay<SubtitleOutput>(value: SubtitleOutput())
    let ttsAudio = BehaviorRelay<Data>(value: Data())
    let ttsSentenceEnd = PublishRelay<Void>()
    /// 静默端点检测触发（用于无显式结束包的场景，如眼镜端持续音频流）
    let endpointReached = PublishRelay<Void>()

    // MARK: - 内部组件

    private let mgr = SimulInterpretMgr()
    private let dispatcher = TranslateSubtitleDispatcher()
    private let endpointDetector = EndpointDetector()
    private let disposeBag = DisposeBag()

    private var currentSourceLang = "zh"
    private var currentTargetLang = "en"
    private var currentMode = "s2s"

    // MARK: - Init

    init() {
        JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 实例创建")
        setupEndpointDetector()
    }

    // MARK: - Public API

    func start(
        sourceLanguage: String = "zh",
        targetLanguage: String = "en",
        mode: String = "s2s"
    ) {
        JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 🚀 start \(sourceLanguage)→\(targetLanguage), mode=\(mode)")

        currentSourceLang = sourceLanguage
        currentTargetLang = targetLanguage
        currentMode = mode

        dispatcher.configure(sourceLanguage: sourceLanguage, targetLanguages: [targetLanguage])
        endpointDetector.reset()

        mgr.start(
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            mode: mode,
            onResponse: { [weak self] response in
                self?.handleResponse(response)
            },
            onStateChange: { [weak self] mgrState in
                self?.handleStateChange(mgrState)
            },
            onTTSData: { [weak self] ttsData in
                JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 🔊 TTS帧 \(ttsData.count)bytes")
                self?.ttsAudio.accept(ttsData)
            },
            onTTSSentenceEnd: { [weak self] in
                JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 🔔 TTS句子结束")
                self?.ttsSentenceEnd.accept(())
            }
        )
    }

    func sendAudio(_ pcmData: Data) {
        guard !pcmData.isEmpty else { return }
        mgr.sendAudioData(pcmData)
        endpointDetector.feedAudio()
    }

    func stop() {
        JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] ⏹ stop")
        endpointDetector.reset()
        mgr.stop()
    }

    func reset() {
        JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 🔄 reset")
        stop()
        state.accept(.idle)
        sourceSubtitle.accept(SubtitleOutput())
        targetSubtitle.accept(SubtitleOutput())
        ttsAudio.accept(Data())
        dispatcher.reset()
    }

    // MARK: - Private

    private var subtitleCount = 0

    private func handleResponse(_ response: SpeechTranslateResponse) {
        dispatcher.dispatch(response)
        let srcOutput = dispatcher.sourceOutput.value
        let tgtOutput = dispatcher.targetOutput.value

        sourceSubtitle.accept(srcOutput)
        targetSubtitle.accept(tgtOutput)

        subtitleCount += 1
        if subtitleCount <= 3 || subtitleCount % 20 == 0 {
            let text = String(response.subtitle.text.prefix(30))
            JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 📝 字幕#\(subtitleCount) lang=\(response.subtitle.language) def=\(response.subtitle.definite) text='\(text)'")
        }
    }

    private func handleStateChange(_ mgrState: SimulInterpretMgr.State) {
        JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] 🌐 AST状态变更: \(String(describing: mgrState))")
        switch mgrState {
        case .disconnected:
            state.accept(.idle)
        case .connecting:
            state.accept(.connecting)
        case .sessionReady:
            state.accept(.ready)
        case .error(let msg):
            state.accept(.error(msg))
        }
    }

    private func setupEndpointDetector() {
        endpointDetector.onEndpoint = { [weak self] in
            JLLogManager.logLevel(.DEBUG, content: "[TranslateHelper] ⏱ 静默检测触发 → stop")
            self?.endpointReached.accept(())
            self?.stop()
        }
    }
}
