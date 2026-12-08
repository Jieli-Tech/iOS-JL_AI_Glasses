//
//  GlassesFeatureCardViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import RswiftResources
import JL_BLEKit
import JLLogHelper

/// 眼镜功能卡片 ViewModel
/// 管理录音卡片独立状态 + CollectionView 功能卡片数据源 + 全局功能互斥
///
/// 录音的会话管理、命令下发、计时、设备状态订阅统一由 `DeviceAudioRecordService` 负责，
/// 本类只做转发，因此 AI 对话触发的录音会与眼镜页卡片自动联动。
final class GlassesFeatureCardViewModel {

    // MARK: - 录音状态

    /// 录音卡片状态
    let recordingState = BehaviorRelay<RecordingState>(value: .idle)

    /// 录音计时器显示文本 (mm:ss 格式)
    let timerDisplay = BehaviorRelay<String>(value: "00:00")

    /// 设备是否支持录音文件功能
    let isRecordSupported = BehaviorRelay<Bool>(value: true)

    /// 录音完成时长（秒）
    var recordedDuration: Int {
        DeviceAudioRecordService.shared.lastRecordedDuration
    }

    // MARK: - 功能卡片数据源 (CollectionView)

    /// 功能卡片列表
    let featureCardItems = BehaviorRelay<[FeatureCardItem]>(value: [])

    // MARK: - 全局互斥

    /// 当前活跃功能（nil = 无功能活跃）
    let activeFunction = BehaviorRelay<ActiveFunction?>(value: nil)

    // MARK: - 设备状态 (USB / WiFi)

    /// USB 是否连接
    let isUSBConnected = BehaviorRelay<Bool>(value: false)

    /// WiFi 名称（空字符串表示未连接或不可用）
    let wifiName = BehaviorRelay<String>(value: "")

    // MARK: - DisposeBag

    private let disposeBag = DisposeBag()

    /// 是否已绑定设备单例（防止重复订阅）
    private var didBindInitVM = false

    // MARK: - 初始化

    init() {
        setupDefaultCards()
        bindRecordingService()
    }

    // MARK: - 默认卡片配置

    private func setupDefaultCards() {
        let cards: [FeatureCardItem] = [
            FeatureCardItem(
                cardType: .camera,
                title: R.string.localizable.camera(),
                icon: R.image.glasses_icon_camera,
                sortOrder: 0
            ),
            FeatureCardItem(
                cardType: .translate,
                title: R.string.localizable.translate(),
                icon: R.image.glasses_icon_translate,
                sortOrder: 1
            ),
            FeatureCardItem(
                cardType: .schedule,
                title: R.string.localizable.schedule(),
                icon: R.image.glasses_icon_schedule,
                sortOrder: 2
            )
        ]
        featureCardItems.accept(cards)
    }

    // MARK: - 录音服务联动

    /// 订阅录音服务的状态、计时与能力位
    private func bindRecordingService() {
        let service = DeviceAudioRecordService.shared

        service.state
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                guard let self = self else { return }
                self.recordingState.accept(state)
                if state == .recording {
                    self.activeFunction.accept(.recording)
                } else if self.activeFunction.value == .recording {
                    self.activeFunction.accept(nil)
                }
            })
            .disposed(by: disposeBag)

        service.timerDisplay
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .bind(to: timerDisplay)
            .disposed(by: disposeBag)

        service.isSupported
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .bind(to: isRecordSupported)
            .disposed(by: disposeBag)
    }

    // MARK: - 设备初始化绑定

    /// 绑定设备初始化 ViewModel（单例）
    ///
    /// 只需调用一次 —— 内部订阅单例的 Observable，后续设备 rebind 时自动接收新数据。
    /// 录音状态与计时由 `DeviceAudioRecordService` 负责，此处仅保留配置读取的日志。
    ///
    /// - Parameter initVM: 设备初始化 ViewModel 单例（`GlassesDeviceInitViewModel.shared`）
    func bindDeviceInit(_ initVM: GlassesDeviceInitViewModel = .shared) {
        guard !didBindInitVM else {
            JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 已绑定设备单例，跳过重复订阅")
            return
        }
        didBindInitVM = true
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 首次绑定设备单例，建立订阅")

        // 订阅录音配置（用于后续时长限制等）
        initVM.audioRecordConfig
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { config in
                if let cfg = config {
                    JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 录音配置 min=\(cfg.minDuration) max=\(cfg.maxDuration)")
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 录音操作方法

    /// 开始录音（交由录音服务统一下发命令）
    func startRecording() {
        DeviceAudioRecordService.shared.start(source: .manual)
    }

    /// 停止录音（交由录音服务统一下发命令）
    func stopRecording() {
        DeviceAudioRecordService.shared.stop()
    }

    /// 暂停录音（协议录音无暂停态，仅保留 UI 兼容）
    func pauseRecording() {
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 录音不支持暂停")
    }

    /// 恢复录音（协议录音无暂停态，仅保留 UI 兼容）
    func resumeRecording() {
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 录音不支持恢复")
    }

    /// 重置录音状态
    func resetRecording() {
        DeviceAudioRecordService.shared.reset()
    }

    // MARK: - CollectionView 操作方法

    /// 激活指定功能卡片
    func activateFeature(_ cardType: CardType) {
        switch cardType {
        case .camera:
            activeFunction.accept(.camera)
            JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 相机功能激活")
        case .voiceAssistant, .gesture, .translate, .schedule, .stepCount:
            break
        }
    }

    /// 取消所有功能激活
    func deactivateAll() {
        activeFunction.accept(nil)
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 所有功能已取消激活")
    }

    // MARK: - 卡片数据管理

    /// 添加功能卡片
    func addFeatureCard(_ card: FeatureCardItem) {
        var items = featureCardItems.value
        // 避免重复添加同类型卡片
        guard !items.contains(where: { $0.cardType == card.cardType }) else {
            JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 卡片类型 \(card.cardType) 已存在，跳过")
            return
        }
        items.append(card)
        items.sort { $0.sortOrder < $1.sortOrder }
        featureCardItems.accept(items)
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 添加卡片: \(card.cardType)")
    }

    /// 移除功能卡片
    func removeFeatureCard(at index: Int) {
        var items = featureCardItems.value
        guard index < items.count else { return }
        let removed = items.remove(at: index)
        featureCardItems.accept(items)
        JLLogManager.logLevel(.DEBUG, content: "[FunctionCardVM] 移除卡片: \(removed.cardType)")
    }

    // MARK: - 设备状态刷新

    /// 刷新设备状态（USB、WiFi 等）
    func refreshDeviceStatus() {
        if let cardInfo = BleManager.shared.deviceModel?.cardInfo {
            isUSBConnected.accept(cardInfo.usbOnline)
        } else {
            isUSBConnected.accept(false)
        }
        // WiFi 名称：后续从设备协议获取，暂用空字符串
        wifiName.accept("")
    }
}
