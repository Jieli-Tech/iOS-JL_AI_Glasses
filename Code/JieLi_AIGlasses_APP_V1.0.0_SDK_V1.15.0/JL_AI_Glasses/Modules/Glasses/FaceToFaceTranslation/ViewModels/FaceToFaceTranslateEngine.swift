//
//  FaceToFaceTranslateEngine.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import RswiftResources
import JL_BLEKit
import JLAudioUnitKit
import JLLogHelper

/// 字幕累加器：已确定内容在前，实时识别内容在后
private struct SubtitleAccumulator {
    var definite = ""
    var live = ""
    var lastDefinite = ""

    mutating func apply(_ output: SubtitleOutput) {
        if output.definiteText != lastDefinite {
            definite = output.definiteText
            lastDefinite = output.definiteText
            live = ""
        } else {
            live = output.subtitleText
        }
    }

    var combined: String { definite + live }
}

/// 面对面翻译核心引擎
///
/// 负责双翻译器生命周期、设备翻译模式、Opus 编解码、麦克风切换与消息落库。
final class FaceToFaceTranslateEngine: NSObject {

    // MARK: - 输出

    let messagesRelay = BehaviorRelay<[ChatMessageInfo]>(value: [])
    let errorRelay = PublishRelay<String>()
    let phonePCMRelay = PublishRelay<Data>()
    let deviceSpeakingRelay = BehaviorRelay<Bool>(value: false)

    // MARK: - 组件

    private let pool = F2FTranslateHelperPool()
    private var translationManager: JLTranslationManager?
    private var deviceManager: JL_ManagerM?
    private var deviceAudioManager: JLDevAudioManager?
    private var opusDecoder: JLOpusDecoder?
    private var opusEncoder: JLOpusEncoder?
    private var pcmPlayer: JLAudioUnitPlayer?

    // MARK: - 配置

    private var phoneLang = "zh"
    private var glassesLang = "en"

    // MARK: - 会话/消息状态

    private var sessionId: String?
    private var currentPhoneMessageId: String?
    private var currentGlassesMessageId: String?
    private var phoneSourceAudio = Data()
    private var phoneTTSBuffer = Data()
    private var glassesSourceAudio = Data()
    private var glassesTTSBuffer = Data()
    private var isPhoneRecording = false
    private var isGlassesSpeaking = false
    private var isDeviceRecording = false
    private var isDeviceAudioIgnored = false
    private var deviceAudioPacketCount = 0
    private var isFaceToFaceModeReady = false
    private var isEntered = false
    private var phoneGeneration = 0
    private var glassesGeneration = 0

    private var phoneSourceAcc = SubtitleAccumulator()
    private var phoneTargetAcc = SubtitleAccumulator()
    private var glassesSourceAcc = SubtitleAccumulator()
    private var glassesTargetAcc = SubtitleAccumulator()

    private let disposeBag = DisposeBag()

    // MARK: - 配置

    func configure(sourcePhoneCode: String, targetGlassesCode: String) {
        phoneLang = sourcePhoneCode
        glassesLang = targetGlassesCode
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ⚙ 语言配置 手机=\(phoneLang) 眼镜=\(glassesLang)")
    }

    // MARK: - 进入/退出

    func enter() {
        guard !isEntered else { return }
        isEntered = true
        isDeviceRecording = false
        isDeviceAudioIgnored = false
        deviceAudioPacketCount = 0
        isFaceToFaceModeReady = false
        pool.createIfNeeded()
        sessionId = FaceToFaceDataManager.shared.createSession().id
        setupObservers()
        setupAudioPipeline()
        setupTranslationManager()
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ▶ 进入面对面翻译 sessionId=\(String(sessionId?.prefix(8) ?? ""))")
    }

    func terminate() {
        guard isEntered else { return }
        isEntered = false
        isPhoneRecording = false
        isGlassesSpeaking = false
        isFaceToFaceModeReady = false

        if isDeviceRecording {
            isDeviceRecording = false
            if let manager = deviceManager {
                deviceAudioManager?.cmdStopRecord(manager, reason: .normal, result: nil)
            }
        }
        deviceAudioManager?.delegate = nil
        deviceAudioManager = nil
        deviceSpeakingRelay.accept(false)

        JLAudioRecoder.shared.stop()
        pool.phoneToGlasses?.reset()
        pool.glassesToPhone?.reset()
        translationManager?.trExitMode({ _, _ in
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ⏹ 退出面对面翻译模式")
        })
        translationManager?.trDestory()
        translationManager = nil
        deviceManager = nil
        opusDecoder?.opusOnRelease()
        opusDecoder = nil
        opusEncoder?.opusOnRelease()
        opusEncoder = nil
        pcmPlayer?.stop()
        pcmPlayer = nil
        pool.destroy()

        if let sid = sessionId {
            FaceToFaceDataManager.shared.removeSessionIfEmpty(sessionId: sid)
        }
        sessionId = nil
        currentPhoneMessageId = nil
        currentGlassesMessageId = nil
        phoneSourceAudio = Data()
        phoneTTSBuffer = Data()
        glassesSourceAudio = Data()
        glassesTTSBuffer = Data()
        messagesRelay.accept([])
        JLAudioSessionManager.shared.deactivate()
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ✅ 引擎已销毁")
    }

    // MARK: - 手机端长按

    func handlePress(_ event: F2FPressEvent) {
        switch event {
        case .begin:
            beginPhoneRecording()
        case .commit:
            commitPhoneRecording()
        case .cancel:
            cancelPhoneRecording()
        }
    }

    private func beginPhoneRecording() {
        guard !isPhoneRecording, !isDeviceRecording, isEntered else { return }
        isPhoneRecording = true
        phoneGeneration += 1

        if BleManager.shared.currentDevice != nil {
            do {
                try JLAudioSessionManager.shared.activateForSimulTranslate()
                JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎤 已切换到手机内置麦克风")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[F2FEngine] 切换内置麦克风失败: \(error.localizedDescription)")
            }
        } else {
            try? JLAudioSessionManager.shared.activate()
        }

        let sid = ensureSession()
        let message = FaceToFaceDataManager.shared.startMessage(sessionId: sid, speaker: .phone, sourceLang: phoneLang, targetLang: glassesLang)
        currentPhoneMessageId = message?.id
        phoneSourceAudio = Data()
        phoneTTSBuffer = Data()
        phoneSourceAcc = SubtitleAccumulator()
        phoneTargetAcc = SubtitleAccumulator()
        refreshMessages()

        pool.phoneToGlasses?.start(sourceLanguage: phoneLang, targetLanguage: glassesLang, mode: "s2s")

        PermissionManager.shared.require([.microphone], onDenied: { [weak self] in
            self?.isPhoneRecording = false
        }, onGranted: { [weak self] in
            guard let self = self else { return }
            do {
                try JLAudioRecoder.shared.startRecording(frameCallback: { [weak self] pcmData in
                    guard let self = self, self.isPhoneRecording else { return }
                    self.phoneSourceAudio.append(pcmData)
                    DispatchQueue.main.async {
                        self.phonePCMRelay.accept(pcmData)
                    }
                    self.pool.phoneToGlasses?.sendAudio(pcmData)
                })
                JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 手机采麦开始")
            } catch {
                self.errorRelay.accept("麦克风启动失败: \(error.localizedDescription)")
                self.isPhoneRecording = false
            }
        })
    }

    private func commitPhoneRecording() {
        guard isPhoneRecording else { return }
        isPhoneRecording = false
        JLAudioRecoder.shared.stop()
        pool.phoneToGlasses?.stop()
        restoreAudioSession()

        guard let sid = sessionId, let mid = currentPhoneMessageId else {
            currentPhoneMessageId = nil
            return
        }
        let generation = phoneGeneration
        let sourceAudio = phoneSourceAudio
        currentPhoneMessageId = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self, generation == self.phoneGeneration else { return }
            let ttsPCM = self.phoneTTSBuffer
            self.sendPhoneTTS(ttsPCM)
            _ = FaceToFaceDataManager.shared.finalizeMessage(sessionId: sid, messageId: mid, sourceAudio: sourceAudio, targetAudio: ttsPCM)
            self.phoneSourceAudio = Data()
            self.phoneTTSBuffer = Data()
            self.refreshMessages()
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 📤 手机端整段 TTS 已下发设备 \(ttsPCM.count)bytes")
        }
    }

    private func cancelPhoneRecording() {
        guard isPhoneRecording else { return }
        isPhoneRecording = false
        phoneGeneration += 1
        JLAudioRecoder.shared.stop()
        pool.phoneToGlasses?.stop()
        restoreAudioSession()

        if let sid = sessionId, let mid = currentPhoneMessageId {
            FaceToFaceDataManager.shared.removeLiveMessage(sessionId: sid, messageId: mid)
        }
        currentPhoneMessageId = nil
        phoneSourceAudio = Data()
        phoneTTSBuffer = Data()
        refreshMessages()
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ❌ 手机端录音已取消")
    }

    private func sendPhoneTTS(_ pcmData: Data) {
        guard !pcmData.isEmpty, translationManager != nil else { return }
        opusEncoder?.opusEncode(pcmData)
    }

    // MARK: - 设备端说话控制

    func toggleDeviceSpeaking() {
        if isDeviceRecording {
            stopDeviceSpeaking()
        } else {
            startDeviceSpeaking()
        }
    }

    private func startDeviceSpeaking() {
        guard isEntered else { return }
        guard let manager = deviceManager else {
            errorRelay.accept(R.string.localizable.deviceNotConnected())
            return
        }
        guard isFaceToFaceModeReady else {
            JLLogManager.logLevel(.WARN, content: "[F2FEngine] 面对面模式尚未就绪，忽略设备说话请求")
            errorRelay.accept(R.string.localizable.failedToStartRecordingPleaseTryAgain())
            return
        }
        guard !isDeviceRecording else { return }

        let audioManager = deviceAudioManager ?? JLDevAudioManager(manager: manager)
        audioManager.delegate = self
        deviceAudioManager = audioManager
        isDeviceAudioIgnored = false

        let params = JLRecordParams()
        params.mDataType = .OPUS
        params.mVadWay = .byDevice
        if let sampleRate = JLRecordSampleRate(rawValue: 0x10) {
            params.mSampleRate = sampleRate
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 请求设备开始说话")
        audioManager.cmdStartRecord(manager, params: params, result: { [weak self] status, _, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if status == .success {
                    self.updateDeviceSpeakingState(true)
                    JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 设备端说话已开启")
                } else {
                    JLLogManager.logLevel(.ERROR, content: "[F2FEngine] ❌ 设备端说话开启失败 status=\(status.rawValue)")
                    self.errorRelay.accept(R.string.localizable.failedToStartRecordingPleaseTryAgain())
                }
            }
        })
    }

    private func stopDeviceSpeaking() {
        guard isDeviceRecording else { return }
        guard let manager = deviceManager else {
            updateDeviceSpeakingState(false)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 请求设备停止说话")
        isDeviceAudioIgnored = true
        deviceAudioManager?.cmdStopRecord(manager, reason: .normal, result: nil)
        updateDeviceSpeakingState(false)
        finalizeGlassesMessage()
    }

    private func updateDeviceSpeakingState(_ speaking: Bool) {
        guard isDeviceRecording != speaking else { return }
        isDeviceRecording = speaking
        if speaking, isPhoneRecording {
            commitPhoneRecording()
        }
        deviceSpeakingRelay.accept(speaking)
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 设备说话状态=\(speaking)")
    }

    // MARK: - 眼镜端音频

    private func handleDeviceAudio(_ audio: JLTranslateAudio) {
        let opusData = audio.data
        guard !opusData.isEmpty else { return }
        if audio.audioType.rawValue != 0x02 {
            JLLogManager.logLevel(.WARN, content: "[F2FEngine] 设备音频类型 \(audio.audioType.rawValue) 非 OPUS，按当前模式 OPUS 处理")
        }
        processDeviceOpus(opusData, source: "翻译推送")
    }

    /// 处理设备端上行 OPUS 数据
    ///
    /// 设备可能通过翻译推送通道（0xC034 op=Push）或实时录音通道（0x8001）上行，
    /// 两条链路的裸 OPUS 数据最终都汇入此处。
    private func processDeviceOpus(_ opusData: Data, source: String) {
        guard !opusData.isEmpty else { return }
        deviceAudioPacketCount += 1
        if deviceAudioPacketCount <= 3 || deviceAudioPacketCount % 100 == 0 {
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 📥 设备音频来源=\(source) #\(deviceAudioPacketCount) \(opusData.count)bytes ignored=\(isDeviceAudioIgnored)")
        }
        guard !isDeviceAudioIgnored else { return }

        // 设备端可能通过物理按键自行开始说话：补齐录音管理器并同步 UI 状态
        if !isDeviceRecording {
            if deviceAudioManager == nil, let manager = deviceManager {
                let audioManager = JLDevAudioManager(manager: manager)
                audioManager.delegate = self
                deviceAudioManager = audioManager
            }
            updateDeviceSpeakingState(true)
        }

        // 眼镜端没有可靠的“结束包”标记（设备持续推送 count=0 的 OPUS 包），
        // 因此首包开启一条消息，之后只持续喂音频；结束由 TranslateHelper 的静默端点检测触发。
        if !isGlassesSpeaking {
            isGlassesSpeaking = true
            glassesGeneration += 1
            let sid = ensureSession()
            let message = FaceToFaceDataManager.shared.startMessage(sessionId: sid, speaker: .glasses, sourceLang: glassesLang, targetLang: phoneLang)
            currentGlassesMessageId = message?.id
            glassesSourceAudio = Data()
            glassesTTSBuffer = Data()
            glassesSourceAcc = SubtitleAccumulator()
            glassesTargetAcc = SubtitleAccumulator()
            pool.glassesToPhone?.start(sourceLanguage: glassesLang, targetLanguage: phoneLang, mode: "s2s")
            refreshMessages()
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 眼镜端开始说话 \(glassesLang)→\(phoneLang) messageId=\(String(message?.id.prefix(8) ?? ""))")
        }

        opusDecoder?.opusDecoderInputData(opusData)
    }

    /// 眼镜端消息定稿（静默端点触发，稍作延迟以收集尾部 TTS）
    private func finalizeGlassesMessage() {
        guard isGlassesSpeaking, let sid = sessionId, let mid = currentGlassesMessageId else { return }
        isGlassesSpeaking = false
        currentGlassesMessageId = nil

        let generation = glassesGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self, generation == self.glassesGeneration else { return }
            let sourceAudio = self.glassesSourceAudio
            let ttsPCM = self.glassesTTSBuffer
            _ = FaceToFaceDataManager.shared.finalizeMessage(sessionId: sid, messageId: mid, sourceAudio: sourceAudio, targetAudio: ttsPCM)
            self.glassesSourceAudio = Data()
            self.glassesTTSBuffer = Data()
            self.refreshMessages()
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ✅ 眼镜端消息定稿 messageId=\(String(mid.prefix(8)))")
        }
    }

    // MARK: - 内部

    private func ensureSession() -> String {
        if let sid = sessionId {
            return sid
        }
        let session = FaceToFaceDataManager.shared.createSession()
        sessionId = session.id
        return session.id
    }

    private func refreshMessages() {
        guard let sid = sessionId else {
            messagesRelay.accept([])
            return
        }
        let list = FaceToFaceDataManager.shared.messages(in: sid).map { ChatMessageInfo.make(from: $0) }
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 📋 刷新消息 数量=\(list.count) 最后src=\(String(list.last?.original.prefix(30) ?? "")) tgt=\(String(list.last?.translate.prefix(30) ?? ""))")
        messagesRelay.accept(list)
    }

    private func restoreAudioSession() {
        do {
            try JLAudioSessionManager.shared.activate()
            JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🔁 恢复音频会话（蓝牙优先）")
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[F2FEngine] 恢复音频会话失败: \(error.localizedDescription)")
        }
    }

    private func setupAudioPipeline() {
        let format = JLOpusFormat.defaultFormats()
        format.hasDataHeader = false
        opusDecoder = JLOpusDecoder(decoder: format, delegate: self)
        opusEncoder = JLOpusEncoder(format: .defaultJL(), delegate: self)

        var pcmFormat = AudioStreamBasicDescription()
        pcmFormat.mSampleRate = 16000
        pcmFormat.mFormatID = kAudioFormatLinearPCM
        pcmFormat.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
        pcmFormat.mBitsPerChannel = 16
        pcmFormat.mChannelsPerFrame = 1
        pcmFormat.mBytesPerFrame = 2
        pcmFormat.mBytesPerPacket = 2
        pcmFormat.mFramesPerPacket = 1
        pcmPlayer = JLAudioUnitPlayer(pcmFormat: pcmFormat)
    }

    private func setupTranslationManager() {
        guard let uuid = BleManager.shared.activeDeviceUUID,
              let entity = BleManager.shared.connectedDevices.first(where: { $0.mUUID == uuid }) else {
            JLLogManager.logLevel(.ERROR, content: "[F2FEngine] 无已连接设备")
            errorRelay.accept("未连接设备")
            return
        }
        let manager = entity.mCmdManager
        deviceManager = manager
        let audioManager = JLDevAudioManager(manager: manager)
        audioManager.delegate = self
        deviceAudioManager = audioManager
        translationManager = JLTranslationManager(delegate: self, manager: manager, result: { [weak self] success, err in
            guard let self = self else { return }
            if success {
                JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ✅ TranslationManager 初始化成功")
                self.startFaceToFaceMode()
            } else {
                let msg = err?.localizedDescription ?? "初始化失败"
                JLLogManager.logLevel(.ERROR, content: "[F2FEngine] ❌ TranslationManager 初始化失败: \(msg)")
                self.errorRelay.accept(msg)
            }
        })
    }

    private func startFaceToFaceMode() {
        let mode = JLTranslateSetMode()
        mode.modeType = .faceToFaceTranslate
        mode.channel = 1
        mode.sampleRate = 16000
        mode.dataType = JL_SpeakDataType(rawValue: 0x02)!
        translationManager?.trStartTranslate(mode, block: { [weak self] status, err in
            DispatchQueue.main.async {
                if status == .success {
                    self?.isFaceToFaceModeReady = true
                    JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ✅ 面对面翻译模式启动成功")
                } else {
                    let msg = err?.localizedDescription ?? "模式启动失败"
                    JLLogManager.logLevel(.ERROR, content: "[F2FEngine] ❌ 面对面翻译模式启动失败: \(msg)")
                    self?.errorRelay.accept(msg)
                }
            }
        })
    }

    private func setupObservers() {
        // 手机 → 眼镜
        pool.phoneToGlasses?.sourceSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.sessionId, let mid = self.currentPhoneMessageId else { return }
                self.phoneSourceAcc.apply(output)
                FaceToFaceDataManager.shared.updateLiveMessageSource(sessionId: sid, messageId: mid, sourceText: self.phoneSourceAcc.combined)
                self.refreshMessages()
            })
            .disposed(by: disposeBag)

        pool.phoneToGlasses?.targetSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.sessionId, let mid = self.currentPhoneMessageId else { return }
                self.phoneTargetAcc.apply(output)
                FaceToFaceDataManager.shared.updateLiveMessageTarget(sessionId: sid, messageId: mid, targetText: self.phoneTargetAcc.combined)
                self.refreshMessages()
            })
            .disposed(by: disposeBag)

        pool.phoneToGlasses?.ttsAudio
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] audio in
                guard let self = self, !audio.isEmpty else { return }
                self.phoneTTSBuffer.append(audio)
            })
            .disposed(by: disposeBag)

        pool.phoneToGlasses?.state
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                if case .error(let msg) = state {
                    self?.errorRelay.accept(msg)
                }
            })
            .disposed(by: disposeBag)

        // 眼镜 → 手机
        pool.glassesToPhone?.sourceSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.sessionId, let mid = self.currentGlassesMessageId else { return }
                self.glassesSourceAcc.apply(output)
                FaceToFaceDataManager.shared.updateLiveMessageSource(sessionId: sid, messageId: mid, sourceText: self.glassesSourceAcc.combined)
                self.refreshMessages()
            })
            .disposed(by: disposeBag)

        pool.glassesToPhone?.targetSubtitle
            .observe(on: MainScheduler.instance)
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] output in
                guard let self = self, let sid = self.sessionId, let mid = self.currentGlassesMessageId else { return }
                self.glassesTargetAcc.apply(output)
                FaceToFaceDataManager.shared.updateLiveMessageTarget(sessionId: sid, messageId: mid, targetText: self.glassesTargetAcc.combined)
                self.refreshMessages()
            })
            .disposed(by: disposeBag)

        pool.glassesToPhone?.ttsAudio
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] audio in
                guard let self = self, !audio.isEmpty else { return }
                self.glassesTTSBuffer.append(audio)
                self.playGlassesTTS(audio)
            })
            .disposed(by: disposeBag)

        pool.glassesToPhone?.state
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                if case .error(let msg) = state {
                    self?.errorRelay.accept(msg)
                }
            })
            .disposed(by: disposeBag)

        // 眼镜端静默端点：设备停止推送音频后自动定稿当前消息
        pool.glassesToPhone?.endpointReached
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.finalizeGlassesMessage()
            })
            .disposed(by: disposeBag)
    }

    private func playGlassesTTS(_ audio: Data) {
        guard let player = pcmPlayer else { return }
        if !player.isPlaying {
            player.play()
        }
        player.appendPCMData(audio)
    }
}

// MARK: - JLTranslationManagerDelegate

extension FaceToFaceTranslateEngine: JLTranslationManagerDelegate {

    func onInitSuccess(_ uuid: String) {
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] ✅ onInitSuccess: \(uuid)")
    }

    func onModeChange(_ uuid: String, mode: JLTranslateSetMode) {
        if mode.modeType == .faceToFaceTranslate {
            DispatchQueue.main.async { [weak self] in
                self?.isFaceToFaceModeReady = true
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🔄 onModeChange type=\(mode.modeType.rawValue)")
    }

    func onReceiveAudioData(_ uuid: String, audioData: JLTranslateAudio) {
        DispatchQueue.main.async { [weak self] in
            self?.handleDeviceAudio(audioData)
        }
    }

    func onError(_ uuid: String, error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[F2FEngine] ❌ TranslationManager 错误: \(error.localizedDescription)")
        errorRelay.accept(error.localizedDescription)
    }

    func onReceiveRecordStatus(_ uuid: String, status: JL_SpeakType) {
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 设备录音状态: \(status.rawValue)")
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch status {
            case .do:
                self.isDeviceAudioIgnored = false
                self.updateDeviceSpeakingState(true)
            case .done, .doneFail:
                self.isDeviceAudioIgnored = true
                self.updateDeviceSpeakingState(false)
                self.finalizeGlassesMessage()
            case .doing:
                break
            @unknown default:
                break
            }
        }
    }
}

// MARK: - JLDevAudioManagerDelegate

extension FaceToFaceTranslateEngine: JLDevAudioManagerDelegate {

    /// 实时录音通道（0x8001）上行数据，与翻译推送通道共用同一处理链路
    func devAudioManager(_ manager: JLDevAudioManager, audio data: Data) {
        guard manager === deviceAudioManager else { return }
        DispatchQueue.main.async { [weak self] in
            self?.processDeviceOpus(data, source: "实时录音")
        }
    }

    func devAudioManager(_ manager: JLDevAudioManager, startByDeviceWithParam param: JLRecordParams) {
        // 开始/失败均会在 Status 回调中收敛，这里只记录
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 设备录音开始事件 type=\(param.mDataType.rawValue)")
    }

    func devAudioManager(_ manager: JLDevAudioManager, stopByDeviceWithParam param: JLSpeechRecognition) {
        // 停止状态由 Status 回调统一处理
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🎙 设备录音停止事件")
    }

    func devAudioManager(_ manager: JLDevAudioManager, status: JL_SpeakType) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch status {
            case .do:
                self.isDeviceAudioIgnored = false
                self.updateDeviceSpeakingState(true)
            case .done, .doneFail:
                self.isDeviceAudioIgnored = true
                self.updateDeviceSpeakingState(false)
                self.finalizeGlassesMessage()
            case .doing:
                break
            @unknown default:
                break
            }
        }
    }
}

// MARK: - JLOpusDecoderDelegate

extension FaceToFaceTranslateEngine: JLOpusDecoderDelegate {

    func opusDecoder(_ decoder: JLOpusDecoder, data: Data?, error: Error?) {
        if let error = error {
            JLLogManager.logLevel(.ERROR, content: "[F2FEngine] Opus 解码失败: \(error.localizedDescription)")
            return
        }
        guard let pcmData = data, !pcmData.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isGlassesSpeaking else { return }
            self.glassesSourceAudio.append(pcmData)
            self.pool.glassesToPhone?.sendAudio(pcmData)
        }
    }
}

// MARK: - JLOpusEncoderDelegate

extension FaceToFaceTranslateEngine: JLOpusEncoderDelegate {

    func opusEncoder(_ encoder: JLOpusEncoder, data: Data?, error: Error?) {
        if let error = error {
            JLLogManager.logLevel(.ERROR, content: "[F2FEngine] Opus 编码失败: \(error.localizedDescription)")
            return
        }
        guard let opusData = data, !opusData.isEmpty, let mgr = translationManager else { return }
        let audio = JLTranslateAudio()
        audio.sourceType = JLTranslateAudioSourceType(rawValue: 2)!
        audio.audioType = JL_SpeakDataType(rawValue: 0x02)!
        mgr.trWrite(audio, translate: opusData)
        JLLogManager.logLevel(.DEBUG, content: "[F2FEngine] 🔊 下发手机端译文 \(opusData.count)bytes")
    }
}
