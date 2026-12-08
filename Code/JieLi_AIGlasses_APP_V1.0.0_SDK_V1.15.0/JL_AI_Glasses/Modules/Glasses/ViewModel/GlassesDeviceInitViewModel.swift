//
//  GlassesDeviceInitViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/22.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper

/// 设备初始化信息 ViewModel
///
/// **单例模式** —— 全局唯一实例。
/// 设备连接时调用 `rebind(_:)` 重新初始化内部状态（AVManager + 配置拉取）。
/// 设备断开时调用 `cleanup()` 重置。
///
/// 订阅者（如 GlassesFeatureCardViewModel）只需在首次绑定时调用
/// `bindDeviceInit()` 建立订阅关系；后续设备变更通过单例的同一个
/// PublishRelay/BehaviorRelay 自动接收新数据，无需重新订阅。
///
/// ## rebind 流程
/// 1. 解除旧的 JLAVControlManager 订阅
/// 2. 绑定新的 JL_ManagerM → 取共享 JLAVControlManager 实例
/// 2. 拉取录音配置 → `audioRecordConfig`
/// 3. 拉取录像配置 → `videoRecordConfig`
/// 4. 成为 JLAVControlProtocol 代理 → 接收后续状态变化
///
/// ## 使用
/// ```swift
/// // 设备连接时
/// GlassesDeviceInitViewModel.shared.rebind(manager)
/// // 设备断开时
/// GlassesDeviceInitViewModel.shared.cleanup()
/// ```
final class GlassesDeviceInitViewModel: NSObject {

    static let shared = GlassesDeviceInitViewModel()

    // MARK: - Output

    /// 录音配置（设备返回后填充）
    let audioRecordConfig = BehaviorRelay<JLAVAudioRecordConfig?>(value: nil)

    /// 录像配置（设备返回后填充）
    let videoRecordConfig = BehaviorRelay<JLAVVideoRecordConfig?>(value: nil)

    /// 录音状态（设备主动推送）
    let audioRecordStatus = PublishRelay<JLAVRecordStatus>()

    /// 录像状态（设备主动推送）
    let videoRecordStatus = PublishRelay<JLAVRecordStatus>()

    /// 设备主动请求停止录音（超时 / 存储器下线 / IO 异常）
    let audioRecordStopRequested = PublishRelay<JLAVRecordStatus>()

    /// 设备主动请求停止录像（超时 / 存储器下线 / IO 异常）
    let videoRecordStopRequested = PublishRelay<JLAVRecordStatus>()

    /// 设备资源信息（拍照/录像完成后设备推送）
    let resourceInfo = PublishRelay<JLAVCaptureModel>()

    /// 初始化是否完成
    let isReady = BehaviorRelay<Bool>(value: false)

    /// 最后一次错误（nil = 无错误）
    let lastError = BehaviorRelay<String?>(value: nil)

    // MARK: - Private

    private var avManager: JLAVControlManager?
    private let disposeBag = DisposeBag()

    /// 待拉取的配置计数器：audio + video = 2
    private var pendingConfigCount = 2
    private let configLock = NSLock()

    // MARK: - Init

    private override init() {
        super.init()
    }

    // MARK: - Rebind Device

    /// 重新绑定设备管理器并启动初始化流程
    ///
    /// 每次当前 BLE 设备变更时调用，内部会：
    /// 1. 解除旧的 AVManager 订阅
    /// 2. 取共享 JLAVControlManager 实例并重新拉取配置
    ///
    /// 应在收到 `BleManager.shared.deviceInfoReadyObservable` 事件后调用。
    ///
    /// - Parameter manager: 设备管理器（来自 BleManager.shared.assistManager?.mCmdManager）
    func rebind(_ manager: JL_ManagerM) {
        // 先清理旧状态
        cleanup()

        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 开始绑定设备并拉取配置...")

        // 取共享的音视频控制管理器，多页面共用同一实例
        let av = JLAVControlManager.sharedManager(withManager: manager)
        av.addDelegate(self)
        self.avManager = av

        // 设备就绪后同步系统时间，录音文件时间戳依赖设备 RTC
        syncDeviceTime(manager)

        // 重置计数器
        pendingConfigCount = 2
        isReady.accept(false)
        lastError.accept(nil)

        // 1. 获取录音配置
        av.getAudioRecordConfig { [weak self] status, _, data in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if status == .success, let data = data {
                    let config = JLAVAudioRecordConfig.parse(fromLTVData: data)
                    self.audioRecordConfig.accept(config)
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 获取录音配置成功 min=\(config?.minDuration ?? 0) max=\(config?.maxDuration ?? 0)")
                    self.configCountdown()
                } else {
                    // 设备可能不支持录音功能，仍视为就绪但 config 为 nil
                    JLLogManager.logLevel(.WARN, content: "[DeviceInitVM] 获取录音配置失败或无录音功能")
                    self.audioRecordConfig.accept(nil)
                    self.configCountdown()
                }
            }
        }

        // 2. 获取录像配置
        av.getVideoRecordConfig { [weak self] status, _, data in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if status == .success, let data = data {
                    let config = JLAVVideoRecordConfig.parse(fromLTVData: data)
                    self.videoRecordConfig.accept(config)
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 获取录像配置成功")
                    self.configCountdown()
                } else {
                    JLLogManager.logLevel(.WARN, content: "[DeviceInitVM] 获取录像配置失败或无录像功能")
                    self.videoRecordConfig.accept(nil)
                    self.configCountdown()
                }
            }
        }
    }

    /// 配置拉取倒计时，全部完成后标记就绪
    private func configCountdown() {
        configLock.lock()
        pendingConfigCount -= 1
        let remaining = pendingConfigCount
        configLock.unlock()

        if remaining <= 0 {
            isReady.accept(true)
            JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 设备初始化完成，配置已就绪")
        }
    }

    /// 同步当前系统时间到设备
    private func syncDeviceTime(_ manager: JL_ManagerM) {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: Date()
        )
        guard let year = components.year,
              let month = components.month,
              let day = components.day,
              let hour = components.hour,
              let minute = components.minute,
              let second = components.second else {
            return
        }
        manager.mSystemTime.cmdSetSystemYear(
            UInt16(year),
            month: UInt8(month),
            day: UInt8(day),
            hour: UInt8(hour),
            minute: UInt8(minute),
            second: UInt8(second)
        )
        let timeText = String(format: "%04d-%02d-%02d %02d:%02d:%02d", year, month, day, hour, minute, second)
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 同步设备时间 \(timeText)")
    }

    // MARK: - Public Accessors

    /// 当前 A/V 控制管理器（供录音/录像功能调用）
    var currentAVManager: JLAVControlManager? {
        return avManager
    }

    // MARK: - Cleanup

    /// 断开设备时重置内部状态（不销毁单例）
    func cleanup() {
        avManager?.removeDelegate(self)
        avManager = nil
        isReady.accept(false)
        lastError.accept(nil)
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 清理完成")
    }
}

// MARK: - JLAVControlProtocol

extension GlassesDeviceInitViewModel: JLAVControlProtocol {

    func avControlManager(_ mgr: JLAVControlManager, didReceiveResourceInfo model: JLAVCaptureModel) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 收到资源信息: type=\(model.fileType) path=\(String(describing: model.filePath))")
        resourceInfo.accept(model)
    }

    func avControlManager(_ mgr: JLAVControlManager, didReceiveCaptureRequestFromDevice opSN: UInt8, sessionId: UInt8) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 设备主动请求拍照 opSN=\(opSN) sessionId=\(sessionId)")
    }

    func avControlManager(_ mgr: JLAVControlManager, videoRecordStatusChanged status: JLAVRecordStatus) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 录像状态变化: state=\(status.state) duration=\(status.duration)")
        videoRecordStatus.accept(status)
    }

    func avControlManager(_ mgr: JLAVControlManager, audioRecordStatusChanged status: JLAVRecordStatus) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 录音状态变化: state=\(status.state) duration=\(status.duration)")
        audioRecordStatus.accept(status)
    }

    func avControlManager(_ mgr: JLAVControlManager, didReceiveAudioRecordStopRequest sessionId: UInt8, reason: JLAVRecordStopReason) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 设备请求停止录音: sessionId=\(sessionId) reason=\(reason.rawValue)")
        let status = JLAVRecordStatus()
        status.sessionId = sessionId
        status.state = .stopped
        status.stopReason = reason
        audioRecordStopRequested.accept(status)
    }

    func avControlManager(_ mgr: JLAVControlManager, didReceiveVideoRecordStopRequest sessionId: UInt8, reason: JLAVRecordStopReason) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceInitVM] 设备请求停止录像: sessionId=\(sessionId) reason=\(reason.rawValue)")
        let status = JLAVRecordStatus()
        status.sessionId = sessionId
        status.state = .stopped
        status.stopReason = reason
        videoRecordStopRequested.accept(status)
    }
}
