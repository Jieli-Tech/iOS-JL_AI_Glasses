//
//  GlassesViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import UIKit
import JL_BLEKit

class GlassesViewController: BaseViewController {

    private let bgImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.image = R.image.menu_img_bg()
        return imgv
    }()
    private let noneView = GlassesNoneView()
    private let infoView = GlassesInfoView()
    private var scanView: ScanAndPairView?
    private let scanVM = ScanDevicesVM()

    /// infoView 的外层滚动视图（内容超出屏幕时可滚动）
    private lazy var infoScrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = true
        sv.showsHorizontalScrollIndicator = false
        sv.alwaysBounceVertical = true
        sv.contentInsetAdjustmentBehavior = .never
        return sv
    }()

    private let isConnectedRelay = BehaviorRelay<Bool>(value: false)
    /// 标记是否有历史设备记录，用于控制断开连接后的视图显示
    private let hasDeviceHistoryRelay = BehaviorRelay<Bool>(value: false)
    /// 避免页面重复出现时重复注册连接状态监听
    private var hasBoundConnectionState = false

    override func initUI() {
        super.initUI()
        view.addSubview(bgImgv)
        navigationView.isHidden = true
        view.addSubview(noneView)
        // infoView 外层加 scrollView，内容超出时可滚动
        infoScrollView.addSubview(infoView)
        view.addSubview(infoScrollView)
        stepUILayout()
        // 数据加载延迟到 viewWillAppear 中执行
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 页面即将出现时加载数据和绑定状态
        checkInitialState()
        if !hasBoundConnectionState {
            bindConnectionState()
            hasBoundConnectionState = true
        }
        // 从子页面（如相机设置）返回时清除功能互斥状态
        infoView.deactivateAllFeatures()
    }

    /// 检查初始状态
    /// 如果有数据库历史记录但未连接，直接显示 infoView（未连接状态）
    private func checkInitialState() {
        // 检查是否有已连接设备
        if !BleManager.shared.connectedDevices.isEmpty {
            isConnectedRelay.accept(true)
            hasDeviceHistoryRelay.accept(true)
            updateDeviceDisplayState()
            return
        }

        // 检查数据库中是否有历史记录
        let allDevices = DeviceDatabaseManager.shared.queryAll()
        if let lastDevice = allDevices.first {
            // 有历史记录，显示 infoView（未连接状态），不显示 noneView
            JLLogManager.logLevel(.DEBUG, content: "[checkInitialState] 数据库有历史记录，显示未连接状态: \(lastDevice.mItem)")
            hasDeviceHistoryRelay.accept(true)
            infoView.setDeviceSelectorTitle(lastDevice.mItem)
            updateDeviceDisplayState()
        } else {
            // 无历史记录，显示 noneView
            JLLogManager.logLevel(.DEBUG, content: "[checkInitialState] 数据库无历史记录，显示 noneView")
            hasDeviceHistoryRelay.accept(false)
            updateDeviceDisplayState()
        }
    }

    /// 解除配对 / 恢复出厂后强制刷新设备显示状态
    ///
    /// 不依赖 `viewWillAppear` 的时序：返回主页时导航动画尚未结束、连接状态可能仍在变化，
    /// 由 UnpairCoordinator 在收尾流程里显式调用。
    func refreshAfterUnpair() {
        JLLogManager.logLevel(.DEBUG, content: "[GlassesVC] 解除配对后刷新设备显示状态")
        checkInitialState()
    }

    private func stepUILayout() {
        bgImgv.snp.makeConstraints { make in
            make.left.right.top.equalToSuperview()
        }
        noneView.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.left.right.equalToSuperview()
        }// scrollView 填满安全区域
        infoScrollView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }
        // infoView 内嵌于 scrollView 的 contentLayoutGuide，高度由 UIStackView 自适应
        infoView.snp.makeConstraints { make in
            make.edges.equalTo(infoScrollView.contentLayoutGuide)
            make.width.equalTo(infoScrollView.frameLayoutGuide)
        }
    }

    private func bindConnectionState() {
        // 连接状态或设备历史任一变化时，重新计算页面显示状态
        Observable.combineLatest(isConnectedRelay, hasDeviceHistoryRelay)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _, _ in
                self?.updateDeviceDisplayState()
            })
            .disposed(by: disposeBag)

        // 监听 BLE 连接状态变化
        BleManager.shared.connectionStateObservable
            .subscribe(onNext: { [weak self] event in
                JLLogManager.logLevel(.DEBUG, content: "GlassesViewController 收到连接状态变化: UUID=\(event.uuid), status=\(event.status)")
                switch event.status {
                case .paired:
                    JLLogManager.logLevel(.DEBUG, content: "设备配对成功，更新UI: \(event.uuid)")
                    self?.hasDeviceHistoryRelay.accept(true)
                    self?.isConnectedRelay.accept(true)
                    // 根据 UUID 查找设备名称
                    if let entity = BleManager.shared.connectedDevices.first(where: { $0.mUUID == event.uuid }) {
                        let displayName = BleManager.displayName(for: entity)
                        JLLogManager.logLevel(.DEBUG, content: "设置设备选择器标题(配对成功): \(displayName)")
                        self?.infoView.setDeviceSelectorTitle(displayName)
                    } else {
                        JLLogManager.logLevel(.DEBUG, content: "未找到配对设备: \(event.uuid)，已连接设备数: \(BleManager.shared.connectedDevices.count)")
                    }
                    // 更新连接状态，刷新 AudioEffectView 和 VolumeSetView
                    self?.infoView.updateConnectionState(isConnected: true)
                case .disconnectOk:
                    JLLogManager.logLevel(.DEBUG, content: "设备断开连接: \(event.uuid)，剩余设备数: \(BleManager.shared.connectedDevices.count)")
                    if BleManager.shared.connectedDevices.isEmpty {
                        self?.isConnectedRelay.accept(false)
                        // 断开连接后，显示最后一次连接的设备信息
                        self?.showLastConnectedDeviceInfo()
                    }
                case .connectFail:
                    JLLogManager.logLevel(.DEBUG, content: "设备连接失败: \(event.uuid)")
                    if BleManager.shared.connectedDevices.isEmpty {
                        self?.isConnectedRelay.accept(false)
                    }
                case .bleOFF:
                    // 蓝牙被关闭/权限被收回：iOS 不会回调断开，这里按未连接刷新
                    JLLogManager.logLevel(.DEBUG, content: "蓝牙不可用，刷新连接状态: \(event.uuid)")
                    self?.isConnectedRelay.accept(false)
                    self?.showLastConnectedDeviceInfo()
                default:
                    JLLogManager.logLevel(.DEBUG, content: "其他连接状态: \(event.status)")
                    break
                }
            })
            .disposed(by: disposeBag)

        // 检查初始连接状态（处理已连接设备的情况）
        if !BleManager.shared.connectedDevices.isEmpty,
           let entity = BleManager.shared.connectedDevices.first {
            isConnectedRelay.accept(true)
            let displayName = BleManager.displayName(for: entity)
            infoView.setDeviceSelectorTitle(displayName)
        }
        // 注意：未连接状态的初始显示已在 checkInitialState() 中处理
    }

    private func observeCurrentUserChange() {
        NotificationCenter.default.rx
            .notification(DeviceDatabaseManager.currentUserDidChange)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.handleCurrentUserChange()
            })
            .disposed(by: disposeBag)
    }

    private func handleCurrentUserChange() {
        let userId = DeviceDatabaseManager.shared.currentUserId ?? 0
        JLLogManager.logLevel(.DEBUG, content: "[GlassesViewController] 当前用户已切换: userId=\(userId)")

        BleManager.shared.stopAutoConnect()
        checkInitialState()
        infoView.refreshDeviceList()

        guard userId > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            BleManager.shared.startAutoConnect()
        }
    }

    /// 显示最后一次连接的设备信息（未连接状态）
    /// 从数据库查询最后连接的设备
    private func showLastConnectedDeviceInfo() {
        let allDevices = DeviceDatabaseManager.shared.queryAll()
        if let lastDevice = allDevices.first {
            JLLogManager.logLevel(.DEBUG, content: "[showLastConnectedDeviceInfo] 显示数据库中最后连接设备: \(lastDevice.mItem)")
            hasDeviceHistoryRelay.accept(true)
            infoView.setDeviceSelectorTitle(lastDevice.mItem)
        } else {
            JLLogManager.logLevel(.DEBUG, content: "[showLastConnectedDeviceInfo] 数据库中无设备记录")
            hasDeviceHistoryRelay.accept(false)
        }
        updateDeviceDisplayState()
    }

    /// 根据连接状态与设备历史统一更新页面显示
    private func updateDeviceDisplayState() {
        let isConnected = isConnectedRelay.value
        let hasDeviceHistory = hasDeviceHistoryRelay.value
        let shouldShowInfo = isConnected || hasDeviceHistory

        noneView.isHidden = shouldShowInfo
        infoView.isHidden = !shouldShowInfo
        infoScrollView.isHidden = !shouldShowInfo

        if isConnected {
            infoView.refreshDeviceInfo()
        }
        infoView.updateConnectionState(isConnected: isConnected)
    }

    override func initData() {
        super.initData()
        observeCurrentUserChange()
        noneView.setPairButtonAction {
            self.showScanView()
        }
        infoView.onDeviceSwitchRequested = { [weak self] entity in
            self?.switchToDevice(entity)
        }
        infoView.onAddDeviceRequested = { [weak self] in
            self?.showScanView()
        }
        infoView.onDeviceUnpaired = { [weak self] in
            let connectedDevices = BleManager.shared.connectedDevices
            JLLogManager.logLevel(.DEBUG, content: "解除绑定回调触发，当前已连接设备数: \(connectedDevices.count)")
            // 检查是否还有其他已连接设备
            if let remainingDevice = connectedDevices.first {
                // 还有其他设备连接，更新UI显示剩余设备
                let displayName = BleManager.displayName(for: remainingDevice)
                JLLogManager.logLevel(.DEBUG, content: "解除绑定后切换到剩余设备: \(displayName), UUID: \(remainingDevice.mUUID)")
                self?.infoView.setDeviceSelectorTitle(displayName)
                self?.infoView.refreshDeviceInfo()
            } else {
                // 没有剩余设备，检查数据库是否还有其他历史记录
                let allDevices = DeviceDatabaseManager.shared.queryAll()
                if let lastDevice = allDevices.first {
                    // 数据库还有其他历史记录，保持 infoView 显示
                    JLLogManager.logLevel(.DEBUG, content: "解除绑定后无连接设备，但数据库有历史记录: \(lastDevice.mItem)")
                    self?.hasDeviceHistoryRelay.accept(true)
                    self?.isConnectedRelay.accept(false)
                    self?.infoView.setDeviceSelectorTitle(lastDevice.mItem)
                    self?.updateDeviceDisplayState()
                } else {
                    // 数据库也无记录，切换到 noneView
                    JLLogManager.logLevel(.DEBUG, content: "解除绑定后无剩余设备且无历史记录，重置UI状态")
                    self?.hasDeviceHistoryRelay.accept(false)
                    self?.isConnectedRelay.accept(false)
                    self?.updateDeviceDisplayState()
                }
            }
        }
        infoView.onAudioEffectSettingsRequested = { [weak self] in
            self?.showAudioEffectSettings()
        }
        infoView.onSettingsRequested = { [weak self] in
            let vc = GlassesSettingsViewController()
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        infoView.onVolumeDetailRequested = { [weak self] in
            let vc = VolumeDetailViewController()
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        infoView.onCameraSettingsRequested = { [weak self] in
            let vc = CameraSettingViewController()
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        infoView.onGestureSettingsRequested = { [weak self] in
            let vc = GestureSettingsViewController()
            vc.hidesBottomBarWhenPushed = true
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        infoView.onScheduleRequested = { [weak self] in
            let vc = ScheduleReminderViewController()
            vc.hidesBottomBarWhenPushed = true
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        infoView.onTranslationSceneSelected = { [weak self] scene in
            guard let self = self else { return }
            // 翻译交流受 AI 认证门禁保护：凭证缺失/过期时引导扫码，通过后放行
            AIAuthGate.requestAccess(from: self) {
                let vc = SimultaneousLanguageViewController()
                vc.scene = scene
                vc.hidesBottomBarWhenPushed = true
                self.navigationController?.pushViewController(vc, animated: true)
            }
        }
    }

    /// 切换到指定设备
    /// 如果设备没有 mPeripheral（从数据库读取），则启动扫描搜索匹配设备
    private func switchToDevice(_ entity: JL_EntityM) {
        let deviceName = entity.mPeripheral?.name ?? entity.mItem
        JLLogManager.logLevel(.DEBUG, content: "[switchToDevice] 开始切换设备: \(deviceName), mPeripheral=\(entity.mPeripheral != nil ? "有" : "无")")

        // 检查该设备是否已连接
        let connectedDevices = BleManager.shared.connectedDevices
        if connectedDevices.first(where: { $0.mUUID == entity.mUUID }) != nil {
            // 设备已连接，直接设置为活跃设备
            JLLogManager.logLevel(.DEBUG, content: "[switchToDevice] 设备已连接: \(deviceName)，设置为活跃设备")
            BleManager.shared.setActiveDevice(entity.mUUID)
            infoView.refreshDeviceInfo()
            return
        }

        // 设备未连接，检查是否有 peripheral
        if entity.mPeripheral == nil {
            // 从数据库读取的设备没有 peripheral，需要扫描搜索
            JLLogManager.logLevel(.DEBUG, content: "[switchToDevice] 设备无peripheral，启动扫描搜索: \(deviceName)")
            startScanAndConnect(to: entity)
            return
        }

        // 有 peripheral，直接连接
        // 断开当前设备，连接新设备
        if let current = BleManager.shared.connectedDevices.first {
            let currentName = current.mPeripheral?.name ?? current.mItem
            JLLogManager.logLevel(.DEBUG, content: "[switchToDevice] 断开当前设备: \(currentName)")
            BleManager.shared.disconnect(current)
        }
        JLLogManager.logLevel(.DEBUG, content: "[switchToDevice] 连接新设备: \(deviceName)")
        BleManager.shared.connect(to: entity)
    }

    /// 启动扫描并连接指定设备
    private func startScanAndConnect(to targetEntity: JL_EntityM) {
        let targetName = targetEntity.mItem
        JLLogManager.logLevel(.DEBUG, content: "[startScanAndConnect] 开始扫描搜索设备: \(targetName)")
        // 手动切换设备：先中止自动回连，避免自动连接抢占同一台设备
        BleManager.shared.beginManualConnect(uuid: targetEntity.mUUID)

        // 设置扫描回调
        BleManager.shared.onDevicesUpdated = { [weak self] devices in
            guard let self = self else { return }

            // 查找匹配的设备（按 UUID 匹配）
            if let matchedDevice = devices.first(where: { $0.mUUID == targetEntity.mUUID }) {
                JLLogManager.logLevel(.DEBUG, content: "[startScanAndConnect] 扫描到匹配设备: \(targetName)，停止扫描并连接")
                BleManager.shared.stopScan()
                BleManager.shared.onDevicesUpdated = nil

                // 断开当前设备
                if let current = BleManager.shared.connectedDevices.first {
                    let currentName = current.mPeripheral?.name ?? current.mItem
                    JLLogManager.logLevel(.DEBUG, content: "[startScanAndConnect] 断开当前设备: \(currentName)")
                    BleManager.shared.disconnect(current)
                }

                // 连接新设备
                JLLogManager.logLevel(.DEBUG, content: "[startScanAndConnect] 连接设备: \(targetName)")
                BleManager.shared.connect(to: matchedDevice)
            }
        }

        // 启动扫描
        BleManager.shared.scan()

        // 设置超时，5秒后停止扫描
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            guard let self = self else { return }
            // 检查是否已连接
            let isConnected = BleManager.shared.connectedDevices.contains(where: { $0.mUUID == targetEntity.mUUID })
            if !isConnected {
                JLLogManager.logLevel(.DEBUG, content: "[startScanAndConnect] 扫描超时，未找到设备: \(targetName)")
                BleManager.shared.stopScan()
                BleManager.shared.onDevicesUpdated = nil
                BleManager.shared.endManualConnect(uuid: targetEntity.mUUID)
            }
        }
    }

    private func showScanView() {
        // 蓝牙未开启 / 未授权时拦截并引导去系统设置，避免开出一个永远搜不到设备的扫描页
        guard !BluetoothUnavailableAlert.presentIfNeeded() else { return }
        guard let window = AppDelegate.getKeyWindow() else { return }
        // 每次显示扫描视图时重置 ViewModel 状态
        scanVM.resetAll()
        JLLogManager.logLevel(.DEBUG, content: "显示扫描视图，已重置 ScanDevicesVM 状态")
        let view = ScanAndPairView.show(
            in: window,
            onDeviceSelected: { [weak self] device in
                self?.scanVM.selectDevice(device)
            },
            onStartPairing: { [weak self] device in
                self?.scanVM.startPairing(device)
            },
            onPairingCompleted: { [weak self] entity, success in
                if success {
                    self?.isConnectedRelay.accept(true)
                    let displayName = BleManager.displayName(for: entity)
                    self?.infoView.setDeviceSelectorTitle(displayName)
                    self?.infoView.refreshDeviceInfo()
                }
            },
            onCancel: { [weak self] in
                self?.scanVM.stopScan()
                self?.scanView = nil
            },
            onManualPair: { [weak self] in
                self?.scanVM.showPreparePair()
            }
        )
        guard let scanView = view else { return }
        self.scanView = scanView
        scanView.bindViewModel(scanVM)
    }
    
    private func showAudioEffectSettings() {
        let vc = AudioEffectViewController()
        navigationController?.pushViewController(vc, animated: true)
        JLLogManager.logLevel(.DEBUG, content: "[GlassesViewController] 导航到音效设置界面")
    }
}
