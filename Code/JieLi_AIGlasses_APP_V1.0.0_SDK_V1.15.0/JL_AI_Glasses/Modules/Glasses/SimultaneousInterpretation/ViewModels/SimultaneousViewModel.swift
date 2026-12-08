//
//  SimultaneousViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JL_BLEKit
import JLAudioUnitKit
import JLLogHelper

// MARK: - Input / Output

final class SimultaneousViewModel: NSObject {

    struct Input {
        let viewDidLoad: Observable<Void>
        let togglePlayPause: Observable<Void>
        let stopSession: Observable<Void>
        let backAction: Observable<Void>
        let toggleAudioOutput: Observable<Void>
    }

    struct Output {
        let sessions: Driver<[TranslationSession]>
        let isTranslating: Driver<Bool>
        let audioOutputEnabled: Driver<Bool>
        let elapsedTime: Driver<String>
        let pcmForSpectrogram: Signal<Data>
        let connectionState: Driver<TranslateHelperState>
        let errorMessage: Signal<String>
    }

    // MARK: - Relays

    private let sessionsRelay = BehaviorRelay<[TranslationSession]>(value: [])
    private let isTranslatingRelay = BehaviorRelay<Bool>(value: false)
    private let audioOutputEnabledRelay = BehaviorRelay<Bool>(value: true)
    private let elapsedTimeRelay = BehaviorRelay<String>(value: "00:00:00")
    private let pcmRelay = PublishRelay<Data>()
    private let errorRelay = PublishRelay<String>()

    // MARK: - 管线组件

    private var translationManager: JLTranslationManager?

    /// PCM → OPUS 编码器（defaultJL 无头配置），TTS 音频下发设备用
    private var opusEncoder: JLOpusEncoder?

    /// A2DP PCM 流播放器（16kHz/16bit/mono）
    private var pcmPlayer: JLAudioUnitPlayer?

    // MARK: - 计时器

    private var timer: Timer?
    private var elapsedSeconds: Int = 0

    // MARK: - 会话

    private var currentSessionId: String?

    // MARK: - 语言配置

    private var sourceLang = "zh"
    private var targetLang = "en"
    private var translationMode: SimultaneousLanguageViewModel.TranslationMode = .play

    // MARK: - 字幕追踪

    private var ttsBuffer = Data()

    // MARK: - 初始化防护

    private var pipelineInitialized = false

    // MARK: - Rx

    private let disposeBag = DisposeBag()

    // MARK: - 语言配置

    func configure(sourceCode: String, targetCode: String, mode: SimultaneousLanguageViewModel.TranslationMode) {
        sourceLang = sourceCode
        targetLang = targetCode
        translationMode = mode
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ⚙ 语言配置: \(sourceCode)→\(targetCode), mode=\(mode)")
    }

    // MARK: - Transform

    func transform(input: Input) -> Output {

        input.viewDidLoad
            .take(1)
            .subscribe(onNext: { [weak self] in
                self?.setupAudioPipeline()
            })
            .disposed(by: disposeBag)

        input.togglePlayPause
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                if self.isTranslatingRelay.value {
                    JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ⏸ 暂停翻译")
                self.pauseTranslation()
                } else {
                    self.startTranslation()
                }
            })
            .disposed(by: disposeBag)

        Observable.merge(input.stopSession, input.backAction)
            .subscribe(onNext: { [weak self] in
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🛑 收到终止指令")
                self?.terminate()
            })
            .disposed(by: disposeBag)

        input.toggleAudioOutput
            .scan(audioOutputEnabledRelay.value) { current, _ in !current }
            .do(onNext: { v in JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔊 音频下发: \(v)") }).bind(to: audioOutputEnabledRelay)
            .disposed(by: disposeBag)

        return Output(
            sessions: sessionsRelay.asDriver(),
            isTranslating: isTranslatingRelay.asDriver(),
            audioOutputEnabled: audioOutputEnabledRelay.asDriver(),
            elapsedTime: elapsedTimeRelay.asDriver(),
            pcmForSpectrogram: pcmRelay.asSignal(),
            connectionState: TranslateHelper.shared.state.asDriver(),
            errorMessage: errorRelay.asSignal()
        )
    }

    // MARK: - Pipeline 初始化

    private func setupAudioPipeline() {
        guard !pipelineInitialized else { return }
        pipelineInitialized = true

        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔌 开始初始化音频管线")
        TranslateHelper.shared.reset()

        guard let uuid = BleManager.shared.activeDeviceUUID,
              let entity = BleManager.shared.connectedDevices.first(where: { $0.mUUID == uuid }) else {
            JLLogManager.logLevel(.ERROR, content: "[SimulVM] 无已连接设备")
            errorRelay.accept("未连接设备")
            return
        }
        let mgr = entity.mCmdManager

        // ① JLTranslationManager → 启动录音翻译模式
        translationManager = JLTranslationManager(delegate: self, manager: mgr, result: { [weak self] success, err in
            if success {
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ✅ TranslationManager 初始化成功")
                self?.startTranslationMode()
            } else {
                let msg = err?.localizedDescription ?? "初始化失败"
                JLLogManager.logLevel(.ERROR, content: "[SimulVM] ❌ TranslationManager 初始化失败: \(msg)")
                self?.errorRelay.accept(msg)
            }
        })

        // ② JLOpusEncoder（defaultJL 无头配置，可复用）
        self.opusEncoder = JLOpusEncoder(format: .defaultJL(), delegate: self)

        // ③ A2DP PCM 流播放器（16kHz/16bit/mono）
        var format = AudioStreamBasicDescription()
        format.mSampleRate = 16000
        format.mFormatID = kAudioFormatLinearPCM
        format.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
        format.mBitsPerChannel = 16
        format.mChannelsPerFrame = 1
        format.mBytesPerFrame = 2
        format.mBytesPerPacket = 2
        format.mFramesPerPacket = 1
        pcmPlayer = JLAudioUnitPlayer(pcmFormat: format)

        // ④ 监听 TranslateHelper
        observeTranslateHelper()
    }

    private func startTranslationMode() {
        let mode = JLTranslateSetMode()
        mode.modeType = .recordTranslate
        mode.channel = 1
        mode.sampleRate = 16000
        mode.dataType = JL_SpeakDataType(rawValue: 0x02)! // OPUS

        translationManager?.trStartTranslate(mode, block: { [weak self] status, err in
            if status == .success {
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ✅ 录音翻译模式启动成功 → 自动开始翻译")
                self?.startTranslation()
            } else {
                let msg = err?.localizedDescription ?? "未知错误"
                JLLogManager.logLevel(.ERROR, content: "[SimulVM] ❌ 启动录音翻译模式失败: \(msg)")
                self?.errorRelay.accept(msg)
            }
        })
    }

    // MARK: - 翻译控制

    func startTranslation() {
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 开始翻译, currentSessionId=\(currentSessionId ?? "nil")")
        // 每次启动都创建新 session（暂停后 currentSessionId 已被清空）
        if currentSessionId == nil {
            let session = TranslationDataManager.shared.createSession()
            currentSessionId = session.id
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 新Session: \(session.id)")
            refreshSessions()
        }
        PermissionManager.shared.require([.microphone], onDenied: {
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 麦克风未授权")
        }, onGranted: { [weak self] in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 麦克风权限已授权")
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 TranslateHelper.start, \(self.sourceLang)→\(self.targetLang)")
            TranslateHelper.shared.start(
                sourceLanguage: self.sourceLang,
                targetLanguage: self.targetLang,
                mode: "s2s"
            )
            self.isTranslatingRelay.accept(true)
            self.pcmPlayer?.play()
            self.startTimer()
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🎙 启动手机麦克风...")
            self.startMicRecording()
        })
    }

    func pauseTranslation() {
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ⏸ 暂停翻译, 清除Session: \(currentSessionId ?? "nil")")
        TranslateHelper.shared.stop()
        JLAudioRecoder.shared.stop()
        isTranslatingRelay.accept(false)
        pcmPlayer?.stop()
        stopTimer()
        currentSessionId = nil
        ttsBuffer = Data()
    }

    func terminate() {
        TranslateHelper.shared.reset()
        JLAudioRecoder.shared.stop()
        translationManager?.trExitMode({  _, _ in
            JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔌 退出录音翻译模式")
        })
        translationManager?.trDestory()
        pcmPlayer?.stop()
        pcmPlayer = nil

        stopTimer()
        isTranslatingRelay.accept(false)
        elapsedSeconds = 0
        elapsedTimeRelay.accept("00:00:00")

        if let sid = currentSessionId {
            TranslationDataManager.shared.removeSessionIfEmpty(sessionId: sid)
        }
        currentSessionId = nil
        // 退出同传模式后恢复蓝牙耳机采麦
        JLAudioSessionManager.shared.deactivate()
        ttsBuffer = Data()
    }

    // MARK: - 麦克风采集

    private func startMicRecording() {
        do {
            try JLAudioRecoder.shared.startRecording(frameCallback: { [weak self] pcmData in
                guard let self = self else { return }
                // PCM 直送云端翻译
                TranslateHelper.shared.sendAudio(pcmData)
                // PCM 推声波显示
                self.pcmRelay.accept(pcmData)
            }, config: .default)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[SimulVM] ❌ 启动麦克风失败: \(error.localizedDescription)")
            errorRelay.accept("麦克风启动失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 计时器

    private func startTimer() {
        timer?.invalidate()
        elapsedSeconds = 0
        elapsedTimeRelay.accept(formatTime(0))
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.elapsedSeconds += 1
            self.elapsedTimeRelay.accept(self.formatTime(self.elapsedSeconds))
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    // MARK: - TranslateHelper 监听

    private func observeTranslateHelper() {
        // 原文
        TranslateHelper.shared.sourceSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.currentSessionId else { return }
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 📝 原文更新 sid=\(String(sid.prefix(8))) text='\(String(output.subtitleText.prefix(30)))' definite='\(String(output.definiteText.prefix(30)))'")
                TranslationDataManager.shared.updateCurrentSource(sessionId: sid, text: output.subtitleText)
                self.refreshSessions()
            })
            .disposed(by: disposeBag)

        // 译文
        TranslateHelper.shared.targetSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.currentSessionId else { return }
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 📝 译文更新 sid=\(String(sid.prefix(8))) text='\(String(output.subtitleText.prefix(30)))' definite='\(String(output.definiteText.prefix(30)))'")
                TranslationDataManager.shared.updateCurrentTarget(sessionId: sid, text: output.subtitleText, isDefinite: true)
                self.refreshSessions()
            })
            .disposed(by: disposeBag)

        // TTS 音频 → 播放/下发设备
        TranslateHelper.shared.ttsAudio
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] audio in
                guard let self = self, !audio.isEmpty else { return }
                self.ttsBuffer.append(audio)
                self.sendAudioToDevice(audio)
            })
            .disposed(by: disposeBag)

        // TTS 句子结束 → 归档当前句音频（与文字对齐）
        TranslateHelper.shared.ttsSentenceEnd
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                guard let self = self, let sid = self.currentSessionId else { return }
                let audio = self.ttsBuffer
                self.ttsBuffer = Data()
                TranslationDataManager.shared.finalizeCurrent(sessionId: sid, ttsAudio: audio)
                self.refreshSessions()
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔔 TTS句子结束，归档 \(audio.count)bytes")
            })
            .disposed(by: disposeBag)

        // 连接状态
        TranslateHelper.shared.state
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🌐 AST状态: \(String(describing: state))")
                if case .error(let msg) = state {
                    self?.errorRelay.accept(msg)
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 音频下发设备

    /// TTS PCM → 设备播放
    /// - A2DP 启用 → PCM 通过 JLAudioUnitPlayer 播放
    /// - A2DP 未启用 → OPUS 编码后 trWriteAudio 下发设备播放
    private func sendAudioToDevice(_ pcmData: Data) {
        guard audioOutputEnabledRelay.value, let mgr = translationManager else { return }

        if mgr.trIsPlayWithA2dp() {
            pcmPlayer?.appendPCMData(pcmData)
        } else {
            opusEncoder?.opusEncode(pcmData)
        }
//        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔊 下发TTS \(pcmData.count)bytes, A2DP=\(mgr.trIsPlayWithA2dp())")
    }

    private func refreshSessions() {
        // 只展示当前会话，避免把历史会话全部带进同传实时列表
        guard let sid = currentSessionId,
              let session = TranslationDataManager.shared.allSessions.first(where: { $0.id == sid }) else {
            sessionsRelay.accept([])
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 📋 refreshSessions: 当前session=\(String(sid.prefix(8)))")
        sessionsRelay.accept([session])
    }
}

// MARK: - JLTranslationManagerDelegate

extension SimultaneousViewModel: JLTranslationManagerDelegate {

    func onInitSuccess(_ uuid: String) {
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ✅ onInitSuccess: \(uuid)")
    }

    func onModeChange(_ uuid: String, mode: JLTranslateSetMode) {
        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] ✅ onModeChange, type: \(mode.modeType.rawValue)")
    }

    func onReceiveAudioData(_ uuid: String, audioData: JLTranslateAudio) {
        // 同声传译模式下设备不推送音频，由手机麦克风采集
    }

    func onError(_ uuid: String, error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[SimulVM] ❌ TranslationManager 错误: \(error.localizedDescription)")
        errorRelay.accept(error.localizedDescription)
    }
}

// MARK: - JLOpusEncoderDelegate

extension SimultaneousViewModel: JLOpusEncoderDelegate {
    func opusEncoder(_ encoder: JLOpusEncoder, data: Data?, error: Error?) {
        guard let opusData = data, let mgr = translationManager else { return }
        let audio = JLTranslateAudio()
        audio.sourceType = JLTranslateAudioSourceType(rawValue: 1)! // DeviceMic
        audio.audioType = JL_SpeakDataType(rawValue: 0x02)!         // OPUS
//        JLLogManager.logLevel(.DEBUG, content: "[SimulVM] 🔊 OPUS编码完成 \(opusData.count)bytes → trWriteAudio")
        mgr.trWrite(audio, translate: opusData)
    }
}
