//
//  ChatSessionCoordinator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RswiftResources
import RxRelay
import RxSwift

/// 顶层状态机与流程编排：设备会话控制、拾音→ASR→LLM(含 Function Calling)→TTS/文本下发、图片理解、打断与 Session ID 同步
final class ChatSessionCoordinator {

    private static let directImagePrompt = "请简要描述这张图片的内容"

    struct Dependencies {
        let bridge: ChatDeviceBridging
        let config: ChatConfig
        let conversationState: ChatConversationState
        let audioSourceFactory: (ChatInputMode, Observable<Data>?) -> ChatAudioSource
        let vad: ChatVADProtocol
        let asrFactory: () -> StreamingASRMgr
        let llm: ChatLLMClientProtocol
        let tts: ChatTTSService
        let ttsSinkFactory: (Bool) -> ChatTTSSinking
        let imageUploader: ChatImageUploading
    }

    private let deps: Dependencies
    private let turnController = ChatTurnController()

    private let eventsSubject = PublishSubject<ChatPipelineEvent>()
    private let disposeBag = DisposeBag()
    /// 每轮音频源/ASR 的订阅
    private var turnDisposeBag = DisposeBag()

    // MARK: Function Calling

    private let toolRegistry = ChatToolRegistry()
    private let toolExecutor: ChatToolExecutor
    /// 正在执行的工具链订阅（会话退出/打断时释放，避免拍照超时等残留回调）
    private var toolExecutionDisposable: Disposable?

    // MARK: 运行时状态

    private(set) var currentSessionId: UInt8?
    private var effectiveConfig: JLAIChatConfig?
    private var activeAudioSource: ChatAudioSource?
    private var activeASR: StreamingASRMgr?
    private var activeTTSSink: ChatTTSSinking?
    private var isChatActive = false
    private var isASRTurnStarted = false
    /// 设备回 WAITING 后是否自动重开麦（仅 clarify 追问时重开）
    private var shouldReopenMic = false
    private var currentTurn: ChatTurn?
    /// 设备按键直接识图轮次：跳过 ASR，直接读取设备图片并请求多模态理解
    private var isDirectImageTurn = false
    private var isDirectImageResourceHandled = false
    /// 直接识图等待的资源会话 ID（设备主动拍照的会话 ID 可能与 AI 对话会话不同）
    private var directImageSessionId: UInt8?
    /// take_photo 工具正在等待拍照资源 / 回读，避免资源通知被设备主动拍照分支重复处理
    private var isPhotoToolInFlight = false
    private var emptyASRRetryCount = 0
    private var lastTurnUserText: String?
    private var lastTurnAssistantText: String?
    private var lastTurnDecision: ChatTurnDecision?
    /// 本地 TTS 尚未播放完时，先挂起重开麦，等播放结束后再启动 5s 无语音计时
    private var pendingReopenAfterLocalPlayback = false
    /// 本地 TTS 尚未播放完时，先挂起退出会话，等播放结束后再发 EXIT
    private var pendingExitAfterLocalPlayback = false
    /// 本地 TTS 尚未播放完时，保持大数据传输开始状态，避免设备看门狗超时
    private var pendingTransferDataEndAfterLocalPlayback = false
    /// 最近一次设备会话状态，用于判断本地 TTS 播完后是否应立即重开麦
    private var lastDeviceState: JLAIChatState?
    /// 设备播放模式下，等待设备回报 WAITING（播完）后再发 EXIT
    private var pendingExit = false

    // MARK: SDK 内部阶段（READY / LISTENING / AWAIT_ANSWER）

    private enum ChatSDKPhase {
        case ready
        case listening
        case awaitingAnswer
    }
    private var sdkPhase: ChatSDKPhase = .ready

    /// 本轮协商后的 TTS 输出方式
    private enum TTSOutputMode {
        case disabled
        case a2dp
        case deviceData
    }
    private var ttsOutputMode: TTSOutputMode = .disabled

    private func updatePhase(_ newPhase: ChatSDKPhase) {
        sdkPhase = newPhase
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] SDK 阶段 -> \(String(describing: newPhase))")
    }

    // MARK: SDK 看门狗

    private var turnWatchdog: Timer?
    private var exitWatchdog: Timer?
    private var maxSpeechWatchdog: Timer?
    private var asrSilenceTimer: Timer?
    private var localSpeechSilenceTimer: Timer?
    /// 重新开麦后等待用户开口的 5s 静默计时器（检测到人声即取消，说完无文本时可重启）
    private var followUpSilenceTimer: Timer?
    /// 重新开麦后等待有效识别结果的绝对上限计时器（不因噪声反复触发而延长）
    private var followUpMaxListenTimer: Timer?
    /// 本轮 ASR 是否已返回非空文本（背景噪声不能延长静默等待）
    private var hasASRTextThisTurn = false
    /// 断句（已通知 ASR 收口）后等待定稿结果的兜底计时器
    private var asrFinalizeWatchdog: Timer?
    /// 本轮断句来自本地 VAD（可能误触）：无识别结果时按误触处理，静默重开拾音
    private var isLocalVADCutedTurn = false
    /// 本轮已收口（已断句/已定稿）：不再接收设备音频，也不再接受本地 VAD 事件
    ///
    /// 设备停麦有延迟，残留 PCM 会喂给刚复位的 VAD 触发第二次断句与第二次停麦，
    /// 同时末包之后继续写音频也违反 SAUC 会话约定
    private var isUtteranceClosed = false
    /// 本地 VAD 静默截止时间：设备朗读应答文本期间麦克风会回采播报声，
    /// 本地能量 VAD 会误判为"有人声"并断句，导致停麦、用户说话被丢
    private var vadSuppressedUntil = Date.distantPast
    /// 本轮是否已收到设备音频（用于识别上一轮残留的停止事件）
    private var hasReceivedAudioThisTurn = false
    /// 最近一次下发开麦的时间（用于过滤紧随其后的残留停止事件）
    private var lastDeviceAudioStartAt = Date.distantPast
    /// 开麦后多久内的「设备主动停止录音」视为上一轮残留事件
    private static let staleStopEventWindow: TimeInterval = 1.0
    /// 重新开麦后等待用户开口的静默上限（为思考/组织语言保留充足时间）
    private static let followUpSilenceTimeout: TimeInterval = 20.0
    /// 重新开麦后等待有效识别结果的绝对上限
    private static let followUpMaxListenTimeout: TimeInterval = 40.0
    /// 本次开麦是否来自追问/连续对话重开，仅该场景启用无语音退出
    private var isFollowUpListening = false
    /// 连续「本地 VAD 误触且无识别结果」轮数，达上限后不再静默重开，避免噪声环境下无限开关麦
    private var localVADMisfireCount = 0
    private static let maxLocalVADMisfires = 3
    /// 设备图片回读订阅：由设备回调 End/Fail/Cancel 收尾，断连/打断时主动释放
    private var directImageReadDisposable: Disposable?
    /// 图片压缩 / Files API 上传订阅
    private var imagePrepareDisposable: Disposable?
    private var lastPartialASRText = ""
    private var currentInput: [ChatLLMMessage] = []
    private var cloudProcessingInProgress = false

    /// 待启动的设备录制请求（工具触发，等本轮应答交付完成后再结束会话并下发）
    private var pendingRecordRequest: DeviceRecordRequest?
    private var recordRequestWatchdog: Timer?

    /// 凭证不可用收尾标记：抑制此期间的「已打断」提示，避免覆盖真实失败原因
    private var isEndingByCredentialError = false

    // MARK: - 对外

    var events: Observable<ChatPipelineEvent> {
        eventsSubject.asObservable()
    }

    // MARK: - 初始化

    init(deps: Dependencies) {
        self.deps = deps
        self.toolExecutor = ChatToolExecutor(registry: toolRegistry)
        DefaultChatTools.registerAll(
            registry: toolRegistry,
            capturePhoto: { [weak self] in
                self?.capturePhotoToolResult()
                    ?? Observable.just(ChatToolResult(callId: "", content: "工具执行失败", attachments: []))
            },
            controlPlayback: { [weak self] action in
                self?.controlPlaybackToolResult(action: action)
                    ?? Observable.just(ChatToolResult(callId: "", content: "工具执行失败", attachments: []))
            },
            startRecording: { [weak self] in
                self?.startDeviceAudioRecording() ?? Observable.just("设备暂不支持录音")
            },
            stopRecording: { [weak self] in
                self?.stopDeviceAudioRecording() ?? Observable.just("设备暂不支持录音")
            }
        )
        bindBridgeEvents()
    }

    private func bindBridgeEvents() {
        deps.bridge.events
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] event in
                self?.handleDeviceEvent(event)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 设备事件

    private func handleDeviceEvent(_ event: ChatDeviceEvent) {
        switch event {
        case .requestEnter(let sessionId, let config):
            handleEnterRequest(sessionId: sessionId, config: config)
        case .requestExit(let reason):
            handleExitRequest(reason: reason)
        case .stateChanged(let status):
            applyState(status)
        case .recordStopByDevice:
            // 刚下发开麦（或本轮尚无音频）时的「停止」是上一轮 stop/start 连发的残留状态回传：
            // 此时对新建的 ASR 发负包会让服务端以「无音频」报错并终结会话，导致下一句完全收不到识别。
            // 注意：残留事件不能取消本轮新启动的追听计时器。
            guard hasReceivedAudioThisTurn,
                  Date().timeIntervalSince(lastDeviceAudioStartAt) > Self.staleStopEventWindow else {
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 忽略设备停止事件（本轮尚无音频或刚开麦）")
                break
            }
            // 设备主动断句优先于本地 VAD
            stopMaxSpeechWatchdog()
            stopASRSilenceTimer()
            stopLocalSpeechSilenceTimer()
            stopFollowUpListeningTimers()
            isUtteranceClosed = true
            activeASR?.finish()
            startASRFinalizeWatchdog()
        case .recordStartByDevice:
            // 设备已自行开麦（如长按按键）：直接建立 ASR/解码，不重复请求开麦
            if isChatActive {
                startASRForDeviceOpenMic()
            }
        case .resourceInfo(let model):
            handleResourceInfo(model)
        case .captureRequest(let opSN, let sessionId):
            handleDeviceCaptureRequest(opSN: opSN, sessionId: sessionId)
        case .audioData, .recordStatus, .fileRead:
            break
        }
    }

    private func handleEnterRequest(sessionId: UInt8, config: JLAIChatConfig) {
        // 能力门禁：设备必须先上报「支持 AI 对话」配置位
        guard deps.bridge.supportsAIChat() else {
            deps.bridge.replyEnter(accept: false, config: config, result: nil)
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拒绝进入：设备不支持 AI 对话")
            return
        }
        // 同会话内重复 ENTER 拒绝（v1.0.5 契约）
        if isChatActive, let current = currentSessionId, current == sessionId {
            deps.bridge.replyEnter(accept: false, config: config, result: nil)
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拒绝重复进入请求 sessionId=\(sessionId)")
            return
        }
        // SDK 忙闲门禁：云端处理中 / 轮次非空闲时拒绝新 ENTER
        if isChatActive && (cloudProcessingInProgress || sdkPhase != .ready || currentTurn != nil) {
            deps.bridge.replyEnter(accept: false, config: config, result: nil)
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拒绝进入：SDK 忙")
            return
        }
        // 录制门禁：设备录音 / 录像中拒绝进入（麦克风 / 摄像头资源被占用）
        if DeviceRecordGate.isDeviceRecording {
            deps.bridge.replyEnter(accept: false, config: config, result: nil)
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拒绝进入：设备正在录制")
            return
        }
        updatePhase(.ready)
        currentSessionId = sessionId
        turnController.handleSessionChanged(to: sessionId)
        effectiveConfig = config
        ttsOutputMode = Self.resolveTTSOutputMode(config)
        isChatActive = true
        // 新对话：重置上一轮上下文与话题记录
        isFollowUpListening = false
        deps.conversationState.reset()
        isEndingByCredentialError = false
        emptyASRRetryCount = 0
        localVADMisfireCount = 0
        vadSuppressedUntil = Date.distantPast
        lastTurnUserText = nil
        lastTurnAssistantText = nil
        lastTurnDecision = nil
        isDirectImageTurn = false
        isDirectImageResourceHandled = false
        directImageSessionId = nil
        isPhotoToolInFlight = false
        cancelDirectImageRead()
        cancelImagePreparation()
        deps.bridge.replyEnter(accept: true, config: config, result: nil)
        // 新会话：UI 显示新对话时间分隔
        eventsSubject.onNext(.sessionStarted(sessionId: sessionId))
        // 新会话：等设备推送 WAITING 后开启第一轮录音
        shouldReopenMic = true
        // 流程约束：必须等设备推送 WAITING 状态后才开启实时录音
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 接受设备进入请求 sessionId=\(sessionId) cfg=\(config.rawValue) ttsMode=\(Self.describeTTSOutputMode(ttsOutputMode))")
    }

    private func handleExitRequest(reason: JLAIChatExitReason) {
        let wasDirectImageTurn = isDirectImageTurn
        deps.bridge.replyExit(result: nil)
        // 非主动退出属于设备 / 服务端异常：给出提示，并让未完成轮次以失败说明收尾
        // 凭证类错误已在本地提示过，这里不再叠加第二条错误提示
        if reason != .manual, !isEndingByCredentialError {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 设备异常退出 reason=\(reason.rawValue) directImage=\(wasDirectImageTurn)")
            if wasDirectImageTurn {
                switch reason {
                case .timeout:
                    eventsSubject.onNext(.error(.deviceImageTimeout))
                case .noResource:
                    eventsSubject.onNext(.error(.deviceReadFailed))
                default:
                    eventsSubject.onNext(.toast(.deviceFailure))
                }
            } else {
                eventsSubject.onNext(.toast(.deviceFailure))
            }
        }
        cleanup()
    }

    private func applyState(_ status: JLAIChatStatus) {
        if let current = currentSessionId, current != status.sessionId {
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] Session ID 变化 \(current) -> \(status.sessionId)，打断旧应答")
            turnController.handleSessionChanged(to: status.sessionId)
            emitInterruptedToast()
        }
        currentSessionId = status.sessionId
        lastDeviceState = status.state
        let pipelineState = Self.mapState(status.state)
        eventsSubject.onNext(.state(pipelineState))

        switch status.state {
        case .waiting:
            updatePhase(.ready)
            if pendingExit {
                // 设备播放结束回到 WAITING：再发 EXIT
                pendingExit = false
                requestExit()
                return
            }
            if isDirectImageTurn {
                // 图片理解路径不建立 ASR、不请求开麦，等待设备上报图片资源
                shouldReopenMic = false
                return
            }
            if isChatActive && shouldReopenMic {
                startDeviceAudioSession(isFollowUp: true)
            }
        case .capturing:
            beginDirectImageTurnIfNeeded(sessionId: status.sessionId)
        case .recording:
            pauseLocalPlayback()
        case .idle:
            stopExitWatchdog()
            cleanup()
        default:
            break
        }
    }

    private static func mapState(_ state: JLAIChatState) -> ChatPipelineState {
        switch state {
        case .idle:
            return .idle
        case .waiting:
            return .waiting
        case .recording:
            return .recording
        case .processing:
            return .processing
        case .uploading:
            return .uploading
        case .capturing:
            return .capturing
        case .playing:
            return .playing
        @unknown default:
            return .idle
        }
    }

    private static func resolveTTSOutputMode(_ config: JLAIChatConfig) -> TTSOutputMode {
        guard config.needTTS else { return .disabled }
        return config.ttsToDevice ? .deviceData : .a2dp
    }

    private static func describeTTSOutputMode(_ mode: TTSOutputMode) -> String {
        switch mode {
        case .disabled:
            return "disabled"
        case .a2dp:
            return "a2dp"
        case .deviceData:
            return "deviceData"
        }
    }

    // MARK: - 音频采集（设备模式）

    private func startDeviceAudioSession(isFollowUp: Bool = false) {
        // 本轮已真正开始拾音，设备回 WAITING 时不得再重复开麦
        shouldReopenMic = false
        isFollowUpListening = isFollowUp
        let source = makeDeviceAudioSource()
        activeAudioSource = source
        startASR(with: source)
        lastDeviceAudioStartAt = Date()
        deps.bridge.startDeviceAudio(params: makeRecordParams(), result: nil)
    }

    private func makeDeviceAudioSource() -> ChatAudioSource {
        let opusStream = deps.bridge.events.compactMap { event -> Data? in
            if case .audioData(let data) = event {
                return data
            }
            return nil
        }
        return deps.audioSourceFactory(.device, opusStream)
    }

    /// 设备已自行开麦：只建立 ASR/解码订阅，不重复发送 0xC004
    private func startASRForDeviceOpenMic() {
        guard activeASR == nil else { return }
        shouldReopenMic = false
        isFollowUpListening = false
        let source = makeDeviceAudioSource()
        activeAudioSource = source
        startASR(with: source)
    }

    private func makeRecordParams() -> JLRecordParams {
        let params = JLRecordParams()
        params.mDataType = .OPUS
        if let sampleRate = JLRecordSampleRate(rawValue: 0x10) {
            params.mSampleRate = sampleRate
        }
        params.mVadWay = .normal
        let speech = JLSpeechRecognition()
        speech.sendText = effectiveConfig?.needAsrText ?? false
        speech.sendAIText = effectiveConfig?.needAnswerText ?? false
        speech.needPlayTTS = effectiveConfig?.needTTS ?? false
        params.speechRecognit = speech
        return params
    }

    private func startASR(with source: ChatAudioSource) {
        turnDisposeBag = DisposeBag()
        deps.vad.reset()
        isASRTurnStarted = false
        isLocalVADCutedTurn = false
        isUtteranceClosed = false
        hasReceivedAudioThisTurn = false
        hasASRTextThisTurn = false
        lastPartialASRText = ""
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()

        var asrConfig = StreamingASRConfig.`default`
        asrConfig.language = deps.config.asr.language
        asrConfig.endWindowSize = 220
        asrConfig.forceToSpeechTime = 700
        asrConfig.vadSegmentDuration = 1400
        // 云端 VAD 参数已由 StreamingASRConfig（endWindow/forceToSpeech/vadSegment）下发，
        // 与本地 ChatVAD 构成双保证；接入新云端服务时按 ai-chat-flow §2.5 实测校准
        let asr = deps.asrFactory()
        activeASR = asr
        startTurnWatchdog()
        updatePhase(.listening)
        asr.start(config: asrConfig, onResult: { [weak self] result in
            self?.handleASRResult(result)
        }, onStateChange: { [weak self] state in
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] ASR 状态 \(String(describing: state))")
            if case .error(let message) = state {
                self?.eventsSubject.onNext(.error(.network))
                JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] ASR 错误: \(message)")
            }
        })

        source.pcmChunk
            .subscribe(onNext: { [weak self] pcm in
                self?.handlePCM(pcm)
            })
            .disposed(by: turnDisposeBag)

        do {
            try source.start()
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] 音频源启动失败: \(error.localizedDescription)")
            stopFollowUpListeningTimers()
            isFollowUpListening = false
            return
        }
        startFollowUpListeningTimers()
    }

    private func handlePCM(_ pcm: Data) {
        // 本轮已收口：丢弃残留帧，避免二次断句 / 二次停麦 / 末包后继续上行
        guard !isUtteranceClosed else { return }
        // 上行增益补偿（设备解码电平偏低）
        let gainedPCM = ChatPCMGain.apply(pcm, gain: deps.config.asr.gain)
        hasReceivedAudioThisTurn = true
        activeASR?.sendAudio(gainedPCM)
        startTurnWatchdog()
        // 播报静默期：继续上行给云端 ASR（用户可插话打断），但不跑本地 VAD
        guard Date() >= vadSuppressedUntil else { return }
        let event = deps.vad.feed(pcm: gainedPCM)
        switch event {
        case .speechStart:
            // 用户已经开口：等待开口的 5s 静默计时到此结束，保留 15s 绝对上限
            stopFollowUpSilenceTimer()
            startMaxSpeechWatchdog()
            startLocalSpeechSilenceTimer()
        case .speechActivity:
            stopFollowUpSilenceTimer()
            startLocalSpeechSilenceTimer()
        case .speechEnd:
            // ASR 尚无任何文本时，本地能量 VAD 的结束点更可能是环境噪声：
            // 此时停麦会走空识别兜底并自动重开，形成用户感知的「自己停了又自己开」。
            guard !ignoreLocalVADCutWithoutText(source: "语音结束") else { return }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地 VAD 判定断句")
            isUtteranceClosed = true
            deps.vad.reset()
            stopMaxSpeechWatchdog()
            stopASRSilenceTimer()
            stopLocalSpeechSilenceTimer()
            stopFollowUpListeningTimers()
            isLocalVADCutedTurn = true
            activeASR?.finish()
            startASRFinalizeWatchdog()
            deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
            updatePhase(.awaitingAnswer)
        case nil:
            break
        }
    }

    private func handleASRResult(_ result: ASRResult) {
        guard !isASRTurnStarted else { return }
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            lastPartialASRText = text
            hasASRTextThisTurn = true
            isFollowUpListening = false
            stopFollowUpListeningTimers()
            startASRSilenceTimer()
        }
        guard result.isFinal || result.utterances.contains(where: { $0.definite }) else { return }
        stopASRSilenceTimer()
        if text.isEmpty {
            handleEmptyASRResult()
            return
        }
        finalizeASRResult(text: text)
    }

    private func finalizeASRResult(text: String) {
        guard !isASRTurnStarted else { return }
        isASRTurnStarted = true
        isUtteranceClosed = true
        if isConversationEndCommand(text) {
            handleConversationEndCommand(userText: text)
            return
        }
        if isEndTurnCommand(text) {
            handleEndTurnCommand(userText: text)
            return
        }
        // 成功识别一轮：清零空识别 / 误触计数
        emptyASRRetryCount = 0
        localVADMisfireCount = 0
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()
        shouldReopenMic = false
        stopMaxSpeechWatchdog()
        deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
        updatePhase(.awaitingAnswer)
        startLLMTurn(userText: text)
    }

    /// 判断回复是否在邀请用户继续参与（持续性互动的本地兜底）
    private func selfAwaitsUserContinuation(turn: ChatTurn?) -> Bool {
        guard let assistantText = turn?.assistantText,
              !assistantText.isEmpty else {
            return false
        }
        let text = assistantText
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
        let continuationMarkers = [
            "请接", "轮到你", "该你了", "到你了", "接下来你", "你来说", "你来接",
            "请回答", "请猜", "请继续", "继续接", "接着来", "该你接", "换你",
            "下一句", "下一个成语", "开头的成语", "结尾的字", "接什么", "怎么接"
        ]
        if continuationMarkers.contains(where: { text.contains($0) }) {
            return true
        }
        // 问句结尾常表示等待用户回应；书籍简介等陈述型回答一般不带这种邀请语义。
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasSuffix("?") || trimmed.hasSuffix("？")
    }

    /// 明确结束整个对话：优先于结束当前轮判断
    private func isConversationEndCommand(_ text: String) -> Bool {
        let normalized = normalizeCommandText(text)
        let exactCommands: Set<String> = [
            "好了不管了", "好了不管了。", "算了", "算了不玩了", "不玩了", "不玩了。",
            "不聊了", "不聊了。", "结束对话", "结束会话", "退出对话", "退出吧",
            "没事了", "没事了。", "先这样吧", "先这样", "就这样吧", "就这样",
            "拜拜", "再见", "下次再聊", "以后再说", "不想聊了", "别聊了"
        ]
        if exactCommands.contains(normalized.lowercased()) {
            return true
        }
        let keywordCommands = [
            "不管了", "不玩了", "不聊了", "结束对话", "结束会话", "退出对话",
            "拜拜", "再见", "下次再聊", "不想聊了", "先这样吧", "就这样吧"
        ]
        return keywordCommands.contains { normalized.contains($0) }
    }

    private func normalizeCommandText(_ text: String) -> String {
        text
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "，", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本地短路径轮次落库：用户原话 + 本地确认语，确保不经过 LLM 也能进入历史记录
    private func commitLocalCommandTurn(userText: String, assistantText: String) {
        let token = turnController.beginTurn(deviceSessionId: currentSessionId)
        let turn = ChatTurn(
            turnId: token.id,
            deviceSessionId: token.deviceSessionId,
            conversationId: token.deviceSessionId.map { String($0) } ?? "local-\(token.id.uuidString)",
            userContent: [.text(userText)],
            userText: userText,
            assistantText: assistantText,
            responseId: nil,
            status: .committed,
            toolCalls: [],
            createdAt: Date()
        )
        currentTurn = turn
        lastTurnUserText = userText
        lastTurnAssistantText = assistantText
        eventsSubject.onNext(.userTurn(turn))
        eventsSubject.onNext(.assistantCommitted(turn))
    }

    /// 结束整个对话：停止当前轮并发送 EXIT
    private func handleConversationEndCommand(userText: String) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 识别到结束整个对话指令，退出会话")
        commitLocalCommandTurn(userText: userText, assistantText: "好的，对话已结束。")
        shouldReopenMic = false
        pendingExit = false
        stopTurnWatchdog()
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()
        isFollowUpListening = false
        isUtteranceClosed = true
        activeAudioSource?.stop()
        activeAudioSource = nil
        activeASR?.cancel()
        activeASR = nil
        activeTTSSink?.stop()
        activeTTSSink = nil
        turnDisposeBag = DisposeBag()
        updatePhase(.ready)
        requestExit()
    }

    /// 本地结束当前轮指令：明确要求停止当前播报/安静，但不等同于结束整个对话
    private func isEndTurnCommand(_ text: String) -> Bool {
        let normalized = normalizeCommandText(text)
        let exactCommands: Set<String> = [
            "停止说话", "别说了", "不要说了", "先别说了", "安静", "安静一下",
            "暂停", "暂停一下", "停一下", "停", "闭嘴", "好了别说了",
            "ok停止说话", "ok别说了", "ok安静"
        ]
        if exactCommands.contains(normalized.lowercased()) {
            return true
        }
        let keywordCommands = [
            "停止说话", "别说了", "不要说了", "先别说了", "暂停一下", "安静一下", "闭嘴"
        ]
        return keywordCommands.contains { normalized.contains($0) }
    }

    /// 结束当前轮：停止拾音/播报，保留会话与设备 WAITING
    private func handleEndTurnCommand(userText: String) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 识别到结束当前轮指令，保留会话")
        commitLocalCommandTurn(userText: userText, assistantText: "好的，已停止本轮。")
        shouldReopenMic = false
        stopTurnWatchdog()
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()
        deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
        activeAudioSource?.stop()
        activeAudioSource = nil
        activeASR?.cancel()
        activeASR = nil
        activeTTSSink?.stop()
        activeTTSSink = nil
        turnDisposeBag = DisposeBag()
        isFollowUpListening = false
        isASRTurnStarted = false
        isUtteranceClosed = false
        lastPartialASRText = ""
        updatePhase(.ready)
        eventsSubject.onNext(.state(.waiting))
    }

    /// 识别为空：下发「没听清，请重说」并重试（上限 2 次），超限结束会话
    /// - Returns: 是否进入重试（false 表示已结束会话）
    @discardableResult
    private func handleEmptyASRResult() -> Bool {
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()
        isFollowUpListening = false
        emptyASRRetryCount += 1
        if emptyASRRetryCount <= 2 {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 识别为空，第 \(emptyASRRetryCount) 次重试")
            // v1.0.5：空识别下发错误提示文本（type=3 / 错误文本）
            deps.bridge.sendAIText("没听清，请重说", textType: .error, supplier: .jieli)
            // 设备同样会朗读这句提示，按应答播报处理
            suppressLocalVAD(for: Self.estimateAnswerPlayback("没听清，请重说"))
            shouldReopenMic = true
            isASRTurnStarted = false
            deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
            return true
        } else {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 识别连续为空，结束会话")
            shouldReopenMic = false
            requestExit()
            return false
        }
    }

    // MARK: - LLM 单轮（含 Function Calling）

    private func startLLMTurn(userText: String) {
        isDirectImageTurn = false
        // 持续性对话：clarify 强制沿用上下文；否则按话题相似度判断是否重置
        let forceKeep = lastTurnDecision == .clarify
        let keepContext = ChatContextSimilarity.shouldKeepContext(
            currentUserText: userText,
            previousUserText: lastTurnUserText,
            previousAnswerText: lastTurnAssistantText,
            forceKeep: forceKeep,
            threshold: deps.config.llm.contextResetSimilarityThreshold
        )
        if !keepContext {
            deps.conversationState.reset()
            eventsSubject.onNext(.sessionStarted(sessionId: currentSessionId))
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 话题差距过大，已重置上下文")
        }
        lastTurnUserText = userText

        let token = turnController.beginTurn(deviceSessionId: currentSessionId)
        let turn = ChatTurn(
            turnId: token.id,
            deviceSessionId: token.deviceSessionId,
            conversationId: token.deviceSessionId.map { String($0) } ?? "local-\(token.id.uuidString)",
            userContent: [.text(userText)],
            userText: userText,
            assistantText: "",
            responseId: nil,
            status: .processing,
            toolCalls: [],
            createdAt: Date()
        )
        currentTurn = turn
        eventsSubject.onNext(.userTurn(turn))
        eventsSubject.onNext(.progress(.thinking))

        currentInput = [
            ChatLLMMessage(role: .user, content: [.text(userText)])
        ]
        if !deps.config.llm.systemPrompt.isEmpty {
            currentInput.insert(ChatLLMMessage(role: .system, content: [.text(deps.config.llm.systemPrompt)]), at: 0)
        }
        performLLMRequest(token: token, rounds: 0, toolOutputs: [])
    }

    private func performLLMRequest(token: ChatTurnToken, rounds: Int, toolOutputs: [ChatToolResult]) {
        guard turnController.isTokenValid(token, deviceSessionId: currentSessionId) else { return }
        if !cloudProcessingInProgress {
            // v1.0.5：云端处理（语义理解/图片理解）开始，通知设备取消看门狗
            deps.bridge.notifyAction(.cloudProcessing, start: true, result: nil)
            cloudProcessingInProgress = true
        }
        startTurnWatchdog()
        let previousId: String? = deps.config.session.contextMode == .multi
            ? deps.conversationState.previousResponseId
            : nil
        var request = ChatLLMRequest.textTurn(
            model: deps.config.llm.model,
            baseURL: deps.config.llm.baseURL,
            systemPrompt: "",
            userText: "",
            previousResponseId: previousId,
            stream: deps.config.llm.stream,
            maxOutputTokens: deps.config.llm.maxOutputTokens,
            temperature: deps.config.llm.temperature,
            thinkingEnabled: deps.config.llm.thinkingEnabled
        )
        request.input = currentInput
        request.tools = toolRegistry.schemas()
        request.toolOutputs = toolOutputs

        let cancellable = deps.llm.streamChat(
            request: request,
            onDelta: { [weak self] delta in
                self?.eventsSubject.onNext(.assistantDelta(text: delta, turnToken: token))
            },
            onToolCalls: { [weak self] responseId, calls in
                self?.handleToolCalls(calls, responseId: responseId, token: token, rounds: rounds)
            },
            completion: { [weak self] result in
                self?.handleLLMCompletion(result, token: token)
            }
        )
        turnController.register(cancellable)
    }

    private func handleToolCalls(_ calls: [ChatToolCall],
                                 responseId: String?,
                                 token: ChatTurnToken,
                                 rounds: Int) {
        guard turnController.isTokenValid(token, deviceSessionId: currentSessionId) else { return }
        guard rounds < deps.config.llm.maxToolRounds else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] 工具轮数超限")
            eventsSubject.onNext(.error(.toolLimit))
            return
        }
        if let responseId = responseId, !responseId.isEmpty {
            deps.conversationState.update(with: responseId)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] LLM 工具调用: \(calls.map { $0.name }.joined(separator: ","))")
        // 工具（拍照 / 文件回读）本身有独立超时，执行期间暂停轮次看门狗，
        // 避免设备分片回传耗时被 30s 轮次超时中途打断
        stopTurnWatchdog()
        // 工具内部会直接操作设备管理器与 UI 状态，统一在主线程执行
        // （本方法可能由 URLSession 代理队列回调进入）
        toolExecutionDisposable?.dispose()
        toolExecutionDisposable = toolExecutor.execute(calls)
            .subscribeOn(MainScheduler.instance)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] results in
                self?.continueAfterTools(results, token: token, rounds: rounds + 1)
            }, onError: { [weak self] error in
                self?.finishUnfinishedTurn()
                let chatError = (error as? ChatError) ?? .toolLimit
                self?.eventsSubject.onNext(.error(chatError))
            })
    }

    private func continueAfterTools(_ results: [ChatToolResult], token: ChatTurnToken, rounds: Int) {
        guard turnController.isTokenValid(token, deviceSessionId: currentSessionId) else { return }

        let terminalResults = results.filter { $0.isTerminal }
        if !terminalResults.isEmpty {
            let reply = terminalResults.map { $0.content }.joined(separator: "；")
            finishWithToolFailure(reply: reply, token: token)
            return
        }

        let images = results.flatMap { $0.attachments }
        if !images.isEmpty {
            if var turn = currentTurn {
                turn.userContent.append(contentsOf: images)
                currentTurn = turn
                eventsSubject.onNext(.userTurn(turn))
            }
            eventsSubject.onNext(.progress(.analyzingPhoto))
            // 图片理解：action=3 start → 携带 input_image 继续请求 → completion 时 end
            var parts: [ChatContentPart] = []
            let question = results.map { $0.content }.filter { !$0.isEmpty }.joined(separator: "；")
            if !question.isEmpty {
                parts.append(.text(question))
            }
            parts.append(contentsOf: images)
            currentInput.append(ChatLLMMessage(role: .user, content: parts))
        } else {
            eventsSubject.onNext(.progress(.thinking))
        }
        // 工具执行（拍照/回读）与上一轮 LLM 已消耗设备看门狗时间；
        // 续轮前重开云端处理段，重新触发 action=3 START 续期，避免多模态请求期间设备超时退出。
        restartCloudProcessingSection()
        performLLMRequest(token: token, rounds: rounds, toolOutputs: results)
    }

    /// 重开云端处理段：结束旧段并立即开始新段，用于工具回填后的续轮请求续期设备看门狗
    private func restartCloudProcessingSection() {
        if cloudProcessingInProgress {
            deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
            cloudProcessingInProgress = false
        }
        deps.bridge.notifyAction(.cloudProcessing, start: true, result: nil)
        cloudProcessingInProgress = true
        startTurnWatchdog()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 云端处理段重开（工具续轮续期）")
    }

    private func finishWithToolFailure(reply: String, token: ChatTurnToken) {
        guard turnController.isTokenValid(token, deviceSessionId: currentSessionId),
              var turn = currentTurn else {
            return
        }
        if cloudProcessingInProgress {
            deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
            cloudProcessingInProgress = false
        }
        turn.status = .committed
        turn.assistantText = reply
        currentTurn = turn
        lastTurnAssistantText = reply
        lastTurnDecision = .end
        eventsSubject.onNext(.assistantCommitted(turn))
        deliverAnswer(turn: turn, decision: .end)
    }

    private func handleLLMCompletion(_ result: Result<ChatLLMResponse, ChatError>, token: ChatTurnToken) {
        guard turnController.isTokenValid(token, deviceSessionId: currentSessionId) else {
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 旧应答已打断，丢弃")
            return
        }
        guard var turn = currentTurn else { return }
        switch result {
        case .success(let response):
            if !response.toolCalls.isEmpty {
                // 这是工具调用中间响应，等工具结果回填后的下一轮 LLM 才做最终提交
                if let responseId = response.responseId, !responseId.isEmpty {
                    deps.conversationState.update(with: responseId)
                }
                return
            }
            if cloudProcessingInProgress {
                deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
                cloudProcessingInProgress = false
            }
            turn.status = .committed
            // 结构化输出时展示 reply 纯文本，避免 JSON 暴露给用户
            turn.assistantText = response.structuredReply?.reply ?? response.text
            turn.responseId = response.responseId
            turn.toolCalls = response.toolCalls
            currentTurn = turn
            deps.conversationState.update(with: response.responseId)
            lastTurnAssistantText = turn.assistantText
            lastTurnDecision = response.structuredReply?.decision
            eventsSubject.onNext(.assistantCommitted(turn))
            deliverAnswer(turn: turn, decision: response.structuredReply?.decision)
        case .failure(let error):
            // 服务端失败：本轮以失败说明收尾，避免列表一直停留在「思考中」
            finishUnfinishedTurn()
            eventsSubject.onNext(.error(error))
            // 凭证类错误无法自愈：立即收尾，避免设备空等看门狗超时后才退出
            if Self.isCredentialError(error) {
                JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 凭证不可用，提前结束会话")
                isEndingByCredentialError = true
                shouldReopenMic = false
                stopTurnWatchdog()
                requestExit()
            }
        }
    }

    /// 凭证类错误：本轮及后续轮次均无法自愈，需重新扫码
    private static func isCredentialError(_ error: ChatError) -> Bool {
        switch error {
        case .missingLLMKey, .missingASRKey, .missingTTSKey:
            return true
        case .deviceBusy, .sessionChanged, .network, .llmTimeout, .toolLimit,
             .deviceImageTimeout, .deviceReadFailed, .imageTooLarge, .serverRejected:
            return false
        }
    }

    // MARK: - 文本 / TTS 下发

    private func deliverAnswer(turn: ChatTurn, decision: ChatTurnDecision?) {
        let cfg = effectiveConfig
        // ② 识别文本：独立 action=1 包裹
        if !isDirectImageTurn, cfg?.needAsrText == true, !turn.userText.isEmpty {
            deps.bridge.notifyAction(.transferData, start: true, result: nil)
            deps.bridge.sendAIText(turn.userText, textType: .asr, supplier: .jieli)
            deps.bridge.notifyAction(.transferData, start: false, result: nil)
        }
        // ⑤ 应答文本：独立 action=1 包裹
        if cfg?.needAnswerText == true, !turn.assistantText.isEmpty {
            deps.bridge.notifyAction(.transferData, start: true, result: nil)
            deps.bridge.sendAIText(turn.assistantText, textType: .answer, supplier: .jieli)
            deps.bridge.notifyAction(.transferData, start: false, result: nil)
            // 设备接下来会朗读这段文本，期间本地 VAD 静默，避免把播报声当成用户说话
            suppressLocalVAD(for: Self.estimateAnswerPlayback(turn.assistantText))
        }

        // ⑥ 应答 TTS：独立 action=1 包裹
        let shouldTTS = ttsOutputMode != .disabled
        if shouldTTS && !turn.assistantText.isEmpty {
            deps.bridge.notifyAction(.transferData, start: true, result: nil)
            let toDevice = ttsOutputMode == .deviceData
            if !toDevice {
                do {
                    try JLAudioSessionManager.shared.activateForA2DPPlayback()
                } catch {
                    JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] A2DP 音频会话激活失败: \(error.localizedDescription)")
                }
            }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] TTS 输出方式 -> \(Self.describeTTSOutputMode(ttsOutputMode))")
            let sink = deps.ttsSinkFactory(toDevice)
            sink.onFatalError = { [weak self] in
                self?.handleTTSSendFailure(turn: turn, decision: decision)
            }
            if !toDevice {
                sink.onPlaybackFinished = { [weak self] in
                    self?.handleLocalTTSPlaybackFinished()
                }
            }
            activeTTSSink = sink
            deps.tts.synthesize(text: turn.assistantText, config: deps.config.tts)
                .subscribe(onNext: { [weak self] chunk in
                    self?.handleTTSChunk(chunk, sink: sink)
                }, onError: { [weak self] _ in
                    self?.finishAnswerDelivery(turn: turn, failed: true, decision: decision, ttsSectionStarted: true)
                }, onCompleted: { [weak self] in
                    sink.flush { [weak self] in
                        self?.finishAnswerDelivery(turn: turn, failed: false, decision: decision, ttsSectionStarted: true)
                    }
                })
                .disposed(by: disposeBag)
        } else {
            finishAnswerDelivery(turn: turn, failed: false, decision: decision, ttsSectionStarted: false)
        }
    }

    private func handleTTSChunk(_ chunk: ChatTTSChunk, sink: ChatTTSSinking) {
        switch chunk.kind {
        case .audio(let pcm):
            sink.play(pcm)
        case .sentenceStart, .sentenceEnd, .finished:
            break
        case .failed(let message):
            JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] TTS 失败: \(message)")
        }
    }

    /// TTS 编码/下发致命失败：清空队列、中止整轮并退出会话（协议约定）
    private func handleTTSSendFailure(turn: ChatTurn, decision: ChatTurnDecision?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.activeTTSSink?.stop()
            self.activeTTSSink = nil
            self.finishAnswerDelivery(turn: turn, failed: true, decision: decision, ttsSectionStarted: true)
            self.requestExit()
        }
    }

    private func finishAnswerDelivery(turn _: ChatTurn, failed: Bool, decision: ChatTurnDecision?, ttsSectionStarted: Bool) {
        stopTurnWatchdog()
        stopMaxSpeechWatchdog()
        updatePhase(.ready)
        // ⑥ TTS 段独立结束（②⑤ 已在 deliverAnswer 内各自 START/END）
        if ttsSectionStarted {
            if failed || !(activeTTSSink is LocalPlaybackSink) {
                deps.bridge.notifyAction(.transferData, start: false, result: nil)
            } else {
                pendingTransferDataEndAfterLocalPlayback = true
            }
        }
        if failed {
            eventsSubject.onNext(.error(.network))
            shouldReopenMic = false
            flushPendingRecordRequestIfNeeded()
            return
        }
        var shouldReopenAfterAnswer = false
        var shouldExitAfterAnswer = false
        if pendingRecordRequest != nil {
            // 工具请求了设备录制：本轮应答播报完即退出会话，交由 ChatManager 启动录制
            shouldExitAfterAnswer = true
        } else if isDirectImageTurn {
            // 设备按键直接识图是无语音输入的单次图片轮次，完成后退出会话
            shouldExitAfterAnswer = true
        } else {
            switch decision {
            case .clarify, .continueTurn:
                shouldReopenAfterAnswer = true
            case .endTurn:
                // 用户明确要求结束当前轮：不退出会话，也不立即重新开麦。
                // 设备保持 WAITING，用户下一次主动唤醒可继续原会话。
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 用户要求结束当前轮，保留会话并停止拾音")
                shouldReopenAfterAnswer = false
                shouldExitAfterAnswer = false
            case .end:
                shouldExitAfterAnswer = true
            case .answer, nil:
                // answer 表示一次性完整答复：默认结束整个会话。
                // 但持续性互动常被模型误标为 answer，按 reply 的邀请语义做兜底。
                if selfAwaitsUserContinuation(turn: currentTurn) {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 应答邀请用户继续参与，按持续对话重新开麦")
                    shouldReopenAfterAnswer = true
                    shouldExitAfterAnswer = false
                } else {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 完整答复结束会话，等待设备播报结束后退出")
                    shouldReopenAfterAnswer = false
                    shouldExitAfterAnswer = true
                }
            }
        }
        if ttsSectionStarted && activeTTSSink is LocalPlaybackSink {
            if shouldReopenAfterAnswer {
                pendingReopenAfterLocalPlayback = true
                shouldReopenMic = false
            } else if shouldExitAfterAnswer {
                pendingExitAfterLocalPlayback = true
                shouldReopenMic = false
            } else {
                pendingReopenAfterLocalPlayback = false
                pendingExitAfterLocalPlayback = false
                shouldReopenMic = false
            }
        } else {
            pendingReopenAfterLocalPlayback = false
            pendingExitAfterLocalPlayback = false
            if shouldExitAfterAnswer {
                scheduleExit()
            } else {
                shouldReopenMic = shouldReopenAfterAnswer
            }
            // 本地播放场景不在此触发录制，等播放结束（handleLocalTTSPlaybackFinished）再触发
            flushPendingRecordRequestIfNeeded()
        }
    }

    private func pauseLocalPlayback() {
        activeTTSSink?.stop()
    }

    private func handleLocalTTSPlaybackFinished() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.pendingTransferDataEndAfterLocalPlayback {
                self.pendingTransferDataEndAfterLocalPlayback = false
                self.deps.bridge.notifyAction(.transferData, start: false, result: nil)
            }
            if self.pendingExitAfterLocalPlayback {
                self.pendingExitAfterLocalPlayback = false
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地 TTS 播放结束，正常退出会话")
                self.requestExit()
            } else if self.pendingReopenAfterLocalPlayback {
                self.pendingReopenAfterLocalPlayback = false
                // 待启动录制时不再开麦，交由 ChatManager 结束会话并启动录制
                if self.pendingRecordRequest != nil {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地 TTS 播放结束，存在待启动录制，跳过开麦")
                } else {
                    self.shouldReopenMic = true
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地 TTS 播放结束，重新开麦")
                    if self.lastDeviceState == .waiting {
                        self.startDeviceAudioSession(isFollowUp: true)
                    }
                }
            }
            self.flushPendingRecordRequestIfNeeded()
        }
    }

    // MARK: - 拍照图片理解（take_photo 工具）

    private func handleResourceInfo(_ model: JLAVCaptureModel) {
        guard model.operation == AVCaptureOperation.photo else { return }
        // take_photo 工具自行等待并读取资源，避免同一条资源被两条链路重复回读
        guard !isPhotoToolInFlight else { return }
        if !isDirectImageTurn {
            // 设备直接拍照并推送资源信息（协议允许不经过拍照请求）：
            // 会话空闲时主动进入直接识图，读回照片交给云端理解
            guard canStartDevicePhotoTurn() else {
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 收到拍照资源但当前无空闲会话，忽略")
                return
            }
            isDirectImageTurn = true
            isDirectImageResourceHandled = false
            directImageSessionId = model.sessionId
            shouldReopenMic = false
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备直接推送拍照资源，开始识图 sessionId=\(model.sessionId)")
        }
        guard !isDirectImageResourceHandled else { return }
        let expectedSession = directImageSessionId ?? currentSessionId
        if let expectedSession = expectedSession,
           model.sessionId != expectedSession,
           model.sessionId != currentSessionId {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 图片资源会话不匹配 resource=\(model.sessionId) expected=\(expectedSession)")
            return
        }
        isDirectImageResourceHandled = true
        eventsSubject.onNext(.progress(.readingPhoto))
        let mimeType = imageMimeType(for: model.filePath)
        cancelDirectImageRead()
        directImageReadDisposable = readPhotoResource(model)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] imageData in
                self?.directImageReadDisposable = nil
                self?.startDirectImageRecognition(imageData: imageData, mimeType: mimeType)
            }, onError: { [weak self] error in
                JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] 直接识图读取失败: \(error.localizedDescription)")
                self?.directImageReadDisposable = nil
                let chatError = (error as? ChatError) ?? .deviceReadFailed
                self?.eventsSubject.onNext(.error(chatError))
                self?.requestExit()
            })
    }

    /// 设备主动发起拍照：按协议必须回复结果码，接受后等待资源信息并读回分析
    private func handleDeviceCaptureRequest(opSN: UInt8, sessionId: UInt8) {
        // 已进入直接识图（设备先推了 CAPTURING）：允许拍照请求，避免设备等待回复挂起
        if isDirectImageTurn {
            if !isDirectImageResourceHandled {
                deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x00)
                if directImageSessionId == nil {
                    directImageSessionId = sessionId
                }
                eventsSubject.onNext(.progress(.waitingDevicePhoto))
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备主动拍照请求已接受（识图中）opSN=\(opSN)")
            } else {
                deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x03)
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备主动拍照请求拒绝：照片回读中 opSN=\(opSN)")
            }
            return
        }
        guard isChatActive else {
            deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x01)
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备主动拍照请求拒绝：对话未激活 opSN=\(opSN)")
            return
        }
        guard deps.bridge.supportsPhotoCapture() else {
            deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x02)
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 设备主动拍照请求拒绝：设备不支持拍照 opSN=\(opSN)")
            return
        }
        guard canStartDevicePhotoTurn() else {
            deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x01)
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备主动拍照请求拒绝：SDK 忙 opSN=\(opSN)")
            return
        }
        deps.bridge.replyCaptureResponse(opSN: opSN, result: 0x00)
        isDirectImageTurn = true
        isDirectImageResourceHandled = false
        directImageSessionId = sessionId
        shouldReopenMic = false
        eventsSubject.onNext(.progress(.waitingDevicePhoto))
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备主动拍照请求已接受 sessionId=\(sessionId)")
    }

    /// 是否允许开启设备主动拍照的识图轮次
    private func canStartDevicePhotoTurn() -> Bool {
        isChatActive
            && !isPhotoToolInFlight
            && !cloudProcessingInProgress
            && activeASR == nil
            && !isASRTurnStarted
            && currentTurn?.status != .processing
    }

    private func beginDirectImageTurnIfNeeded(sessionId: UInt8) {
        guard isChatActive,
              !isDirectImageTurn,
              !isPhotoToolInFlight,
              !cloudProcessingInProgress,
              activeASR == nil,
              !isASRTurnStarted,
              currentTurn?.status != .processing else {
            return
        }
        guard currentSessionId == nil || currentSessionId == sessionId else { return }
        isDirectImageTurn = true
        isDirectImageResourceHandled = false
        directImageSessionId = sessionId
        shouldReopenMic = false
        eventsSubject.onNext(.progress(.waitingDevicePhoto))
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备按键直接识图开始 sessionId=\(sessionId)")
    }

    private func startDirectImageRecognition(imageData: Data, mimeType: String) {
        guard isDirectImageTurn else { return }
        guard !imageData.isEmpty else {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 设备图片资源为空")
            eventsSubject.onNext(.error(.deviceReadFailed))
            requestExit()
            return
        }
        imagePrepareDisposable?.dispose()
        imagePrepareDisposable = prepareImagePart(data: imageData, mimeType: mimeType)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] imagePart in
                self?.imagePrepareDisposable = nil
                self?.beginDirectImageRecognition(imagePart: imagePart)
            }, onError: { [weak self] error in
                self?.imagePrepareDisposable = nil
                let chatError = (error as? ChatError) ?? .imageTooLarge
                JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] 图片预处理失败: \(chatError)")
                self?.eventsSubject.onNext(.error(chatError))
                self?.requestExit()
            })
    }

    private func beginDirectImageRecognition(imagePart: ChatContentPart) {
        guard isDirectImageTurn else { return }
        eventsSubject.onNext(.progress(.analyzingPhoto))
        deps.conversationState.reset()
        lastTurnUserText = Self.directImagePrompt
        lastTurnAssistantText = nil
        lastTurnDecision = nil

        let token = turnController.beginTurn(deviceSessionId: currentSessionId)
        let userContent: [ChatContentPart] = [
            .text(Self.directImagePrompt),
            imagePart
        ]
        let turn = ChatTurn(
            turnId: token.id,
            deviceSessionId: token.deviceSessionId,
            conversationId: token.deviceSessionId.map { String($0) } ?? "local-\(token.id.uuidString)",
            userContent: userContent,
            userText: Self.directImagePrompt,
            assistantText: "",
            responseId: nil,
            status: .processing,
            toolCalls: [],
            createdAt: Date()
        )
        currentTurn = turn
        eventsSubject.onNext(.userTurn(turn))

        currentInput = []
        if !deps.config.llm.systemPrompt.isEmpty {
            currentInput.append(ChatLLMMessage(role: .system, content: [.text(deps.config.llm.systemPrompt)]))
        }
        currentInput.append(ChatLLMMessage(role: .user, content: userContent))
        performLLMRequest(token: token, rounds: 0, toolOutputs: [])
    }

    /// 释放设备图片回读订阅
    ///
    /// 正常结束由设备 `JL_FileContentResultEnd/Fail/Cancel` 回调收尾；
    /// 这里只处理重入、打断、断连等需要主动中止的场景。
    private func cancelDirectImageRead() {
        guard directImageReadDisposable != nil else { return }
        directImageReadDisposable?.dispose()
        directImageReadDisposable = nil
        deps.bridge.notifyAction(.transferFile, start: false, result: nil)
        deps.bridge.cancelFileRead()
    }

    /// 压缩图片并按阈值决定 Base64 内联 / Files API
    private func prepareImagePart(data: Data, mimeType: String) -> Observable<ChatContentPart> {
        return ChatImageProcessor.prepare(
            data: data,
            mimeType: mimeType,
            config: deps.config.image,
            uploader: deps.imageUploader
        )
    }

    private func cancelImagePreparation() {
        imagePrepareDisposable?.dispose()
        imagePrepareDisposable = nil
    }

    private func imageMimeType(for filePath: String?) -> String {
        switch (filePath as NSString?)?.pathExtension.lowercased() {
        case "png":
            return "image/png"
        case "webp":
            return "image/webp"
        default:
            return "image/jpeg"
        }
    }

    private func capturePhotoToolResult() -> Observable<ChatToolResult> {
        guard deps.bridge.supportsPhotoCapture() else {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 设备不支持拍照")
            return Observable.just(ChatToolResult(
                callId: "",
                content: "设备暂不支持拍照",
                attachments: [],
                isTerminal: true
            ))
        }
        return capturePhotoImage()
            .flatMap { [weak self] imageData -> Observable<ChatToolResult> in
                guard let self = self else { return .empty() }
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 拍照完成 imageBytes=\(imageData.count)")
                return self.prepareImagePart(data: imageData, mimeType: "image/jpeg")
                    .map { imagePart in
                        self.eventsSubject.onNext(.progress(.analyzingPhoto))
                        return ChatToolResult(
                            callId: "",
                            content: "已拍照",
                            attachments: [imagePart]
                        )
                    }
            }
            .catch { error in
                JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拍照未完成: \(error.localizedDescription)")
                if let chatError = error as? ChatError {
                    switch chatError {
                    case .deviceBusy, .sessionChanged, .toolLimit:
                        break
                    default:
                        return Observable.error(chatError)
                    }
                }
                return Observable.just(ChatToolResult(
                    callId: "",
                    content: "设备端未响应未能完成拍照动作",
                    attachments: [],
                    isTerminal: true
                ))
            }
    }

    private func controlPlaybackToolResult(action: String) -> Observable<ChatToolResult> {
        deps.bridge.controlPlayback(action: action)
            .map { message in
                ChatToolResult(callId: "", content: message, attachments: [])
            }
            .catch { error in
                JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 播放控制失败: \(error.localizedDescription)")
                return Observable.just(ChatToolResult(
                    callId: "",
                    content: "设备暂不支持播放控制",
                    attachments: [],
                    isTerminal: true
                ))
            }
    }

    private func capturePhotoImage() -> Observable<Data> {
        isPhotoToolInFlight = true
        eventsSubject.onNext(.progress(.preparingCapture))
        return prepareDeviceForPhotoCapture()
            .flatMap { [weak self] _ -> Observable<Data> in
                guard let self = self else { return .empty() }
                return self.performCapturePhotoCommand()
            }
            .do(onDispose: { [weak self] in
                self?.isPhotoToolInFlight = false
            })
    }

    /// 拍照前先结束云端处理段并等待设备回到 WAITING
    ///
    /// 协议约定拍照发生在 action=3 END、设备回到 WAITING 之后；
    /// 若仍在 PROCESSING 段内直接下发 0x38，设备会短暂进入 CAPTURING 后
    /// 以 reason=0x03（资源缺失）主动退出会话。
    private func prepareDeviceForPhotoCapture() -> Observable<Void> {
        Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }
            guard self.cloudProcessingInProgress else {
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 拍照前无需结束云端处理段，直接下发拍照命令")
                observer.onNext(())
                observer.onCompleted()
                return Disposables.create()
            }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 拍照前结束云端处理段，等待设备 WAITING")
            let expectedSession = self.currentSessionId
            let disposable = self.deps.bridge.events
                .compactMap { event -> Bool? in
                    guard case .stateChanged(let status) = event else { return nil }
                    return status.state == .waiting && status.sessionId == expectedSession
                }
                .take(1)
                // 设备处理 END 与回 WAITING 存在数百毫秒到 1s 的延迟，留足余量再兜底
                .timeout(.seconds(2), scheduler: MainScheduler.instance)
                .subscribe(onNext: { _ in
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 设备已回 WAITING，开始下发拍照命令")
                    observer.onNext(())
                    observer.onCompleted()
                }, onError: { _ in
                    // 设备未及时回报 WAITING 时继续下发，由拍照命令结果兜底
                    JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 等待 WAITING 超时，继续下发拍照命令")
                    observer.onNext(())
                    observer.onCompleted()
                })
            self.cloudProcessingInProgress = false
            self.deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
            return disposable
        }
    }

    private func performCapturePhotoCommand() -> Observable<Data> {
        Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }
            let bag = CompositeDisposable()
            var captureCommandFinished = false
            let sessionId = self.currentSessionId ?? 0
            self.eventsSubject.onNext(.progress(.waitingDeviceResponse))
            self.deps.bridge.capturePhoto(sessionId: sessionId) { status, _, _ in
                guard !captureCommandFinished else { return }
                captureCommandFinished = true
                guard status == .success else {
                    JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 拍照命令失败 status=\(status.rawValue)")
                    if status == .noResponse {
                        observer.onError(ChatError.deviceImageTimeout)
                    } else {
                        observer.onError(ChatError.deviceBusy)
                    }
                    return
                }
                JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 拍照命令下发成功，等待资源信息")
            }
            let resourceDisposable = self.deps.bridge.events
                .compactMap { event -> JLAVCaptureModel? in
                    // 只认拍照资源，避免误吞录像 / 录音结束推送的资源信息
                    if case .resourceInfo(let model) = event, model.operation == AVCaptureOperation.photo {
                        return model
                    }
                    return nil
                }
                .take(1)
                .subscribe(onNext: { [weak self, bag] model in
                    guard let self = self else { return }
                    let filePath = model.filePath.isEmpty ? "-" : model.filePath
                    let text = "[AIChatCoordinator] 收到拍照资源信息 session=\(model.sessionId) file=\(filePath)"
                    JLLogManager.logLevel(.DEBUG, content: text)
                    let readDisposable = self.readPhotoResource(model).subscribe(observer)
                    _ = bag.insert(readDisposable)
                }, onError: { error in
                    observer.onError(error)
                })
            _ = bag.insert(resourceDisposable)
            return bag
        }
    }

    private func readPhotoResource(_ model: JLAVCaptureModel) -> Observable<Data> {
        Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }
            self.deps.bridge.notifyAction(.transferFile, start: true, result: nil)
            self.eventsSubject.onNext(.progress(.readingPhoto))
            var imageData = Data()
            var finished = false
            let contentDisposable = self.deps.bridge.events
                .compactMap { event -> (JL_FileContentResult, Data)? in
                    if case .fileRead(let result, let data, _) = event {
                        return (result, data ?? Data())
                    }
                    return nil
                }
                .subscribe(onNext: { [weak self] result, data in
                    guard let self = self else { return }
                    switch result {
                    case .start:
                        break
                    case .reading:
                        imageData.append(data)
                    case .end:
                        finished = true
                        self.deps.bridge.notifyAction(.transferFile, start: false, result: nil)
                        observer.onNext(imageData)
                        observer.onCompleted()
                    default:
                        // 失败 / 取消 / CRC 错误：结束传输并让本轮以失败说明收尾
                        finished = true
                        self.deps.bridge.notifyAction(.transferFile, start: false, result: nil)
                        self.deps.bridge.cancelFileRead()
                        JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 文件回读异常 result=\(result.rawValue)")
                        observer.onError(ChatError.deviceReadFailed)
                    }
                }, onError: { [weak self] error in
                    finished = true
                    self?.deps.bridge.notifyAction(.transferFile, start: false, result: nil)
                    self?.deps.bridge.cancelFileRead()
                    JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 文件回读中断: \(error.localizedDescription)")
                    observer.onError(ChatError.deviceReadFailed)
                })
            self.deps.bridge.readResource(model)
            return Disposables.create {
                contentDisposable.dispose()
                if !finished {
                    self.deps.bridge.notifyAction(.transferFile, start: false, result: nil)
                    self.deps.bridge.cancelFileRead()
                }
            }
        }
    }

    // MARK: - 设备录音 / 录像工具

    /// 开始设备录音
    ///
    /// 录制与 AI 对话互斥（设备侧麦克风资源），因此不在此处直接下发命令：
    /// 先记录待启动的录制请求，等本轮应答播报完成后由 `ChatManager` 结束会话再启动录制。
    private func startDeviceAudioRecording() -> Observable<String> {
        guard DeviceAudioRecordService.shared.isSupported.value else {
            return Observable.just("设备不支持录音")
        }
        guard DeviceAudioRecordService.shared.state.value != .recording else {
            return Observable.just("设备已在录音中")
        }
        stageDeviceRecordRequest(kind: .audio)
        return Observable.just("好的，正在结束对话并开始录音")
    }

    /// 停止设备录音
    ///
    /// 录音进行中禁止进入 AI 对话，故本工具实际不可达，仅返回提示语，不下发命令。
    private func stopDeviceAudioRecording() -> Observable<String> {
        Observable.just("请先在眼镜页停止录音")
    }

    /// 记录待启动的录制请求，并挂兜底看门狗
    private func stageDeviceRecordRequest(kind: DeviceRecordRequest.Kind) {
        pendingRecordRequest = DeviceRecordRequest(kind: kind, sessionId: currentSessionId)
        startRecordRequestWatchdog()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 已记录待启动录制 kind=\(kind)，等待本轮应答交付完成")
    }

    /// 兜底：应答交付异常时仍能触发录制，避免请求悬空
    private func startRecordRequestWatchdog() {
        stopRecordRequestWatchdog()
        recordRequestWatchdog = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 录制请求看门狗触发，强制结束会话并启动录制")
            self?.flushPendingRecordRequestIfNeeded()
        }
    }

    private func stopRecordRequestWatchdog() {
        recordRequestWatchdog?.invalidate()
        recordRequestWatchdog = nil
    }

    /// 应答交付完成后触发待启动的录制
    ///
    /// 录制与 AI 对话互斥：必须等设备**真正退出对话模式**（收到 EXIT 确认或 5s 兜底收尾）
    /// 之后再下发录制命令，否则设备仍处于对话态，录制命令可能被拒。
    /// 因此这里只负责把退出流程推起来，真正的触发在 `cleanup()` 之后。
    private func flushPendingRecordRequestIfNeeded() {
        guard pendingRecordRequest != nil else { return }
        guard isChatActive else {
            emitPendingRecordRequest()
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 存在待启动录制，先退出会话")
        shouldReopenMic = false
        // 设备播报中不再等待设备回 WAITING，直接走退出（本会话即将结束）
        pendingExit = false
        requestExit()
    }

    /// 会话已结束，正式触发设备录制（幂等）
    private func emitPendingRecordRequest() {
        guard let request = pendingRecordRequest else { return }
        pendingRecordRequest = nil
        stopRecordRequestWatchdog()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 会话已结束，启动设备录制")
        eventsSubject.onNext(.requestEndSessionForRecording(request))
    }

    // MARK: - 本地模式

    func startLocalSession() {
        isChatActive = true
        isFollowUpListening = false
        effectiveConfig = JLAIChatConfig(asrText: false, answerText: false, needTTS: false, ttsToDevice: false)
        ttsOutputMode = .disabled
        currentSessionId = nil
        let source = deps.audioSourceFactory(.localMic, nil)
        activeAudioSource = source
        startASR(with: source)
        eventsSubject.onNext(.state(.waiting))
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地会话已启动")
    }

    /// 本地文本调试入口
    func sendText(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        currentSessionId = nil
        startLLMTurn(userText: text)
    }

    // MARK: - SDK 看门狗

    /// 30s 轮次停滞看门狗（开麦到本轮结束；上行/下发/LLM 每包重置）
    private func startTurnWatchdog() {
        stopTurnWatchdog()
        turnWatchdog = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
            self?.handleTurnWatchdogTimeout()
        }
    }

    private func stopTurnWatchdog() {
        turnWatchdog?.invalidate()
        turnWatchdog = nil
    }

    private func handleTurnWatchdogTimeout() {
        JLLogManager.logLevel(.ERROR, content: "[AIChatCoordinator] 轮次停滞 30s 超时，结束会话")
        eventsSubject.onNext(.error(.llmTimeout))
        interrupt()
        requestExit()
    }

    /// 5s 退出兜底（发 EXIT 后未收到 IDLE 强制收尾）
    private func startExitWatchdog() {
        stopExitWatchdog()
        exitWatchdog = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 退出兜底 5s 超时，强制收尾")
            self?.cleanup()
        }
    }

    private func stopExitWatchdog() {
        exitWatchdog?.invalidate()
        exitWatchdog = nil
    }

    /// 40s 单轮拾音上限（为较长的思考停顿与表达留出余量）
    private func startMaxSpeechWatchdog() {
        stopMaxSpeechWatchdog()
        maxSpeechWatchdog = Timer.scheduledTimer(withTimeInterval: 40, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 单轮拾音 40s 上限，强制收尾")
            self.isUtteranceClosed = true
            self.deps.vad.reset()
            self.stopLocalSpeechSilenceTimer()
            self.activeASR?.finish()
            self.startASRFinalizeWatchdog()
            self.deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
        }
    }

    private func stopMaxSpeechWatchdog() {
        maxSpeechWatchdog?.invalidate()
        maxSpeechWatchdog = nil
    }

    /// 云端 ASR 已经识别出部分文本但迟迟没有 final 时，主动收口。
    private func startASRSilenceTimer() {
        stopASRSilenceTimer()
        asrSilenceTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in
            self?.handleASRSilenceTimeout()
        }
    }

    private func stopASRSilenceTimer() {
        asrSilenceTimer?.invalidate()
        asrSilenceTimer = nil
    }

    private func handleASRSilenceTimeout() {
        guard !isASRTurnStarted else { return }
        let text = lastPartialASRText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] ASR 已识别部分文本，6s 未继续，主动断句")
        finalizeASRResult(text: text)
    }

    /// 应答播报时长估算
    ///
    /// 设备收到应答文本后会自行朗读，朗读期间麦克风回采会被本地能量 VAD 误判为人声。
    /// 按中文字速估算朗读时长，宁长勿短：估长了只是少了本地快速收口（云端 VAD 照常兜底），
    /// 估短了才会重新出现播报回采触发的空轮次。
    private static func estimateAnswerPlayback(_ text: String) -> TimeInterval {
        let seconds = Double(text.count) / answerPlaybackCharsPerSecond
        return min(seconds + answerPlaybackTailSeconds, answerPlaybackMaxSeconds)
    }

    /// 应答朗读语速（字/秒）
    private static let answerPlaybackCharsPerSecond = 4.0
    /// 朗读结束后的余量（秒）
    private static let answerPlaybackTailSeconds = 0.6
    /// 单次静默上限（秒）
    private static let answerPlaybackMaxSeconds = 20.0

    /// 应答播报期间让本地 VAD 静默
    ///
    /// 只停本地 VAD 判定，**不停上行**：用户中途插话仍会进云端 ASR 并由服务端 VAD 收口。
    private func suppressLocalVAD(for duration: TimeInterval) {
        guard duration > 0 else { return }
        vadSuppressedUntil = Date().addingTimeInterval(duration)
        deps.vad.reset()
        stopLocalSpeechSilenceTimer()
        stopMaxSpeechWatchdog()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 应答播报期间本地 VAD 静默 \(String(format: "%.1f", duration))s")
    }

    /// 断句后等待 ASR 定稿的兜底
    ///
    /// 已通知 ASR 收口后仍长时间拿不到任何识别结果（连接慢、服务端无响应）时，
    /// 按「识别为空」走既有重试策略，避免设备干等到自身看门狗超时后退出。
    private func startASRFinalizeWatchdog() {
        stopASRFinalizeWatchdog()
        asrFinalizeWatchdog = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            self?.handleASRFinalizeTimeout()
        }
    }

    private func stopASRFinalizeWatchdog() {
        asrFinalizeWatchdog?.invalidate()
        asrFinalizeWatchdog = nil
    }

    private func handleASRFinalizeTimeout() {
        guard !isASRTurnStarted else { return }
        deps.vad.reset()
        // 已有部分文本时优先按该文本收口，不能再判为「无识别结果」并重开拾音
        let partialText = lastPartialASRText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !partialText.isEmpty {
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 断句后 8s 未定稿，使用已有识别文本收口")
            activeASR?.cancel()
            activeASR = nil
            finalizeASRResult(text: partialText)
            return
        }
        // 丢弃该实例，避免超时恢复后迟到的识别结果又起一轮
        activeASR?.cancel()
        activeASR = nil
        if isLocalVADCutedTurn && localVADMisfireCount < Self.maxLocalVADMisfires {
            // 本地 VAD 误触（环境噪声等）断出的空轮次：静默重开拾音，
            // 既不提示也不计入空识别重试，更不能据此结束会话
            localVADMisfireCount += 1
            JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 本地断句后无识别结果，判定误触，静默重开拾音 \(localVADMisfireCount)/\(Self.maxLocalVADMisfires)")
            shouldReopenMic = true
            isASRTurnStarted = false
            // 断句时已下发过停止录音，此处直接重开拾音；
            // 不再补发 stop，避免 stop/start 连发触发设备回传过期停止事件
            if lastDeviceState == .waiting {
                startDeviceAudioSession(isFollowUp: true)
            }
            return
        }
        JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 断句后 8s 无识别结果，按识别为空处理")
        guard handleEmptyASRResult(), lastDeviceState == .waiting else { return }
        // 设备已处于等待态，不会再上报 WAITING，直接重开拾音
        startDeviceAudioSession(isFollowUp: true)
    }

    /// 本地检测到语音活动后，超过 1.2s 没有新语音帧就主动收口。
    private func startLocalSpeechSilenceTimer() {
        stopLocalSpeechSilenceTimer()
        localSpeechSilenceTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
            self?.handleLocalSpeechSilenceTimeout()
        }
    }

    private func stopLocalSpeechSilenceTimer() {
        localSpeechSilenceTimer?.invalidate()
        localSpeechSilenceTimer = nil
    }

    /// 重新开麦后启动追听计时：20s 等开口 + 40s 绝对上限
    private func startFollowUpListeningTimers() {
        stopFollowUpListeningTimers()
        guard isFollowUpListening else { return }
        startFollowUpSilenceTimer()
        followUpMaxListenTimer = Timer.scheduledTimer(
            withTimeInterval: Self.followUpMaxListenTimeout,
            repeats: false
        ) { [weak self] _ in
            self?.handleFollowUpMaxListenTimeout()
        }
    }

    /// 20s 静默等待：只负责“用户尚未开口”
    private func startFollowUpSilenceTimer() {
        guard isFollowUpListening else { return }
        stopFollowUpSilenceTimer()
        followUpSilenceTimer = Timer.scheduledTimer(
            withTimeInterval: Self.followUpSilenceTimeout,
            repeats: false
        ) { [weak self] _ in
            self?.handleFollowUpSilenceTimeout()
        }
    }

    private func stopFollowUpSilenceTimer() {
        followUpSilenceTimer?.invalidate()
        followUpSilenceTimer = nil
    }

    private func stopFollowUpListeningTimers() {
        stopFollowUpSilenceTimer()
        followUpMaxListenTimer?.invalidate()
        followUpMaxListenTimer = nil
    }

    /// 用户开口后又因无 ASR 文本被判为噪声时，重新等待下一次开口
    private func restartFollowUpSilenceTimerIfNeeded() {
        guard isFollowUpListening else { return }
        startFollowUpSilenceTimer()
    }

    private func handleFollowUpSilenceTimeout() {
        guard isFollowUpListening,
              !isASRTurnStarted,
              !isUtteranceClosed,
              !hasASRTextThisTurn else { return }
        endFollowUpListening(reason: "重新开麦 20s 未检测到用户开口")
    }

    private func handleFollowUpMaxListenTimeout() {
        guard isFollowUpListening,
              !isASRTurnStarted,
              !isUtteranceClosed,
              !hasASRTextThisTurn else { return }
        endFollowUpListening(reason: "重新开麦 40s 未收到有效识别文本")
    }

    private func endFollowUpListening(reason: String) {
        JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] \(reason)，结束会话")
        shouldReopenMic = false
        isFollowUpListening = false
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        stopASRFinalizeWatchdog()
        isUtteranceClosed = true
        activeASR?.cancel()
        activeASR = nil
        deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
        requestExit()
    }

    /// 本地 VAD 准备收口时，若 ASR 尚未返回任何文本，则按噪声处理并继续拾音
    ///
    /// 设备拾音保持开启，避免先停麦、8s 空识别兜底后又自动开麦。
    /// - Parameter source: 触发本地收口的来源，仅用于日志排查
    /// - Returns: true 表示已忽略本次本地收口
    private func ignoreLocalVADCutWithoutText(source: String) -> Bool {
        guard lastPartialASRText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        JLLogManager.logLevel(
            .DEBUG,
            content: "[AIChatCoordinator] 本地 VAD \(source) 但 ASR 尚无文本，按噪声处理并继续拾音"
        )
        deps.vad.reset()
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        restartFollowUpSilenceTimerIfNeeded()
        return true
    }

    private func handleLocalSpeechSilenceTimeout() {
        guard !isASRTurnStarted, !isUtteranceClosed else { return }
        guard !ignoreLocalVADCutWithoutText(source: "本地语音活动 1.2s 未继续") else { return }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 本地语音活动 1.2s 未继续，主动断句")
        isUtteranceClosed = true
        deps.vad.reset()
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        isLocalVADCutedTurn = true
        activeASR?.finish()
        startASRFinalizeWatchdog()
        deps.bridge.stopDeviceAudio(reason: .normal, result: nil)
        updatePhase(.awaitingAnswer)
    }

    /// 根据 TTS 播放归属决定退出时机：设备播放等 WAITING，本机播放立即退出
    private func scheduleExit() {
        shouldReopenMic = false
        let devicePlaysTTS = effectiveConfig?.ttsToDevice ?? false
        let deviceSpeaksAnswerText = effectiveConfig?.needAnswerText ?? false
        if devicePlaysTTS || deviceSpeaksAnswerText {
            pendingExit = true
            JLLogManager.logLevel(.DEBUG, content: "[AIChatCoordinator] 等设备播完应答回 WAITING 后退出")
        } else {
            requestExit()
        }
    }

    /// 主动退出并启动 5s 兜底
    private func requestExit() {
        guard currentSessionId != nil else { return }
        deps.bridge.chatExit(result: nil)
        startExitWatchdog()
    }

    // MARK: - 控制

    /// 以失败说明关闭尚未完成的轮次
    ///
    /// 设备异常退出、服务端请求失败或会话被强制收尾时，轮次仍停留在 processing，
    /// 对话列表会一直显示「思考中…」且该轮不进入历史记录。这里统一补一条失败说明，
    /// 由 ChatManager 按已提交轮次落库，保证列表与历史都有明确结束状态。
    private func finishUnfinishedTurn() {
        guard var turn = currentTurn, turn.status == .processing else { return }
        if cloudProcessingInProgress {
            deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
            cloudProcessingInProgress = false
        }
        let text = R.string.localizable
            .anErrorOccurredOnTheDeviceOrServerSoTheActionWasNotCompleted()
        turn.status = .committed
        turn.assistantText = text
        currentTurn = turn
        lastTurnAssistantText = text
        lastTurnDecision = .end
        eventsSubject.onNext(.assistantCommitted(turn))
        JLLogManager.logLevel(.WARN, content: "[AIChatCoordinator] 轮次异常收尾，已记录失败说明")
    }

    func interrupt() {
        finishUnfinishedTurn()
        stopTurnWatchdog()
        stopExitWatchdog()
        stopMaxSpeechWatchdog()
        stopASRSilenceTimer()
        stopLocalSpeechSilenceTimer()
        stopFollowUpListeningTimers()
        isFollowUpListening = false
        stopASRFinalizeWatchdog()
        cancelDirectImageRead()
        cancelImagePreparation()
        updatePhase(.ready)
        pendingExit = false
        turnController.cancelActiveTurn()
        turnDisposeBag = DisposeBag()
        toolExecutionDisposable?.dispose()
        toolExecutionDisposable = nil
        activeASR?.cancel()
        activeASR = nil
        activeAudioSource?.interrupt()
        activeAudioSource = nil
        activeTTSSink?.stop()
        activeTTSSink = nil
        isASRTurnStarted = false
        lastPartialASRText = ""
        pendingReopenAfterLocalPlayback = false
        pendingExitAfterLocalPlayback = false
        pendingTransferDataEndAfterLocalPlayback = false
        shouldReopenMic = false
        isDirectImageTurn = false
        isDirectImageResourceHandled = false
        directImageSessionId = nil
        isPhotoToolInFlight = false
        if cloudProcessingInProgress {
            deps.bridge.notifyAction(.cloudProcessing, start: false, result: nil)
            cloudProcessingInProgress = false
        }
        currentInput = []
        emitInterruptedToast()
    }

    /// 「已打断」轻提示：仅在本轮应答确实处理中被丢弃时提示
    ///
    /// 正常结束会话（设备退出、主机收尾）不提示，避免用户看到与操作无关的「已打断」。
    private func emitInterruptedToast() {
        guard !isEndingByCredentialError else { return }
        guard currentTurn?.status == .processing else { return }
        eventsSubject.onNext(.toast(.interrupted))
    }

    func stop() {
        interrupt()
        pendingRecordRequest = nil
        stopRecordRequestWatchdog()
        isChatActive = false
        currentSessionId = nil
        lastDeviceState = nil
        effectiveConfig = nil
        ttsOutputMode = .disabled
        deps.bridge.reset()
        deps.conversationState.reset()
        isEndingByCredentialError = false
        eventsSubject.onNext(.state(.idle))
    }

    private func cleanup() {
        interrupt()
        stopRecordRequestWatchdog()
        isChatActive = false
        currentSessionId = nil
        lastDeviceState = nil
        effectiveConfig = nil
        ttsOutputMode = .disabled
        isEndingByCredentialError = false
        eventsSubject.onNext(.state(.idle))
        // 设备已退出对话模式，此时才允许下发录制命令
        emitPendingRecordRequest()
    }
}
