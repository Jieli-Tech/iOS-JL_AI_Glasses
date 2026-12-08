//
//  DeviceAudioRecordService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import UIKit
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper
import RswiftResources

// MARK: - 会话 ID 分配

/// 录音 / 录像会话 ID 分配器
///
/// 录音与录像共用同一个会话 ID 空间，避免两路录制撞号。
/// 取值范围 1~255（跳过 0），用满后回绕到 1。
enum RecordSessionIdAllocator {

    private static var next: UInt8 = 1
    private static let lock = NSLock()

    /// 分配一个会话 ID
    static func allocate() -> UInt8 {
        lock.lock()
        defer { lock.unlock() }
        let id = next
        next = (next == 255) ? 1 : next + 1
        return id
    }
}

// MARK: - 资源信息触发操作

/// 设备资源信息中的触发操作类型
///
/// 设备在拍照 / 录像 / 录音结束后推送资源信息，需按此字段分流，
/// 否则不同业务的资源信息会互相误吞。
enum AVCaptureOperation {
    /// 拍照
    static let photo: UInt8 = 0x01
    /// 录像
    static let videoRecord: UInt8 = 0x13
    /// 录音文件
    static let audioRecord: UInt8 = 0x22
}

// MARK: - 录音命令错误

/// 录音 / 录像命令失败原因
enum DeviceRecordError: Error {
    /// 设备不支持该功能
    case unsupported
    /// 设备未连接
    case notConnected
    /// 设备繁忙
    case busy
    /// 参数不支持
    case paramInvalid
    /// 无回复（超时）
    case timeout
    /// 其他失败
    case failed
}

// MARK: - 录音发起来源 / 停止原因

/// 录音发起来源
enum AudioRecordSource {
    /// 眼镜页手动发起 —— 会话 ID 自增分配
    case manual
    /// AI 对话发起 —— 优先复用对话会话 ID
    case aiChat(sessionId: UInt8?)
}

/// 设备停止录音的原因（供 UI 文案分流）
enum AudioRecordStopCause {
    /// 主动停止
    case manual
    /// 超时停止（达到录制时长上限）
    case timeout
    /// 存储器下线
    case storageOff
    /// IO 异常
    case ioError

    init(reason: JLAVRecordStopReason) {
        switch reason {
        case .timeout:
            self = .timeout
        case .storageOff:
            self = .storageOff
        case .ioError:
            self = .ioError
        default:
            self = .manual
        }
    }
}

// MARK: - 设备录音服务

/// 设备录音（AI 录音）唯一真源
///
/// 统一管理：能力门禁 / 会话 ID 分配 / 状态机 / 计时 / 设备状态订阅 / 命令下发 / 产出同步触发。
///
/// 眼镜页（`GlassesFeatureCardViewModel`）与 AI 对话（`ChatSessionCoordinator`）都只操作本单例，
/// 两条入口天然共享同一份状态，因此眼镜页卡片的录音态与计时会自动跟随 AI 对话的操作联动。
final class DeviceAudioRecordService {

    static let shared = DeviceAudioRecordService()

    // MARK: - Output

    /// 录音状态（供 View 订阅）
    let state = BehaviorRelay<RecordingState>(value: .idle)

    /// 计时显示文本（mm:ss）
    let timerDisplay = BehaviorRelay<String>(value: "00:00")

    /// 本次录音已计时秒数
    let elapsedSeconds = BehaviorRelay<Int>(value: 0)

    /// 当前生效的会话 ID（nil = 无会话）
    let activeSessionId = BehaviorRelay<UInt8?>(value: nil)

    /// 错误提示（供 UI toast / 日志）
    let lastError = PublishRelay<String>()

    /// 设备主动停止时的原因（供 UI 文案分流）
    let lastStopCause = PublishRelay<AudioRecordStopCause>()

    /// 设备能力：是否支持录音文件功能
    let isSupported = BehaviorRelay<Bool>(value: true)

    /// 上一次录音的总时长（秒）
    private(set) var lastRecordedDuration: Int = 0

    // MARK: - 内部状态机

    /// 内部阶段（对外统一映射为 `RecordingState`）
    private enum Phase {
        case idle
        case starting
        case recording
        case stopping
    }

    private var phase: Phase = .idle {
        didSet { publishState() }
    }

    // MARK: - Private

    private let disposeBag = DisposeBag()

    /// 当前会话 ID（对应 start 时下发的值）
    private var currentSessionId: UInt8?

    /// 设备主动停止时带下来的原因，用于后续状态收敛
    private var pendingStopCause: AudioRecordStopCause?

    private var timerDisposable: Disposable?
    private var syncWorkItem: DispatchWorkItem?
    private var didBindDeviceInit = false

    /// 单次命令结果（start / stop 各发一次）
    private let commandResult = PublishRelay<Result<Void, DeviceRecordError>>()

    // MARK: - Init

    private init() {
        bindDeviceInit()
        refreshSupport()
        observeAppLifecycle()
    }

    // MARK: - 对外控制

    /// 开始录音
    ///
    /// - Parameter source: 发起来源。AI 对话发起时复用对话会话 ID，其余场景自增分配。
    func start(source: AudioRecordSource) {
        guard phase == .idle else {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 忽略重复开始请求，当前阶段非空闲")
            return
        }
        guard isSupported.value else {
            JLLogManager.logLevel(.WARN, content: "[AudioRecord] 设备不支持录音文件功能")
            lastError.accept(R.string.localizable.recordingIsNotSupportedOnThisDevice())
            emitCommandResult(.failure(.unsupported))
            return
        }
        // 录像同样占用麦克风，两者互斥
        guard DeviceVideoRecordService.shared.state.value != .recording else {
            JLLogManager.logLevel(.WARN, content: "[AudioRecord] 设备正在录像，无法开始录音")
            lastError.accept(R.string.localizable.failedToStartRecordingPleaseTryAgain())
            emitCommandResult(.failure(.busy))
            return
        }

        let sessionId: UInt8
        switch source {
        case .manual:
            sessionId = RecordSessionIdAllocator.allocate()
        case .aiChat(let sid):
            sessionId = sid ?? RecordSessionIdAllocator.allocate()
        }

        phase = .starting
        currentSessionId = sessionId
        activeSessionId.accept(sessionId)
        JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 请求开始录音 sessionId=\(sessionId)")

        ensureAVManager { [weak self] av in
            guard let self = self else { return }
            guard let av = av else {
                JLLogManager.logLevel(.ERROR, content: "[AudioRecord] 无可用设备管理器，无法开始录音")
                self.abortStart(.notConnected, message: R.string.localizable.deviceNotConnected())
                return
            }
            av.startAudioRecord(withSessionId: sessionId, deviceNumber: nil) { [weak self] status, _, data in
                let resultCode = data?.first ?? 0xFF
                DispatchQueue.main.async {
                    self?.handleStartResponse(status: status, resultCode: resultCode, sessionId: sessionId)
                }
            }
        }
    }

    /// 停止录音
    func stop() {
        guard phase == .recording else {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 当前非录音中，忽略停止请求")
            return
        }
        guard let sessionId = currentSessionId else { return }

        phase = .stopping
        JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 请求停止录音 sessionId=\(sessionId)")

        ensureAVManager { [weak self] av in
            guard let self = self else { return }
            guard let av = av else {
                self.finishRecording(cause: .manual)
                self.emitCommandResult(.success(()))
                return
            }
            av.stopAudioRecord(withSessionId: sessionId, reason: .manual) { [weak self] status, _, _ in
                DispatchQueue.main.async {
                    guard let self = self, self.phase == .stopping else { return }
                    if status == .success {
                        self.finishRecording(cause: .manual)
                        self.emitCommandResult(.success(()))
                    } else {
                        // 停止命令失败：回到录音态，等待设备状态推送或用户重试
                        JLLogManager.logLevel(.ERROR, content: "[AudioRecord] 停止录音命令失败 status=\(status.rawValue)")
                        self.phase = .recording
                        self.lastError.accept(R.string.localizable.failedToStopRecordingPleaseTryAgain())
                        self.emitCommandResult(.failure(self.mapStatus(status)))
                    }
                }
            }
        }
    }

    /// 状态复位（设备断开时调用）
    func reset() {
        JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 状态复位")
        syncWorkItem?.cancel()
        syncWorkItem = nil
        currentSessionId = nil
        pendingStopCause = nil
        activeSessionId.accept(nil)
        lastRecordedDuration = 0
        stopTimer()
        elapsedSeconds.accept(0)
        timerDisplay.accept("00:00")
        phase = .idle
        isSupported.accept(true)
    }

    /// 向设备同步一次录音状态（连接就绪 / 回到前台时调用）
    func syncWithDevice() {
        refreshSupport()
        guard let av = GlassesDeviceInitViewModel.shared.currentAVManager else {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] AVManager 未就绪，跳过状态同步")
            return
        }
        av.syncAudioRecordStatus { [weak self] status, recordStatus in
            DispatchQueue.main.async {
                guard let self = self, status == .success, let recordStatus = recordStatus else { return }
                JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 同步录音状态 sid=\(recordStatus.sessionId) state=\(recordStatus.state.rawValue) dur=\(recordStatus.duration)")
                self.adoptDeviceStatus(recordStatus)
            }
        }
    }

    /// 等待开始结果（供 AI 工具使用）
    func awaitStartResult(timeout: TimeInterval) -> Observable<Result<Void, DeviceRecordError>> {
        if phase == .recording {
            return .just(.success(()))
        }
        return awaitCommandResult(timeout: timeout)
    }

    /// 等待停止结果（供 AI 工具使用）
    func awaitStopResult(timeout: TimeInterval) -> Observable<Result<Void, DeviceRecordError>> {
        if phase == .idle {
            return .just(.success(()))
        }
        return awaitCommandResult(timeout: timeout)
    }

    // MARK: - 能力门禁

    /// 刷新设备能力（配置缺失时放行，由命令回包兜底）
    func refreshSupport() {
        guard let uuid = BleManager.shared.activeDeviceUUID,
              let config = JLDeviceConfig.share().deviceGetAIGlassesConfig(withUUID: uuid),
              let audio = config.audioFunc else {
            isSupported.accept(true)
            return
        }
        isSupported.accept(audio.supportRecordFile)
    }

    // MARK: - 设备绑定

    private func bindDeviceInit() {
        guard !didBindDeviceInit else { return }
        didBindDeviceInit = true

        let initVM = GlassesDeviceInitViewModel.shared

        // 设备推送的录音状态（含时长校准）
        initVM.audioRecordStatus
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] status in
                self?.adoptDeviceStatus(status)
            })
            .disposed(by: disposeBag)

        // 设备主动请求停止录音
        initVM.audioRecordStopRequested
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] status in
                guard let self = self else { return }
                let cause = AudioRecordStopCause(reason: status.stopReason)
                JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 设备请求停止录音 sid=\(status.sessionId) cause=\(cause)")
                self.pendingStopCause = cause
                guard self.phase != .idle else { return }
                self.finishRecording(cause: cause)
            })
            .disposed(by: disposeBag)

        // 录音文件产出：设备推送资源信息时触发目录同步
        initVM.resourceInfo
            .filter { $0.operation == AVCaptureOperation.audioRecord }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { _ in
                JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 收到录音资源信息，触发同步")
                DeviceAudioRecordService.scheduleRecordFileSync(reason: "resourceInfo", delay: 0.5)
            })
            .disposed(by: disposeBag)
    }

    private func observeAppLifecycle() {
        NotificationCenter.default
            .rx.notification(UIApplication.willEnterForegroundNotification)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.syncWithDevice()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 命令结果

    private func handleStartResponse(status: JL_CMDStatus, resultCode: UInt8, sessionId: UInt8) {
        // 设备可能先推状态再回命令，此时已进入录音态，同样按成功收敛
        guard phase == .starting || phase == .recording, currentSessionId == sessionId else { return }

        guard status == .success else {
            abortStart(mapStatus(status), message: R.string.localizable.failedToStartRecordingPleaseTryAgain())
            return
        }

        switch resultCode {
        case 0x00, 0x03:
            // 0x03 操作进行中：设备已在录音，按幂等处理
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 开始录音成功 sessionId=\(sessionId) result=\(resultCode)")
            if phase != .recording {
                phase = .recording
                startTimer()
            }
            emitCommandResult(.success(()))
        case 0x01:
            abortStart(.busy, message: R.string.localizable.failedToStartRecordingPleaseTryAgain())
        case 0x02:
            abortStart(.paramInvalid, message: R.string.localizable.failedToStartRecordingPleaseTryAgain())
        default:
            abortStart(.failed, message: R.string.localizable.failedToStartRecordingPleaseTryAgain())
        }
    }

    private func abortStart(_ error: DeviceRecordError, message: String) {
        JLLogManager.logLevel(.ERROR, content: "[AudioRecord] 开始录音失败 error=\(error)")
        phase = .idle
        currentSessionId = nil
        activeSessionId.accept(nil)
        lastError.accept(message)
        emitCommandResult(.failure(error))
    }

    private func emitCommandResult(_ result: Result<Void, DeviceRecordError>) {
        // 异步发出，保证同一次调用内后订阅的等待方也能收到
        DispatchQueue.main.async { [weak self] in
            self?.commandResult.accept(result)
        }
    }

    private func awaitCommandResult(timeout: TimeInterval) -> Observable<Result<Void, DeviceRecordError>> {
        commandResult
            .take(1)
            .timeout(.milliseconds(Int(timeout * 1000)), scheduler: MainScheduler.instance)
            .catch { _ in Observable.just(Result<Void, DeviceRecordError>.failure(.timeout)) }
    }

    private func mapStatus(_ status: JL_CMDStatus) -> DeviceRecordError {
        switch status {
        case .noResponse:
            return .timeout
        case .busy:
            return .busy
        case .paramErr:
            return .paramInvalid
        default:
            return .failed
        }
    }

    // MARK: - 设备状态采纳

    private func adoptDeviceStatus(_ status: JLAVRecordStatus) {
        // 会话不匹配的推送直接忽略：上一段录制的迟到状态会把当前会话误收敛
        if let current = currentSessionId, current != status.sessionId {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 忽略非当前会话的状态推送 push=\(status.sessionId) current=\(current)")
            return
        }

        switch status.state {
        case .recording:
            // 停止流程中忽略设备回推的录音中状态（时序竞争）
            guard phase != .stopping else { return }
            if phase != .recording {
                JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 采纳设备录音态 sid=\(status.sessionId)")
                if currentSessionId == nil {
                    // 设备主动开录：采纳设备分配的会话 ID
                    currentSessionId = status.sessionId
                    activeSessionId.accept(status.sessionId)
                }
                phase = .recording
                startTimer()
            }
            applyDeviceDuration(status.duration)

        case .stopped:
            guard phase != .idle else { return }
            finishRecording(cause: pendingStopCause ?? .manual)

        case .paused:
            // 录音无暂停态，忽略
            break

        @unknown default:
            break
        }
    }

    private func finishRecording(cause: AudioRecordStopCause) {
        guard phase != .idle else { return }
        let hadSession = currentSessionId != nil
        lastRecordedDuration = elapsedSeconds.value
        JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 录音结束 cause=\(cause) 时长=\(lastRecordedDuration)s")

        phase = .idle
        currentSessionId = nil
        pendingStopCause = nil
        activeSessionId.accept(nil)
        stopTimer()
        elapsedSeconds.accept(0)
        timerDisplay.accept("00:00")
        lastStopCause.accept(cause)

        if hadSession {
            Self.scheduleRecordFileSync(reason: "stop", delay: 1.5)
        }
    }

    // MARK: - 计时

    private func publishState() {
        switch phase {
        case .recording:
            state.accept(.recording)
        case .idle, .starting, .stopping:
            state.accept(.idle)
        }
    }

    private func startTimer() {
        stopTimer()
        elapsedSeconds.accept(0)
        timerDisplay.accept("00:00")
        timerDisposable = Observable<Int>
            .interval(.seconds(1), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self else { return }
                self.setElapsed(self.elapsedSeconds.value + 1)
            })
    }

    private func stopTimer() {
        timerDisposable?.dispose()
        timerDisposable = nil
    }

    private func setElapsed(_ seconds: Int) {
        let safe = max(0, seconds)
        elapsedSeconds.accept(safe)
        timerDisplay.accept(String(format: "%02d:%02d", safe / 60, safe % 60))
    }

    /// 用设备上报的时长校准本地计时
    ///
    /// 设备会间隔推送时长用于校准，但存在网络/解析延迟：
    /// - 落后本地超过 2 秒视为过期数据，忽略（防回退）
    /// - 偏差在 2 秒内视为抖动，忽略
    private func applyDeviceDuration(_ duration: UInt32) {
        guard phase == .recording else { return }
        let deviceSeconds = Int(duration)
        let local = elapsedSeconds.value
        if deviceSeconds < local && local - deviceSeconds > 2 { return }
        guard abs(deviceSeconds - local) > 2 else { return }
        JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 计时校准 local=\(local) device=\(deviceSeconds)")
        setElapsed(deviceSeconds)
    }

    // MARK: - 产出同步

    /// 触发录音文件目录同步（去重：新的请求会取消上一个待执行任务）
    private static func scheduleRecordFileSync(reason: String, delay: TimeInterval) {
        shared.syncWorkItem?.cancel()
        let item = DispatchWorkItem {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] 触发录音文件同步 reason=\(reason)")
            AIRecordDeviceFileSyncViewModel.shared.autoSyncAndDownload()
        }
        shared.syncWorkItem = item
        // 设备写完文件系统、释放文件句柄需要时间，延迟触发避免浏览到半成品
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: - 设备管理器

    /// 取当前可用的音视频控制管理器，未就绪时补一次设备初始化
    private func ensureAVManager(_ completion: @escaping (JLAVControlManager?) -> Void) {
        if let av = GlassesDeviceInitViewModel.shared.currentAVManager {
            completion(av)
            return
        }
        if let manager = BleManager.shared.assistManager?.mCmdManager {
            JLLogManager.logLevel(.DEBUG, content: "[AudioRecord] AVManager 未就绪，补一次设备初始化")
            GlassesDeviceInitViewModel.shared.rebind(manager)
            completion(GlassesDeviceInitViewModel.shared.currentAVManager)
            return
        }
        completion(nil)
    }
}
