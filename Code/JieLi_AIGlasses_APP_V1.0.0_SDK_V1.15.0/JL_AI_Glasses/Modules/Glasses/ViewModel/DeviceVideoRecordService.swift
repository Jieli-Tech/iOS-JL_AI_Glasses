//
//  DeviceVideoRecordService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper
import RswiftResources

// MARK: - 录制互斥门禁

/// 设备音视频录制互斥门禁
///
/// 设备侧麦克风 / 摄像头资源被录制占用，录音、录像与 AI 对话三者互斥，
/// 统一由此判断，避免各处重复写条件。
enum DeviceRecordGate {

    /// 设备当前是否处于录音或录像中
    static var isDeviceRecording: Bool {
        DeviceAudioRecordService.shared.state.value == .recording
            || DeviceVideoRecordService.shared.state.value == .recording
    }
}

// MARK: - 设备录像服务

/// 设备录像唯一真源
///
/// 统一管理：能力门禁 / 会话 ID 分配 / 状态机 / 设备状态订阅 / 命令下发。
/// 当前录像仅由 AI 对话的 Function Calling 工具触发，无页面状态展示，
/// 但必须持有状态以供 `DeviceRecordGate` 做互斥判断。
final class DeviceVideoRecordService {

    static let shared = DeviceVideoRecordService()

    // MARK: - Output

    /// 录像状态（供互斥门禁与工具结果使用）
    let state = BehaviorRelay<RecordingState>(value: .idle)

    /// 错误提示（供日志 / 后续 UI 使用）
    let lastError = PublishRelay<String>()

    /// 设备能力：是否支持录像功能
    let isSupported = BehaviorRelay<Bool>(value: true)

    // MARK: - 内部状态机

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

    private var currentSessionId: UInt8?
    private var didBindDeviceInit = false

    private let commandResult = PublishRelay<Result<Void, DeviceRecordError>>()

    // MARK: - Init

    private init() {
        bindDeviceInit()
        refreshSupport()
    }

    // MARK: - 对外控制

    /// 开始录像
    ///
    /// - Parameter sessionId: 会话 ID。传 nil 时自增分配；AI 对话发起时复用对话会话 ID。
    func start(sessionId: UInt8?) {
        guard phase == .idle else {
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 忽略重复开始请求，当前阶段非空闲")
            return
        }
        guard isSupported.value else {
            JLLogManager.logLevel(.WARN, content: "[VideoRecord] 设备不支持录像功能")
            lastError.accept(R.string.localizable.videoRecordingIsNotSupportedOnThisDevice())
            emitCommandResult(.failure(.unsupported))
            return
        }
        // 录音同样占用麦克风，两者互斥
        guard DeviceAudioRecordService.shared.state.value != .recording else {
            JLLogManager.logLevel(.WARN, content: "[VideoRecord] 设备正在录音，无法开始录像")
            lastError.accept(R.string.localizable.failedToStartVideoRecordingPleaseTryAgain())
            emitCommandResult(.failure(.busy))
            return
        }

        let sid = sessionId ?? RecordSessionIdAllocator.allocate()
        phase = .starting
        currentSessionId = sid
        JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 请求开始录像 sessionId=\(sid)")

        ensureAVManager { [weak self] av in
            guard let self = self else { return }
            guard let av = av else {
                JLLogManager.logLevel(.ERROR, content: "[VideoRecord] 无可用设备管理器，无法开始录像")
                self.abortStart(.notConnected, message: R.string.localizable.deviceNotConnected())
                return
            }
            av.startVideoRecord(withSessionId: sid, deviceNumber: nil) { [weak self] status, _, data in
                let resultCode = data?.first ?? 0xFF
                DispatchQueue.main.async {
                    self?.handleStartResponse(status: status, resultCode: resultCode, sessionId: sid)
                }
            }
        }
    }

    /// 停止录像
    func stop() {
        guard phase == .recording else {
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 当前非录像中，忽略停止请求")
            return
        }
        guard let sessionId = currentSessionId else { return }

        phase = .stopping
        JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 请求停止录像 sessionId=\(sessionId)")

        ensureAVManager { [weak self] av in
            guard let self = self else { return }
            guard let av = av else {
                self.finishRecording()
                self.emitCommandResult(.success(()))
                return
            }
            av.stopVideoRecord(withSessionId: sessionId, reason: .manual) { [weak self] status, _, _ in
                DispatchQueue.main.async {
                    guard let self = self, self.phase == .stopping else { return }
                    if status == .success {
                        self.finishRecording()
                        self.emitCommandResult(.success(()))
                    } else {
                        // 停止命令失败：回到录像态，等待设备状态推送或用户重试
                        JLLogManager.logLevel(.ERROR, content: "[VideoRecord] 停止录像命令失败 status=\(status.rawValue)")
                        self.phase = .recording
                        self.lastError.accept(R.string.localizable.failedToStopVideoRecordingPleaseTryAgain())
                        self.emitCommandResult(.failure(self.mapStatus(status)))
                    }
                }
            }
        }
    }

    /// 状态复位（设备断开时调用）
    func reset() {
        JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 状态复位")
        currentSessionId = nil
        phase = .idle
        isSupported.accept(true)
    }

    /// 向设备同步一次录像状态
    func syncWithDevice() {
        refreshSupport()
        guard let av = GlassesDeviceInitViewModel.shared.currentAVManager else {
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] AVManager 未就绪，跳过状态同步")
            return
        }
        av.syncVideoRecordStatus { [weak self] status, recordStatus in
            DispatchQueue.main.async {
                guard let self = self, status == .success, let recordStatus = recordStatus else { return }
                JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 同步录像状态 sid=\(recordStatus.sessionId) state=\(recordStatus.state.rawValue)")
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
              let video = config.videoFunc else {
            isSupported.accept(true)
            return
        }
        isSupported.accept(video.supported && video.supportRecord)
    }

    // MARK: - 设备绑定

    private func bindDeviceInit() {
        guard !didBindDeviceInit else { return }
        didBindDeviceInit = true

        let initVM = GlassesDeviceInitViewModel.shared

        // 设备推送的录像状态
        initVM.videoRecordStatus
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] status in
                self?.adoptDeviceStatus(status)
            })
            .disposed(by: disposeBag)

        // 设备主动请求停止录像
        initVM.videoRecordStopRequested
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] status in
                guard let self = self else { return }
                JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 设备请求停止录像 sid=\(status.sessionId) reason=\(status.stopReason.rawValue)")
                guard self.phase != .idle else { return }
                self.finishRecording()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 命令结果

    private func handleStartResponse(status: JL_CMDStatus, resultCode: UInt8, sessionId: UInt8) {
        // 设备可能先推状态再回命令，此时已进入录像态，同样按成功收敛
        guard phase == .starting || phase == .recording, currentSessionId == sessionId else { return }

        guard status == .success else {
            abortStart(mapStatus(status), message: R.string.localizable.failedToStartVideoRecordingPleaseTryAgain())
            return
        }

        switch resultCode {
        case 0x00, 0x03:
            // 0x03 操作进行中：设备已在录像，按幂等处理
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 开始录像成功 sessionId=\(sessionId) result=\(resultCode)")
            if phase != .recording {
                phase = .recording
            }
            emitCommandResult(.success(()))
        case 0x01:
            abortStart(.busy, message: R.string.localizable.failedToStartVideoRecordingPleaseTryAgain())
        case 0x02:
            abortStart(.paramInvalid, message: R.string.localizable.failedToStartVideoRecordingPleaseTryAgain())
        default:
            abortStart(.failed, message: R.string.localizable.failedToStartVideoRecordingPleaseTryAgain())
        }
    }

    private func abortStart(_ error: DeviceRecordError, message: String) {
        JLLogManager.logLevel(.ERROR, content: "[VideoRecord] 开始录像失败 error=\(error)")
        phase = .idle
        currentSessionId = nil
        lastError.accept(message)
        emitCommandResult(.failure(error))
    }

    private func emitCommandResult(_ result: Result<Void, DeviceRecordError>) {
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
        // 会话不匹配的推送直接忽略：上一段录像的迟到状态会把当前会话误收敛
        if let current = currentSessionId, current != status.sessionId {
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 忽略非当前会话的状态推送 push=\(status.sessionId) current=\(current)")
            return
        }

        switch status.state {
        case .recording, .paused:
            guard phase != .stopping else { return }
            if phase != .recording {
                JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 采纳设备录像态 sid=\(status.sessionId)")
                if currentSessionId == nil {
                    // 设备主动开录：采纳设备分配的会话 ID
                    currentSessionId = status.sessionId
                }
                phase = .recording
            }

        case .stopped:
            guard phase != .idle else { return }
            finishRecording()

        @unknown default:
            break
        }
    }

    private func finishRecording() {
        guard phase != .idle else { return }
        JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] 录像结束")
        phase = .idle
        currentSessionId = nil
    }

    // MARK: - 状态发布

    private func publishState() {
        switch phase {
        case .recording:
            state.accept(.recording)
        case .idle, .starting, .stopping:
            state.accept(.idle)
        }
    }

    // MARK: - 设备管理器

    /// 取当前可用的音视频控制管理器，未就绪时补一次设备初始化
    private func ensureAVManager(_ completion: @escaping (JLAVControlManager?) -> Void) {
        if let av = GlassesDeviceInitViewModel.shared.currentAVManager {
            completion(av)
            return
        }
        if let manager = BleManager.shared.assistManager?.mCmdManager {
            JLLogManager.logLevel(.DEBUG, content: "[VideoRecord] AVManager 未就绪，补一次设备初始化")
            GlassesDeviceInitViewModel.shared.rebind(manager)
            completion(GlassesDeviceInitViewModel.shared.currentAVManager)
            return
        }
        completion(nil)
    }
}
