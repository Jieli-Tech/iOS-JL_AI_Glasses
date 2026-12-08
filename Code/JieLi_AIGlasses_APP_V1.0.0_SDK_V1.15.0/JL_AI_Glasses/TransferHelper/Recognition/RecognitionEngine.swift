//
//  RecognitionEngine.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

// MARK: - 识别状态

enum RecognitionState: Equatable {
    case idle
    case streaming
    case merging
    case persisted
    /// 识别完成但没有任何有效文字（近静音音频）
    case noSpeech
    case failed(String)
}

/// 带会话归属的状态事件：订阅方只处理自己发起的识别会话，避免多任务互相串状态
struct RecognitionEvent: Equatable {
    let sessionId: String
    /// 本次识别对应的录音记录 ID，空表示非录音记录任务
    let recordItemId: String
    let state: RecognitionState
}

// MARK: - 本地录音识别编排引擎

final class RecognitionEngine {

    static let shared = RecognitionEngine()

    // MARK: - RxSwift 输出

    let state = BehaviorRelay<RecognitionState>(value: .idle)
    /// 带会话 ID 的状态流，业务侧按自己的 sessionId 过滤订阅
    let events = PublishRelay<RecognitionEvent>()
    let liveSegments = BehaviorRelay<[RecognitionSegment]>(value: [])
    let progress = BehaviorRelay<Float>(value: 0)
    let error = PublishRelay<String>()

    // MARK: - 内部组件

    private let asrMgr = StreamingASRMgr()
    private let streamer = LocalAudioStreamer()

    private var currentMode: RecognitionMode = .asrOnly
    private var currentSourceLanguage = "zh"
    private var currentTargetLanguage = "en"
    private(set) var sessionId = ""
    /// 当前识别对应的录音记录 ID
    private(set) var currentRecordItemId = ""
    /// 是否有识别任务正在执行（供自动转写队列避让手动任务）
    private(set) var isRecognizing = false
    private var latestASRResult: ASRResult?

    private var eofReached = false
    private var asrFinalReceived = false
    private var finalized = false
    private var finalizeWorkItem: DispatchWorkItem?
    private var mainThreadMonitor: DispatchSourceTimer?

    // 流式启动门控（等待 ASR sessionReady 后再开始推流）
    private var pendingStreamURL: URL?
    private var pendingStreamConfig: StreamingASRConfig?
    private var asrReady = false
    private var streamerStarted = false

    // MARK: - Public

    @discardableResult
    func recognize(
        url: URL,
        mode: RecognitionMode,
        config: StreamingASRConfig = .speakerSeparationPreset,
        sourceLanguage: String = "zh",
        targetLanguage: String = "en",
        recordItemId: String = ""
    ) -> String {
        cancel()
        resetTransient()

        currentMode = mode
        currentSourceLanguage = sourceLanguage
        currentTargetLanguage = targetLanguage
        progress.accept(0)

        let sessionId = UUID().uuidString
        self.sessionId = sessionId
        self.currentRecordItemId = recordItemId
        isRecognizing = true
        emit(.streaming)
        let storedPath = AIRecordDataManager.shared.copyAudioFile(from: url, sessionId: sessionId) ?? url.path
        let session = AIRecordDataManager.shared.createSession(
            sessionId: sessionId,
            mode: mode,
            title: url.lastPathComponent,
            sourceLang: sourceLanguage,
            targetLang: mode.hasTranslation ? targetLanguage : "",
            audioFilePath: storedPath,
            recordItemId: recordItemId
        )
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] 创建会话 \(session.id) mode=\(session.mode)")

        startASR(config: config)

        pendingStreamURL = url
        pendingStreamConfig = config
        maybeStartStreamer()
        return sessionId
    }

    func cancel() {
        finalizeWorkItem?.cancel()
        finalizeWorkItem = nil
        stopMainThreadMonitor()
        asrMgr.cancel()
        streamer.cancel()
        isRecognizing = false
        let sid = sessionId
        let itemId = currentRecordItemId
        sessionId = ""
        currentRecordItemId = ""
        let caller = Thread.callStackSymbols.dropFirst().prefix(6).joined(separator: " <- ")
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] cancel session=\(sid) item=\(itemId) caller=\(caller)")
        emit(.idle, session: sid, recordItemId: itemId)
    }

    func reset() {
        cancel()
        liveSegments.accept([])
        progress.accept(0)
        emit(.idle)
    }

    /// 状态事件同时写入旧 state 流与带会话归属的 events 流
    private func emit(_ newState: RecognitionState, session: String? = nil, recordItemId: String? = nil) {
        state.accept(newState)
        events.accept(RecognitionEvent(
            sessionId: session ?? sessionId,
            recordItemId: recordItemId ?? currentRecordItemId,
            state: newState
        ))
    }

    // MARK: - ASR

    private func startASR(config: StreamingASRConfig) {
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] ASR 配置 language=\(config.language) enableSpeakerInfo=\(config.enableSpeakerInfo) endpoint=\(config.endpoint.rawValue) interval=\(config.sendIntervalMilliseconds)ms")
        asrMgr.start(config: config, onResult: { [weak self] result in
            guard let self = self else { return }
            self.latestASRResult = result
            if result.isFinal {
                self.asrFinalReceived = true
            }
            self.maybeFinalize()
        }, onStateChange: { [weak self] state in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "[Recognition] ASR 状态: \(String(describing: state))")
            switch state {
            case .sessionReady:
                self.asrReady = true
                self.maybeStartStreamer()
            case .error(let message):
                self.fail("ASR: \(message)")
            default:
                break
            }
        })
    }

    // MARK: - 流式启动门控

    private func maybeStartStreamer() {
        guard !streamerStarted else { return }
        guard let url = pendingStreamURL, let config = pendingStreamConfig else { return }
        guard asrReady else { return }

        streamerStarted = true
        startStreamer(url: url, config: config)
    }

    private func startStreamer(url: URL, config: StreamingASRConfig) {
        startMainThreadMonitor()
        let sendInterval = config.paceMode == .fast ? config.sendIntervalMilliseconds : config.chunkMilliseconds
        streamer.start(
            url: url,
            chunkMilliseconds: config.chunkMilliseconds,
            intervalMilliseconds: sendInterval,
            onChunk: { [weak self] pcm in
                guard let self = self else { return }
                self.asrMgr.sendAudio(pcm)
            },
            onFinished: { [weak self] in
                guard let self = self else { return }
                self.eofReached = true
                self.asrMgr.finish()
                self.maybeFinalize()
                self.scheduleHardFinalize(after: 3.0)
            },
            onError: { [weak self] message in
                self?.fail(message)
            }
        )
    }

    // MARK: - Finalize

    private func maybeFinalize() {
        guard !finalized else { return }
        guard eofReached, asrFinalReceived else { return }

        if currentMode.hasTranslation {
            scheduleFinalize(after: 1.0)
        } else {
            scheduleFinalize(after: 0.2)
        }
    }

    private func scheduleHardFinalize(after delay: TimeInterval) {
        finalizeWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performFinalize()
        }
        finalizeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func scheduleFinalize(after delay: TimeInterval) {
        finalizeWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performFinalize()
        }
        finalizeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// 主线程调度延迟探测：后台每秒 ping 主线程，超过 200ms 记录一次
    private func startMainThreadMonitor() {
        stopMainThreadMonitor()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler {
            let start = CFAbsoluteTimeGetCurrent()
            DispatchQueue.main.async {
                let latencyMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
                if latencyMs > 200 {
                    JLLogManager.logLevel(.WARN, content: "[Recognition] 主线程调度延迟 \(String(format: "%.0f", latencyMs))ms")
                }
            }
        }
        timer.resume()
        mainThreadMonitor = timer
    }

    private func stopMainThreadMonitor() {
        mainThreadMonitor?.setEventHandler { }
        mainThreadMonitor?.cancel()
        mainThreadMonitor = nil
    }

    private func performFinalize() {
        guard !finalized else { return }
        finalized = true
        finalizeWorkItem?.cancel()
        finalizeWorkItem = nil
        stopMainThreadMonitor()
        emit(.merging)

        let definiteUtterances = (latestASRResult?.utterances ?? []).filter { $0.definite && !$0.text.isEmpty }
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] 🗣 definite分句 count=\(definiteUtterances.count)")
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] 🗣 ASR文本=\(definiteUtterances.map { $0.text })")
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] 🗣 ASR时间=\(definiteUtterances.map { String($0.startTimeMs) })")
        let userId = DeviceDatabaseManager.shared.currentUserId ?? 0

        if currentMode.hasTranslation, !definiteUtterances.isEmpty {
            // 翻译模式：ASR 转写 → 机器翻译（text_list 与 translation_list 一一对应）
            let texts = definiteUtterances.map { $0.text }
            JLLogManager.logLevel(.DEBUG, content: "[Recognition] 🌐 机器翻译 \(texts.count) 段 \(currentSourceLanguage)→\(currentTargetLanguage)")
            MachineTranslator.shared.translate(
                sourceLanguage: currentSourceLanguage,
                targetLanguage: currentTargetLanguage,
                texts: texts
            ) { [weak self] translations in
                guard let self = self else { return }
                let resolved = translations ?? []
                JLLogManager.logLevel(.DEBUG, content: "[Recognition] 🌐 译文对照=\(resolved.map { $0 })")
                let segments = SegmentMerger.merge(
                    sessionId: self.sessionId,
                    userId: userId,
                    mode: self.currentMode,
                    asrUtterances: definiteUtterances,
                    translations: resolved
                )
                self.persist(segments: segments, userId: userId)
            }
        } else {
            let segments = SegmentMerger.merge(
                sessionId: sessionId,
                userId: userId,
                mode: currentMode,
                asrUtterances: definiteUtterances,
                translations: []
            )
            persist(segments: segments, userId: userId)
        }
    }

    private func persist(segments: [RecognitionSegment], userId: Int64) {
        var finalSegments = segments
        if finalSegments.isEmpty, let text = latestASRResult?.text, !text.isEmpty {
            finalSegments = [
                RecognitionSegment(
                    id: UUID().uuidString,
                    sessionId: sessionId,
                    userId: userId,
                    sortOrder: 0,
                    startMs: 0,
                    endMs: latestASRResult?.audioDurationMs ?? 0,
                    sourceText: text,
                    targetText: "",
                    speaker: "",
                    hasTranslation: false,
                    targetAudio: Data(),
                    isFinal: true
                )
            ]
        }

        if finalSegments.isEmpty {
            // 近静音/无有效语音：视为失败，删除会话与音频，不落库
            AIRecordDataManager.shared.deleteSessions([sessionId])
            liveSegments.accept([])
            progress.accept(0)
            isRecognizing = false
            emit(.noSpeech)
            JLLogManager.logLevel(.WARN, content: "[Recognition] ❌ 未识别到有效文字，删除会话 session=\(sessionId)")
            return
        }

        AIRecordDataManager.shared.insertSegments(sessionId: sessionId, segments: finalSegments)
        let durationMs = latestASRResult?.audioDurationMs ?? finalSegments.last.map { $0.endMs } ?? 0
        AIRecordDataManager.shared.updateSessionDuration(sessionId: sessionId, durationMs: durationMs)

        liveSegments.accept(finalSegments)
        progress.accept(1.0)
        isRecognizing = false
        emit(.persisted)
        JLLogManager.logLevel(.DEBUG, content: "[Recognition] ✅ 完成，分段 \(finalSegments.count) 条")

        // 从数据库重新加载并打印落库记录，进行校验
        AIRecordDataManager.shared.reloadRecognitionSessions()
        if let session = AIRecordDataManager.shared.session(with: sessionId) {
            let stored = session.segments
            JLLogManager.logLevel(.DEBUG, content: "[Recognition] 💾 DB校验 count=\(stored.count)")
            for seg in stored {
                JLLogManager.logLevel(.DEBUG, content: "[Recognition] 💾 [\(seg.sortOrder)] \(seg.startMs)-\(seg.endMs) src=\(seg.sourceText) tgt=\(seg.targetText)")
            }
        }
    }

    private func fail(_ message: String) {
        finalized = true
        finalizeWorkItem?.cancel()
        finalizeWorkItem = nil
        stopMainThreadMonitor()
        asrMgr.cancel()
        streamer.cancel()
        isRecognizing = false
        error.accept(message)
        emit(.failed(message))
        JLLogManager.logLevel(.ERROR, content: "[Recognition] ❌ \(message)")
    }

    // MARK: - Helpers

    private func resetTransient() {
        finalized = false
        eofReached = false
        asrFinalReceived = false
        latestASRResult = nil
        finalizeWorkItem?.cancel()
        finalizeWorkItem = nil
        pendingStreamURL = nil
        pendingStreamConfig = nil
        asrReady = false
        streamerStarted = false
    }
}
