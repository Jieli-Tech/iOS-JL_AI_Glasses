//
//  AIRecordTranscribeCoordinator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVFoundation
import Foundation
import RxSwift
import RxCocoa
import RswiftResources
import JLLogHelper

/// 转写业务状态
enum AIRecordTranscribeState: Equatable {
    case idle
    case transcribing
    case finished
    case failed(String)
}

/// 转写业务编排器
///
/// 负责：配置映射、音频源解析、调用 `RecognitionEngine`、完成后写库。
final class AIRecordTranscribeCoordinator {

    let state = BehaviorRelay<AIRecordTranscribeState>(value: .idle)
    /// 开始时评估出的上传预估秒数（不含 10s 缓冲）
    let estimatedUploadSeconds: Int
    /// 转写成功后的识别会话 ID
    private(set) var sessionId = ""
    /// 本次识别是否被其它识别任务打断
    private(set) var wasInterrupted = false
    /// 当前记录 ID，供队列去重
    var itemId: String {
        item.id
    }

    private let item: AITranslateRecordItem
    private var engineBag = DisposeBag()
    private var runSessionId = ""

    init(item: AITranslateRecordItem) {
        self.item = item
        estimatedUploadSeconds = Self.estimateUploadSeconds(item: item)
    }

    // MARK: - Public

    func start(config: ConvertTranslateConfig) {
        guard let audioURL = resolveAudioURL() else {
            state.accept(.failed(R.string.localizable.audioFileNotFound()))
            return
        }

        let mapped = map(config)
        wasInterrupted = false
        state.accept(.transcribing)

        engineBag = DisposeBag()
        runSessionId = ""
        // 只处理本会话的状态事件，避免把上一轮 persisted 或其它任务的状态当作自己的
        RecognitionEngine.shared.events
            .observe(on: MainScheduler.asyncInstance)
            .filter { [weak self] event in
                guard let self = self else { return false }
                return !self.runSessionId.isEmpty && event.sessionId == self.runSessionId
            }
            .subscribe(onNext: { [weak self] event in
                self?.handle(engineEvent: event)
            })
            .disposed(by: engineBag)

        runSessionId = RecognitionEngine.shared.recognize(
            url: audioURL,
            mode: mapped.mode,
            config: mapped.asrConfig,
            sourceLanguage: mapped.sourceLanguage,
            targetLanguage: mapped.targetLanguage,
            recordItemId: item.id
        )
    }

    func cancel() {
        RecognitionEngine.shared.cancel()
        engineBag = DisposeBag()
        state.accept(.idle)
    }

    // MARK: - 上传时间评估

    /// 开始时根据音频时长和拆分上传节流速度评估一次上传秒数。
    private static func estimateUploadSeconds(item: AITranslateRecordItem) -> Int {
        guard let url = resolvedAudioURL(item: item) else { return 20 }
        let duration = CMTimeGetSeconds(AVURLAsset(url: url).duration)
        guard duration.isFinite, duration > 0 else { return 20 }

        let config = StreamingASRConfig.speakerSeparationPreset
        let sendInterval: Int
        switch config.paceMode {
        case .fast:
            sendInterval = config.sendIntervalMilliseconds
        case .realtime:
            sendInterval = config.chunkMilliseconds
        }
        let uploadSeconds = duration * Double(sendInterval) / Double(config.chunkMilliseconds)
        return max(1, Int(ceil(uploadSeconds)))
    }

    private static func resolvedAudioURL(item: AITranslateRecordItem) -> URL? {
        guard let url = item.audioURL, FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return url
    }

    // MARK: - 配置映射

    private struct MappedConfig {
        let mode: RecognitionMode
        let asrConfig: StreamingASRConfig
        let sourceLanguage: String
        let targetLanguage: String
    }

    private func map(_ config: ConvertTranslateConfig) -> MappedConfig {
        let mode: RecognitionMode = config.translateEnabled ? .translate(.s2t) : .asrOnly
        let sourceLanguage = sourceLanguageCode(config.audioLanguage)
        let targetLanguage = targetLanguageCode(config.targetLanguage)

        var asrConfig = StreamingASRConfig.speakerSeparationPreset
        asrConfig.language = asrLanguage(config.audioLanguage)

        // 说话人分离要求语言为空或 zh-CN，非中文时关闭
        if config.audioLanguage != .chinese, config.audioLanguage != .auto {
            asrConfig.enableSpeakerInfo = false
        }

        return MappedConfig(
            mode: mode,
            asrConfig: asrConfig,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage
        )
    }

    private func asrLanguage(_ language: ConvertAudioLanguage) -> String {
        switch language {
        case .chinese:
            return "zh-CN"
        case .english:
            return "en-US"
        case .cantonese:
            return "yue-CN"
        case .japanese:
            return "ja-JP"
        case .korean:
            return "ko-KR"
        case .auto:
            return ""
        }
    }

    private func sourceLanguageCode(_ language: ConvertAudioLanguage) -> String {
        switch language {
        case .chinese:
            return "zh"
        case .english:
            return "en"
        case .japanese:
            return "ja"
        case .korean:
            return "ko"
        case .cantonese, .auto:
            return "zh"
        }
    }

    private func targetLanguageCode(_ language: ConvertTranslateLanguage) -> String {
        switch language {
        case .chinese:
            return "zh"
        case .english:
            return "en"
        case .japanese:
            return "ja"
        case .korean:
            return "ko"
        case .german:
            return "de"
        case .french:
            return "fr"
        case .russian:
            return "ru"
        }
    }

    // MARK: - 音频源

    private func resolveAudioURL() -> URL? {
        Self.resolvedAudioURL(item: item)
    }

    // MARK: - 状态处理

    private func handle(engineEvent: RecognitionEvent) {
        switch engineEvent.state {
        case .persisted:
            persistResult(sessionId: engineEvent.sessionId)

        case .noSpeech:
            engineBag = DisposeBag()
            JLLogManager.logLevel(.WARN, content: "[Transcribe] 未识别到语音文字 session=\(runSessionId)")
            state.accept(.failed(R.string.localizable.noSpeechWasRecognizedInTheAudio()))

        case .idle:
            // 仅在本次会话被其它识别任务取消时出现
            engineBag = DisposeBag()
            wasInterrupted = true
            JLLogManager.logLevel(.WARN, content: "[Transcribe] 识别会话被其它任务打断 session=\(runSessionId)")
            state.accept(.failed(R.string.localizable.transcriptionFailed()))

        case .failed(let message):
            engineBag = DisposeBag()
            JLLogManager.logLevel(.ERROR, content: "[Transcribe] 识别失败: \(message)")
            state.accept(.failed(R.string.localizable.transcriptionFailed()))

        default:
            break
        }
    }

    private func persistResult(sessionId: String) {
        self.sessionId = sessionId
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                try AIRecordDataManager.shared.markTranscribed(id: self.item.id, recognitionSessionId: sessionId)
                DispatchQueue.main.async {
                    self.engineBag = DisposeBag()
                    self.state.accept(.finished)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[Transcribe] 保存失败: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.engineBag = DisposeBag()
                    self.state.accept(.failed(R.string.localizable.saveFailed()))
                }
            }
        }
    }
}
