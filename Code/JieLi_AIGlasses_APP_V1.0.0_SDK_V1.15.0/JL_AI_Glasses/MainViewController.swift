//
//  MainViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import JL_BLEKit
import RswiftResources
import RxCocoa
import RxSwift
import UIKit

class MainViewController: UITabBarController {

    /// 相册 Tab 导航容器
    private var albumNav: NavViewController?
    /// 相册页（PC 从机模式自动导入）
    private weak var albumVC: AlbumViewController?

    private let disposeBag = DisposeBag()
    private var deviceModeObservation: NSKeyValueObservation?
    private var pcUSBOnlineObservation: NSKeyValueObservation?

    /// 设备是否处于 PC 从机（U 盘）模式
    private var lastPCMediaMode = false
    /// 主动切回蓝牙模式后的防回跳窗口
    private var pcModeReentrySuppressedUntil = Date.distantPast
    /// 本次进入 PC 从机模式是否已自动拉起选择器
    private var didAutoPresentPicker = false
    /// 当前设备是否已同步过 PC 从机 USB 在线状态
    private var didSyncPCMediaUSBState = false
    /// 是否观测到过 USB 在线，避免进入模式瞬间的默认 offline 误判退出
    private var hasObservedPCMediaUSBOnline = false
    /// 离开相册后补查 USB 状态的剩余次数（设备切回蓝牙后可能不再推 usb_state）
    private var usbStatePollRemaining = 0
    private var usbStatePollTimer: Timer?
    /// PC 从机模式期间主动轮询，设备不推送退出事件时兜底
    private var pcModePollTimer: Timer?
    private var pcModePollTick = 0

    private static let pcSlaveModeRawValue: UInt8 = 9
    private static let pcModeReentrySuppression: TimeInterval = 3
    private static let pcModePollInterval: TimeInterval = 2
    private static let pcModeQueryEveryTicks = 3

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTabBar()
        bindDeviceMode()
        observeAppForeground()
        DispatchQueue.main.async { [weak self] in
            self?.evaluateCurrentModeForForeground()
        }
    }

    private func setupTabBar() {
        // 眼镜页面
        let glassesVC = GlassesViewController()
        let glassesNav = NavViewController(rootViewController: glassesVC)
        glassesNav.tabBarItem = UITabBarItem(
            title: R.string.localizable.glasses(),
            image: R.image.tab_icon_glasses_nor()?.withRenderingMode(.alwaysOriginal),
            selectedImage: R.image.tab_icon_glasses_sel()?.withRenderingMode(.alwaysOriginal)
        )

        // AI 页面
        let aiVC = AIViewController()
        let aiNav = NavViewController(rootViewController: aiVC)
        aiNav.tabBarItem = UITabBarItem(
            title: R.string.localizable.aI(),
            image: R.image.tab_icon_ai_nor()?.withRenderingMode(.alwaysOriginal),
            selectedImage: R.image.tab_icon_ai_sel()?.withRenderingMode(.alwaysOriginal)
        )

        // 相册页面
        let albumVC = AlbumViewController()
        let albumNav = NavViewController(rootViewController: albumVC)
        albumNav.tabBarItem = UITabBarItem(
            title: R.string.localizable.album(),
            image: R.image.tab_icon_photo_nor()?.withRenderingMode(.alwaysOriginal),
            selectedImage: R.image.tab_icon_photo_sel()?.withRenderingMode(.alwaysOriginal)
        )
        self.albumVC = albumVC
        self.albumNav = albumNav

        // 我的页面
        let myVC = MyViewController()
        let myNav = NavViewController(rootViewController: myVC)
        myNav.tabBarItem = UITabBarItem(
            title: R.string.localizable.my(),
            image: R.image.tab_icon_mine_nor()?.withRenderingMode(.alwaysOriginal),
            selectedImage: R.image.tab_icon_mine_sel()?.withRenderingMode(.alwaysOriginal)
        )

        viewControllers = [glassesNav, aiNav, albumNav, myNav]
        delegate = self

        // 设置 TabBar 样式
        tabBar.tintColor = R.color.accentColor()
        tabBar.unselectedItemTintColor = UIColor.eHex("#999999")
        // iOS 26+ Liquid Glass / iPhone Duo 垂直条下直接设置 backgroundColor 会盖住
        // 垂直条内的图标与文字，统一通过 UITabBarAppearance 配置
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor.white
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance

    }

    // MARK: - 设备模式监听

    /// 设备模式由固件自主切换（插入 OTG 后进入 PC 从机），App 只监听并响应
    private func bindDeviceMode() {
        BleManager.shared.activeDeviceObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self else { return }
                self.didSyncPCMediaUSBState = false
                self.rebindDeviceModeObservation()
            })
            .disposed(by: disposeBag)

        BleManager.shared.connectionStateObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] event in
                guard let self = self else { return }
                switch event.status {
                case .paired:
                    self.rebindDeviceModeObservation()
                case .disconnectOk:
                    self.deviceModeObservation?.invalidate()
                    self.deviceModeObservation = nil
                    self.pcUSBOnlineObservation?.invalidate()
                    self.pcUSBOnlineObservation = nil
                    self.lastPCMediaMode = false
                    self.didAutoPresentPicker = false
                    self.didSyncPCMediaUSBState = false
                    self.hasObservedPCMediaUSBOnline = false
                    self.stopPCMediaUSBStatePolling()
                    self.stopPCMediaModePolling()
                default:
                    break
                }
            })
            .disposed(by: disposeBag)

        BleManager.shared.deviceInfoReadyObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.rebindDeviceModeObservation()
            })
            .disposed(by: disposeBag)

        rebindDeviceModeObservation()
    }

    private func rebindDeviceModeObservation() {
        deviceModeObservation?.invalidate()
        deviceModeObservation = nil
        pcUSBOnlineObservation?.invalidate()
        pcUSBOnlineObservation = nil

        guard let model = BleManager.shared.deviceModel else {
            lastPCMediaMode = false
            stopPCMediaModePolling()
            return
        }

        applyDeviceMode(rawValue: model.currentFunc.rawValue, allowAutoJump: true)
        deviceModeObservation = model.observe(\.currentFunc, options: [.new]) { [weak self] model, _ in
            let rawValue = model.currentFunc.rawValue
            DispatchQueue.main.async {
                self?.applyDeviceMode(rawValue: rawValue, allowAutoJump: true)
            }
        }
        pcUSBOnlineObservation = model.observe(\.pcSlaveUSBOnline, options: [.new]) { [weak self] model, _ in
            let online = model.pcSlaveUSBOnline
            DispatchQueue.main.async {
                self?.applyPCMediaUSBOnline(online)
            }
        }
        syncPCMediaUSBStateIfNeeded()
    }

    /// 冷启/重连后 USB 在线状态未知，主动同步一次，供首页显示 USB 图标
    private func syncPCMediaUSBStateIfNeeded() {
        guard !didSyncPCMediaUSBState,
              canQueryPCMediaUSBState else {
            return
        }
        didSyncPCMediaUSBState = true
        queryPCMediaUSBState(reason: "设备就绪")
    }

    private var canQueryPCMediaUSBState: Bool {
        guard let model = BleManager.shared.deviceModel,
              model.deviceFuncs.isSupportPCServer,
              BleManager.shared.currentDevice?.mCmdManager != nil else {
            return false
        }
        return true
    }

    /// 主动读取 PC 从机 USB 在线状态（0x07）
    private func queryPCMediaUSBState(reason: String) {
        guard canQueryPCMediaUSBState,
              let manager = BleManager.shared.currentDevice?.mCmdManager else {
            return
        }
        manager.cmdGetSystemInfo(.pcServer, selectionBit: UInt32(1 << 2)) { status, _, _ in
            let text = "[MainViewController] 同步 PC 从机 USB 状态 reason=\(reason) status=\(status.rawValue)"
            JLLogManager.logLevel(.DEBUG, content: text)
        }
    }

    /// 主动读取当前设备模式（0x07 / COMMON / Bit6 当前功能模式），设备不主动推送退出时兜底
    private func queryPCMediaMode(reason: String) {
        guard canQueryPCMediaUSBState,
              let manager = BleManager.shared.currentDevice?.mCmdManager else {
            return
        }
        manager.cmdGetSystemInfo(.COMMON, selectionBit: UInt32(1 << 6)) { status, _, _ in
            let text = "[MainViewController] 同步设备模式 reason=\(reason) status=\(status.rawValue)"
            JLLogManager.logLevel(.DEBUG, content: text)
        }
    }

    /// PC 从机模式期间持续轮询：
    /// - 每 2s 读 USB 在线状态；
    /// - 每 3 次（6s）读一次当前模式。
    /// 设备不推送退出事件时，靠这里主动发现 mode 变化或 USB 下线。
    private func startPCMediaModePolling() {
        guard pcModePollTimer == nil,
              canQueryPCMediaUSBState,
              UIApplication.shared.applicationState == .active else {
            return
        }
        pcModePollTick = 0
        queryPCMediaUSBState(reason: "PC模式监控")
        queryPCMediaMode(reason: "PC模式监控")
        let timer = Timer(timeInterval: Self.pcModePollInterval, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }
            guard self.lastPCMediaMode else {
                self.stopPCMediaModePolling()
                return
            }
            self.pcModePollTick += 1
            self.queryPCMediaUSBState(reason: "PC模式监控")
            if self.pcModePollTick % Self.pcModeQueryEveryTicks == 0 {
                self.queryPCMediaMode(reason: "PC模式监控")
            }
        }
        pcModePollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 启动 PC 模式轮询")
    }

    private func stopPCMediaModePolling() {
        pcModePollTimer?.invalidate()
        pcModePollTimer = nil
        pcModePollTick = 0
    }

    /// USB 在线状态变化：曾在线后变下线，视为退出 U 盘模式
    private func applyPCMediaUSBOnline(_ online: Bool) {
        if online {
            hasObservedPCMediaUSBOnline = true
            JLLogManager.logLevel(.DEBUG, content: "[MainViewController] PC 从机 USB 在线")
            return
        }
        guard lastPCMediaMode, hasObservedPCMediaUSBOnline else { return }
        JLLogManager.logLevel(.DEBUG, content: "[MainViewController] PC 从机 USB 下线")
        handlePCMediaExit(reason: "USB 下线")
    }

    /// 离开相册切回蓝牙后，设备可能不再主动推 usb_state；
    /// 在短窗口内补查几次，确保拔线 / U 盘卸载后的 offline 能被收到
    private func startPCMediaUSBStatePolling(reason: String) {
        guard canQueryPCMediaUSBState else { return }
        usbStatePollTimer?.invalidate()
        usbStatePollRemaining = 3
        pollPCMediaUSBState(reason: reason)
    }

    private func pollPCMediaUSBState(reason: String) {
        guard usbStatePollRemaining > 0 else {
            usbStatePollTimer = nil
            return
        }
        usbStatePollRemaining -= 1
        queryPCMediaUSBState(reason: "\(reason)-补查")

        usbStatePollTimer?.invalidate()
        usbStatePollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            // 已收到 offline，无需继续轮询
            if BleManager.shared.deviceModel?.pcSlaveUSBOnline == false {
                self.usbStatePollRemaining = 0
                self.usbStatePollTimer = nil
                JLLogManager.logLevel(.DEBUG, content: "[MainViewController] USB 已下线，停止补查")
                return
            }
            self.pollPCMediaUSBState(reason: reason)
        }
    }

    private func stopPCMediaUSBStatePolling() {
        usbStatePollTimer?.invalidate()
        usbStatePollTimer = nil
        usbStatePollRemaining = 0
    }

    private func applyDeviceMode(rawValue: UInt8, allowAutoJump: Bool) {
        let isPCMediaMode = rawValue == Self.pcSlaveModeRawValue
        let didEnter = isPCMediaMode && !lastPCMediaMode
        let didExit = !isPCMediaMode && lastPCMediaMode
        lastPCMediaMode = isPCMediaMode

        if didEnter {
            didAutoPresentPicker = false
            hasObservedPCMediaUSBOnline = false
            JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 设备进入 PC 从机模式")
        }

        if didExit {
            handlePCMediaExit(reason: "设备模式切换 raw=\(rawValue)")
            return
        }

        if isPCMediaMode {
            startPCMediaModePolling()
            if allowAutoJump {
                handlePCMediaEntryIfNeeded()
            }
        } else {
            didAutoPresentPicker = false
            stopPCMediaModePolling()
        }
    }

    /// 统一退出处理：模式切走或 USB 下线都走这里
    private func handlePCMediaExit(reason: String) {
        lastPCMediaMode = false
        didAutoPresentPicker = false
        hasObservedPCMediaUSBOnline = false
        pcModeReentrySuppressedUntil = Date().addingTimeInterval(Self.pcModeReentrySuppression)
        stopPCMediaModePolling()
        stopPCMediaUSBStatePolling()
        JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 设备退出 PC 从机模式: \(reason)")
    }

    private func observeAppForeground() {
        NotificationCenter.default.rx
            .notification(UIApplication.didBecomeActiveNotification)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.evaluateCurrentModeForForeground()
            })
            .disposed(by: disposeBag)

        NotificationCenter.default.rx
            .notification(UIApplication.didEnterBackgroundNotification)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.stopPCMediaModePolling()
            })
            .disposed(by: disposeBag)
    }

    /// 回前台补检：后台期间可能漏掉设备模式推送
    private func evaluateCurrentModeForForeground() {
        guard let model = BleManager.shared.deviceModel else {
            stopPCMediaModePolling()
            return
        }
        let isPCMediaMode = model.currentFunc.rawValue == Self.pcSlaveModeRawValue
        if isPCMediaMode {
            lastPCMediaMode = true
            startPCMediaModePolling()
            handlePCMediaEntryIfNeeded()
        } else {
            if lastPCMediaMode {
                handlePCMediaExit(reason: "回前台确认模式已退出")
            } else {
                stopPCMediaModePolling()
            }
            if model.pcSlaveUSBOnline {
                // 回前台时补查：后台期间可能漏掉 USB 下线推送
                startPCMediaUSBStatePolling(reason: "回前台")
            }
        }
    }

    /// 自动切相册并拉起文件选择器（每次进入 PC 从机模式只触发一次）
    private func handlePCMediaEntryIfNeeded() {
        guard !didAutoPresentPicker else { return }
        guard TokenManager.shared.isLoggedIn else {
            JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 未登录，跳过 PC 从机自动跳转")
            return
        }
        guard Date() >= pcModeReentrySuppressedUntil else {
            JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 防回跳窗口内，忽略 PC 从机跳转")
            return
        }
        guard let albumNav = albumNav,
              let albumVC = albumVC,
              let albumIndex = viewControllers?.firstIndex(where: { $0 === albumNav }) else {
            return
        }

        didAutoPresentPicker = true

        // 关闭压在主页之上的其它 Tab 子页面
        for case let nav as UINavigationController in viewControllers ?? [] where nav !== albumNav {
            nav.popToRootViewController(animated: false)
        }
        albumNav.popToRootViewController(animated: false)
        selectedIndex = albumIndex

        // 等相册 Tab 完成切换、视图进入窗口后再弹选择器
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            albumVC.presentPCMediaImportPicker()
        }
    }

    /// 离开相册 Tab 时切回蓝牙模式（已是蓝牙模式则不重复下发）
    private func switchBackToBluetoothModeIfNeeded() {
        guard let model = BleManager.shared.deviceModel,
              model.currentFunc.rawValue == Self.pcSlaveModeRawValue else {
            return
        }
        guard let manager = BleManager.shared.currentDevice?.mCmdManager else { return }
        pcModeReentrySuppressedUntil = Date().addingTimeInterval(Self.pcModeReentrySuppression)
        lastPCMediaMode = false
        didAutoPresentPicker = false
        hasObservedPCMediaUSBOnline = false
        stopPCMediaModePolling()
        manager.cmdFunction(.COMMON, command: 0x00, extend: 0) { status, _, _ in
            JLLogManager.logLevel(.DEBUG, content: "[MainViewController] 切回蓝牙模式 status=\(status.rawValue)")
        }
        // 设备切回蓝牙后可能停止推送 USB 状态，短窗口补查直到 offline
        startPCMediaUSBStatePolling(reason: "离开相册")
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return selectedViewController?.supportedInterfaceOrientations ?? .portrait
    }

    override var shouldAutorotate: Bool {
        return selectedViewController?.shouldAutorotate ?? false
    }
    override var shouldAutomaticallyForwardAppearanceMethods: Bool {
        return false
    }

    deinit {
        deviceModeObservation?.invalidate()
        pcUSBOnlineObservation?.invalidate()
        usbStatePollTimer?.invalidate()
        pcModePollTimer?.invalidate()
    }
}

// MARK: - UITabBarControllerDelegate

extension MainViewController: UITabBarControllerDelegate {

    /// 导入中进行 Tab 切换需二次确认；离开相册时切回蓝牙模式
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        guard viewController !== selectedViewController else { return true }
        guard let albumNav = albumNav,
              selectedViewController === albumNav,
              let albumVC = albumVC else {
            return true
        }

        if albumVC.isImportingMedia {
            presentAbortImportAlert { [weak self, weak albumVC] in
                guard let self = self, let albumVC = albumVC else { return }
                albumVC.cancelImportForLeaving()
                if let index = tabBarController.viewControllers?.firstIndex(where: { $0 === viewController }) {
                    self.selectedIndex = index
                }
                self.switchBackToBluetoothModeIfNeeded()
            }
            return false
        }

        switchBackToBluetoothModeIfNeeded()
        return true
    }

    /// 手动切回眼镜页时补查一次 USB 状态
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        guard viewController === viewControllers?.first,
              BleManager.shared.deviceModel?.pcSlaveUSBOnline == true else {
            return
        }
        startPCMediaUSBStatePolling(reason: "返回眼镜页")
    }

    private func presentAbortImportAlert(onConfirm: @escaping () -> Void) {
        let alert = UIAlertController(
            title: nil,
            message: R.string.localizable.filesAreStillImportingStopImportingAndLeave(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(
            title: R.string.localizable.stopAndLeave(),
            style: .destructive,
            handler: { _ in onConfirm() }
        ))
        alert.addAction(UIAlertAction(
            title: R.string.localizable.continueImporting(),
            style: .cancel
        ))
        let presenter = UIWindowHelper.topViewController ?? self
        presenter.present(alert, animated: true)
    }
}
