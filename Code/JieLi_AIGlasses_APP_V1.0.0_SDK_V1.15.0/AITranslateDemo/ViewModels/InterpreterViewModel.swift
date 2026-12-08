//
//  InterpreterViewModel.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI
import Combine
import os.log

class InterpreterViewModel: ObservableObject {

    // MARK: - Pipeline State

    enum PipelineState: Equatable {
        case idle
        case recording
        case error(String)
    }

    // MARK: - Published Properties

    @Published var sourceLanguage: LanguageOption = .chinese
    @Published var targetLanguage: LanguageOption = .english
    @Published var mode: TranslationMode = .machine

    @Published var pipelineState: PipelineState = .idle
    @Published var isRecording: Bool = false
    @Published var isLoading: Bool = false

    @Published var sourceText: String = ""
    @Published var definiteSourceText: String = ""

    @Published var targetText: String = ""
    @Published var definiteTargetText: String = ""

    // MARK: - Engine Instances

    private let recorder = PCMRecorder()
    private let translateMgr = VolcesTranslateMgr()
    private let simulMgr = SimulInterpretMgr()
    private let dispatcher = TranslateSubtitleDispatcher()
    private let endpointDetector = EndpointDetector()

    private var cancellables = Set<AnyCancellable>()

    /// 同传 2.0 的配置来源
    var settingsViewModel: SettingsViewModel?

    // MARK: - 记录保存去重

    private var lastSavedTextHash: Int = 0

    // MARK: - Computed Properties

    var sourceCardLabel: String { "原文 · \(sourceLanguage.name)" }
    var targetCardLabel: String { "译文 · \(targetLanguage.name)" }
    var sourcePlaceholder: String { "说出的话会实时显示在这里" }
    var targetPlaceholder: String { "Spoken words will appear here in real time" }

    var micHintText: String {
        switch pipelineState {
        case .idle:   return "轻触麦克风开始 / 停止识别"
        case .recording: return "正在识别并翻译..."
        case .error:  return "出错了，轻触重试"
        }
    }

    // MARK: - Init

    init() {
        setupPipeline()
    }

    // MARK: - Pipeline Setup

    private func setupPipeline() {
        // 监听同传 2.0 语音模式变更，自动重启会话
        NotificationCenter.default.publisher(for: .simulVoiceModeDidChange)
            .sink { [weak self] _ in
                guard let self = self, self.mode == .voiceV2, self.isRecording else { return }
                self.restartV2Session()
            }
            .store(in: &cancellables)

        recorder.onAudioData = { [weak self] pcmData in
            if self?.mode == .voiceV2 {
                self?.simulMgr.sendAudioData(pcmData)
            } else {
                self?.translateMgr.sendAudioData(pcmData)
            }
            self?.endpointDetector.feedAudio()
        }

        recorder.onPermissionDenied = { [weak self] in
            DispatchQueue.main.async {
                self?.pipelineState = .error("麦克风权限未开启，请在设置中授权")
            }
        }

        recorder.onError = { [weak self] error in
            DispatchQueue.main.async {
                self?.pipelineState = .error(error.localizedDescription)
            }
        }

        // 原文流式输出（machine 模式）
        dispatcher.$sourceOutput
            .receive(on: DispatchQueue.main)
            .sink { [weak self] out in
                self?.sourceText = out.subtitleText
                if !out.definiteText.isEmpty {
                    self?.definiteSourceText = out.definiteText
                }
            }
            .store(in: &cancellables)

        // 译文流式输出（machine 模式）
        dispatcher.$targetOutput
            .receive(on: DispatchQueue.main)
            .sink { [weak self] out in
                self?.targetText = out.subtitleText
                if !out.definiteText.isEmpty {
                    self?.definiteTargetText = out.definiteText
                }
            }
            .store(in: &cancellables)



        endpointDetector.onEndpoint = { [weak self] in
            self?.translateMgr.endAudioData()
        }
    }

    // MARK: - Public Actions

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    func swapLanguages() {
        if isRecording {
            stopRecording()
        }
        swap(&sourceLanguage, &targetLanguage)
    }

    // MARK: - Recording Lifecycle

    func startRecording() {
        recorder.requestPermission { [weak self] granted in
            guard granted else { return }
            DispatchQueue.main.async {
                self?.beginRecording()
            }
        }
    }

    private func beginRecording() {
        sourceText = ""
        definiteSourceText = ""
        targetText = ""
        definiteTargetText = ""
        dispatcher.reset()
        dispatcher.reset()

        os_log(.info, "[InterpreterVM] beginRecording mode=%@", self.mode == .voiceV2 ? "v2" : "machine")
        if mode == .voiceV2 {
            beginRecordingV2()
        } else {
            beginRecordingMachine()
        }
    }

    private func beginRecordingMachine() {
        dispatcher.configure(
            sourceLanguage: sourceLanguage.toVolcesCode(),
            targetLanguages: [targetLanguage.toVolcesCode()]
        )

        translateMgr.startTranslation(
            sourceLanguage: sourceLanguage.toVolcesCode(),
            targetLanguages: [targetLanguage.toVolcesCode()],
            onResponse: { [weak self] response in
                self?.dispatcher.dispatch(response)
            },
            onConnectionChange: { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .connected:
                        self?.isLoading = false
                    case .connecting:
                        self?.isLoading = true
                    case .disconnected:
                        self?.handleASRDisconnect()
                    case .error(let msg):
                        self?.handleASRError(msg)
                    }
                }
            }
        )

        do {
            try recorder.startRecording()
            isRecording = true
            pipelineState = .recording
        } catch {
            pipelineState = .error(error.localizedDescription)
        }
    }

    // 标记 v2 录音是否应启动（sessionReady 后才真正开始）
    private var v2PendingRecording = false

    private func beginRecordingV2() {
        let v2Mode = settingsViewModel?.voiceEnabled == true ? "s2s" : "s2t"
        os_log(.info, "[InterpreterVM] beginRecordingV2 mode=%@ voiceEnabled=%d (等待 sessionReady 后开始录音)", v2Mode, settingsViewModel?.voiceEnabled == true ? 1 : 0)

        v2PendingRecording = true

        dispatcher.configure(
            sourceLanguage: sourceLanguage.toVolcesCode(),
            targetLanguages: [targetLanguage.toVolcesCode()]
        )

        simulMgr.start(
            sourceLanguage: sourceLanguage.toVolcesCode(),
            targetLanguage: targetLanguage.toVolcesCode(),
            mode: v2Mode,
            onResponse: { [weak self] response in
                self?.dispatcher.dispatch(response)
            },
            onStateChange: { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .sessionReady:
                        self?.isLoading = false
                        // ★ session 就绪后才启动录音，确保 StartSession 先到达服务端
                        self?.startV2RecordingIfPending()
                    case .connecting:
                        self?.isLoading = true
                    case .disconnected:
                        self?.handleASRDisconnect()
                    case .error(let msg):
                        self?.handleASRError(msg)
                    }
                }
            }
        )
    }

    private func startV2RecordingIfPending() {
        guard v2PendingRecording else { return }
        v2PendingRecording = false
        do {
            try recorder.startRecording()
            isRecording = true
            pipelineState = .recording
            os_log(.info, "[InterpreterVM] sessionReady → 录音已启动")
        } catch {
            pipelineState = .error(error.localizedDescription)
            os_log(.error, "[InterpreterVM] 启动录音失败: %{public}@", error.localizedDescription)
        }
    }

    func stopRecording() {
        os_log(.info, "[InterpreterVM] stopRecording mode=%@", mode == .voiceV2 ? "v2" : "machine")
        if mode == .voiceV2 {
            simulMgr.stop()
        } else {
            translateMgr.endAudioData()
        }
        endpointDetector.reset()
        saveRecordIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            self.recorder.stopRecording()
            if self.mode == .voiceV2 {
                let audioPath = self.simulMgr.accumulatedAudio.isEmpty
                    ? nil
                    : SimulAudioStore.save(audioData: self.simulMgr.accumulatedAudio)
                self.saveV2Record(audioFilePath: audioPath)
            }
            self.translateMgr.stop()
            self.isRecording = false
            self.isLoading = false
            self.pipelineState = .idle
        }
    }

    // MARK: - 保存翻译记录

    private func saveV2Record(audioFilePath: String?) {
        os_log(.info, "[InterpreterVM] saveV2Record audioPath=%@", audioFilePath ?? "nil")
        let source = definiteSourceText
        let target = definiteTargetText
        guard !source.isEmpty, !target.isEmpty else { return }

        let hash = "\(source)|\(target)".hashValue
        guard hash != lastSavedTextHash else { return }
        lastSavedTextHash = hash

        var extras = TranslationExtras(
            sourceLanguage: sourceLanguage.code,
            targetLanguage: targetLanguage.code,
            sourceLanguageName: sourceLanguage.name,
            targetLanguageName: targetLanguage.name,
            translationMode: mode.rawValue
        )
        extras.audioFilePath = audioFilePath

        TranslationRecordManager.shared.insert(
            sourceText: source,
            targetText: target,
            extras: extras
        )
        NotificationCenter.default.post(name: .translationRecordDidSave, object: nil)
    }

    private func saveRecordIfNeeded() {
        if mode == .voiceV2 { return } // v2 走 saveV2Record
        let source = definiteSourceText
        let target = definiteTargetText
        guard !source.isEmpty, !target.isEmpty else { return }

        let hash = "\(source)|\(target)".hashValue
        guard hash != lastSavedTextHash else { return }
        lastSavedTextHash = hash

        let extras = TranslationExtras(
            sourceLanguage: sourceLanguage.code,
            targetLanguage: targetLanguage.code,
            sourceLanguageName: sourceLanguage.name,
            targetLanguageName: targetLanguage.name,
            translationMode: mode.rawValue
        )

        TranslationRecordManager.shared.insert(
            sourceText: source,
            targetText: target,
            extras: extras
        )

        NotificationCenter.default.post(name: .translationRecordDidSave, object: nil)
    }

    // MARK: - 重启同传 2.0 会话

    private func restartV2Session() {
        let v2Mode = settingsViewModel?.voiceEnabled == true ? "s2s" : "s2t"
        os_log(.info, "[InterpreterVM] restartV2Session → %@", v2Mode)
        simulMgr.stop()
        dispatcher.reset()
        dispatcher.configure(
            sourceLanguage: sourceLanguage.toVolcesCode(),
            targetLanguages: [targetLanguage.toVolcesCode()]
        )
        sourceText = ""
        definiteSourceText = ""
        targetText = ""
        definiteTargetText = ""


        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            self.simulMgr.start(
                sourceLanguage: self.sourceLanguage.toVolcesCode(),
                targetLanguage: self.targetLanguage.toVolcesCode(),
                mode: v2Mode,
                onResponse: { [weak self] response in
                    self?.dispatcher.dispatch(response)
                },
                onStateChange: { [weak self] state in
                    DispatchQueue.main.async {
                        switch state {
                        case .sessionReady:
                            self?.isLoading = false
                        case .connecting:
                            self?.isLoading = true
                        case .disconnected:
                            break
                        case .error(let msg):
                            self?.handleASRError(msg)
                        }
                    }
                }
            )
        }
    }

    // MARK: - ASR Exception Handling

    private func handleASRDisconnect() {
        v2PendingRecording = false
        recorder.stopRecording()
        translateMgr.stop()
        simulMgr.stop()
        isRecording = false
        isLoading = false
        pipelineState = .idle
        endpointDetector.reset()
    }

    private func handleASRError(_ msg: String) {
        v2PendingRecording = false
        recorder.stopRecording()
        translateMgr.stop()
        simulMgr.stop()
        isRecording = false
        isLoading = false
        pipelineState = .error(msg)
        endpointDetector.reset()
    }
}

// MARK: - LanguageOption Extension

extension LanguageOption {
    func toVolcesCode() -> String {
        code
    }
}
