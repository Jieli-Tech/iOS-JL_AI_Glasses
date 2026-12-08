//
//  GlassesProductView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import JL_BLEKit
import JLLogHelper
import SVProgressHUD

/// 眼镜产品信息视图
/// 固定高度 167pt，内部 UIStackView 纵向排列
/// 第一行：连接状态（"• 未连接"）与电池/USB/WiFi 信息重叠共用位置
class GlassesProductView: BaseView {

    // MARK: - 回调
    var onConnectSuccess: (() -> Void)?

    // MARK: - 属性
    private var targetDevice: JL_EntityM?
    private var isConnecting = false

    // MARK: - 内部 Stack

    private lazy var stackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()

    // MARK: - 第 1 行：状态行（"• 未连接" 与 电池/USB/WiFi 重叠）

    /// 状态行容器
    private lazy var statusRowContainer: UIView = {
        let view = UIView()
        return view
    }()

    /// 未连接标签 "• 未连接"
    private let disconnectLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.text = "•" + R.string.localizable.disconnected()
        return label
    }()

    // --- 电池/USB/WiFi 行（连接后展示，与 disconnectLabel 重叠） ---

    private lazy var batteryStatusStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 11
        return stack
    }()

    private lazy var batteryIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private lazy var batteryLabel: UILabel = {
        let label = UILabel()
        label.text = "--%"
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
        label.textColor = UIColor.eHex("#000000", alpha: 0.8)
        return label
    }()

    private lazy var batteryInfoContainer: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 4
        return stack
    }()

    private lazy var separator1: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#000000", alpha: 0.15)
        return view
    }()

    private lazy var usbIconView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.glasses_icon_usb()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private lazy var separator2: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#000000", alpha: 0.15)
        return view
    }()

    private lazy var wifiNameLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
        label.textColor = UIColor.eHex("#000000", alpha: 0.8)
        label.lineBreakMode = .byTruncatingTail
        return label
    }()

    // MARK: - 第 2 行：产品图

    private let productImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.img_product_glasses_dis()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: - 第 3 行：连接按钮

    private let btnContainer = UIView()
    private lazy var connectBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.connectGlasses(), for: .normal)
        btn.backgroundColor = .eHex("#3D9AFF")
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        btn.setTitleColor(.white, for: .normal)
        btn.layer.cornerRadius = 16
        btn.layer.masksToBounds = true
        btn.addTarget(self, action: #selector(connectButtonTapped), for: .touchUpInside)
        return btn
    }()

    private var batteryObservation: NSKeyValueObservation?
    /// 设备当前模式监听（PC 从机 / U 盘模式由设备端主动推送）
    private var deviceModeObservation: NSKeyValueObservation?
    /// PC 从机 USB 在线状态监听
    private var pcUSBOnlineObservation: NSKeyValueObservation?

    /// 是否为 PC 从机（U 盘）模式
    private var isPCMediaMode = false
    /// PC 从机 USB 是否在线（拔插线 / 设备推送 usb_state）
    private var isPCMediaUSBOnline = false
    /// USB 存储是否在线
    private var isUSBStorageOnline = false
    /// WiFi 名称缓存
    private var wifiDisplayName = ""
    /// 协议中 PC 从机模式的模式值
    private static let pcSlaveModeRawValue: UInt8 = 9

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }

    private func setupUI() {
        backgroundColor = .clear

        addSubview(stackView)

        // -- 状态行容器 ---
        statusRowContainer.addSubview(disconnectLabel)
        statusRowContainer.addSubview(batteryStatusStack)

        statusRowContainer.snp.makeConstraints { make in
            make.height.equalTo(25)
        }

        disconnectLabel.snp.makeConstraints { make in
            make.left.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        batteryInfoContainer.addArrangedSubview(batteryIcon)
        batteryInfoContainer.addArrangedSubview(batteryLabel)
        batteryStatusStack.addArrangedSubview(batteryInfoContainer)
        batteryStatusStack.addArrangedSubview(separator1)
        batteryStatusStack.addArrangedSubview(usbIconView)
        batteryStatusStack.addArrangedSubview(separator2)
        batteryStatusStack.addArrangedSubview(wifiNameLabel)
        batteryStatusStack.snp.makeConstraints { make in
            make.left.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        // 初始态：未连接
        batteryStatusStack.isHidden = true
        disconnectLabel.isHidden = false

        // -- 产品图外包容器 ---
        let imgContainer = UIView()
        imgContainer.addSubview(productImageView)
        productImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.bottom.equalToSuperview()
            make.width.equalTo(220)
            make.height.equalTo(78)
        }

        // -- 连接按钮外包容器 ---
        btnContainer.addSubview(connectBtn)
        connectBtn.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.bottom.equalToSuperview()
            make.width.equalTo(122)
            make.height.equalTo(32)
        }

        // -- 拼入主 Stack ---
        stackView.addArrangedSubview(statusRowContainer)
        stackView.addArrangedSubview(imgContainer)
        stackView.addArrangedSubview(btnContainer)

        stackView.setCustomSpacing(10, after: statusRowContainer)
        stackView.setCustomSpacing(22, after: imgContainer)

        stackView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(167)
        }

        batteryIcon.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
        separator1.snp.makeConstraints { make in
            make.width.equalTo(1)
            make.height.equalTo(12)
        }
        separator2.snp.makeConstraints { make in
            make.width.equalTo(1)
            make.height.equalTo(12)
        }
        usbIconView.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
    }

    // MARK: - 电池

    func updateBatteryInfo() {
        batteryObservation?.invalidate()
        batteryObservation = nil
        deviceModeObservation?.invalidate()
        deviceModeObservation = nil
        pcUSBOnlineObservation?.invalidate()
        pcUSBOnlineObservation = nil

        let devModel = BleManager.shared.deviceModel
        guard let model = devModel else {
            setPCMediaMode(false)
            setPCMediaUSBOnline(false)
            JLLogManager.logLevel(.DEBUG, content: "[GlassesProductView] 无设备模型，无法监听电量")
            return
        }

        let currentBattery = Int(model.battery)
        setBattery(currentBattery)

        batteryObservation = model.observe(\.battery, options: [.new], changeHandler: { [weak self] _, change in
            let percentage = Int(change.newValue ?? 0)
            self?.setBattery(percentage)
        })

        // 设备端主动推送模式变化（如插入 USB 后自主切到 PC 从机模式）
        applyDeviceMode(model.currentFunc.rawValue)
        deviceModeObservation = model.observe(\.currentFunc, options: [.new], changeHandler: { [weak self] model, _ in
            let rawValue = model.currentFunc.rawValue
            DispatchQueue.main.async {
                self?.applyDeviceMode(rawValue)
            }
        })

        // USB 物理连接状态独立于当前模式：离开相册切回蓝牙后，线仍插着时图标不能消失
        applyPCMediaUSBOnline(model.pcSlaveUSBOnline)
        pcUSBOnlineObservation = model.observe(\.pcSlaveUSBOnline, options: [.new], changeHandler: { [weak self] model, _ in
            let online = model.pcSlaveUSBOnline
            DispatchQueue.main.async {
                self?.applyPCMediaUSBOnline(online)
            }
        })

        JLLogManager.logLevel(.DEBUG, content: "[GlassesProductView] 已启动电量监听，当前电量: \(currentBattery)%")
    }

    /// 应用设备当前模式：PC 从机模式时展示 USB / U 盘提示
    private func applyDeviceMode(_ rawValue: UInt8) {
        let isPCMedia = rawValue == Self.pcSlaveModeRawValue
        if isPCMedia != isPCMediaMode {
            JLLogManager.logLevel(.DEBUG, content: "[GlassesProductView] 设备模式变化 raw=\(rawValue) pcMedia=\(isPCMedia)")
        }
        setPCMediaMode(isPCMedia)
    }

    /// 应用 USB 物理连接状态
    private func applyPCMediaUSBOnline(_ online: Bool) {
        guard online != isPCMediaUSBOnline else { return }
        JLLogManager.logLevel(.DEBUG, content: "[GlassesProductView] USB 在线状态变化 online=\(online)")
        setPCMediaUSBOnline(online)
        if !online {
            // USB 已下线：即使设备模式推送缺失，也不能继续显示 U 盘模式
            setPCMediaMode(false)
        }
    }

    private func setBattery(_ percentage: Int) {
        let clamped = max(0, min(100, percentage))
        batteryLabel.text = "\(clamped)%"
        let image: UIImage?
        switch clamped {
        case 0...10:  image = R.image.cell_0()
        case 11...24: image = R.image.cell_1()
        case 25...49: image = R.image.cell_2()
        case 50...74: image = R.image.cell_3()
        case 75...90: image = R.image.cell_4()
        case 91...100: image = R.image.cell_5()
        default:      image = R.image.cell_0()
        }
        batteryIcon.image = image
    }

    // MARK: - USB / WiFi 状态

    /// 更新 USB 连接状态
    func setUSBState(connected: Bool) {
        isUSBStorageOnline = connected
        updateUSBDisplay()
    }

    /// 更新 WiFi 名称
    func setWiFiName(_ name: String) {
        wifiDisplayName = name
        updateUSBDisplay()
    }

    /// 更新 PC 从机（U 盘）模式显示
    func setPCMediaMode(_ enabled: Bool) {
        isPCMediaMode = enabled
        updateUSBDisplay()
    }

    /// 更新 PC 从机 USB 物理连接显示
    func setPCMediaUSBOnline(_ online: Bool) {
        isPCMediaUSBOnline = online
        updateUSBDisplay()
    }

    /// 刷新 USB / U 盘模式 / WiFi 的组合展示
    private func updateUSBDisplay() {
        let showsUSB = isUSBStorageOnline || isPCMediaMode || isPCMediaUSBOnline
        usbIconView.isHidden = !showsUSB
        separator1.isHidden = !showsUSB

        let showsWiFi = !wifiDisplayName.isEmpty
        wifiNameLabel.text = showsWiFi ? wifiDisplayName : nil
        wifiNameLabel.isHidden = !showsWiFi
        separator2.isHidden = !showsWiFi
    }

    // MARK: - 连接状态切换

    /// 切换连接/未连接 UI
    func setConnectState(isConnected: Bool) {
        // 状态行切换：连接 → 电池行，未连接 → "• 未连接"
        disconnectLabel.isHidden = isConnected
        batteryStatusStack.isHidden = !isConnected

        if !isConnected {
            // 断开后清空上一台设备的 USB / 模式 / WiFi 展示，避免重连瞬间闪现旧状态
            setUSBState(connected: false)
            setWiFiName("")
            setPCMediaMode(false)
            setPCMediaUSBOnline(false)
        }

        // 产品图切换
        productImageView.image = isConnected ? R.image.img_glasses_small() : R.image.img_product_glasses_dis()

        // 连接按钮切换
        connectBtn.isHidden = isConnected
        btnContainer.isHidden = isConnected
        // 未连接且不在连接中时才允许再次点击，避免连点触发重复回连
        connectBtn.isEnabled = !isConnected && !isConnecting
    }

    // MARK: - 连接功能

    func setTargetDevice(_ device: JL_EntityM?) {
        targetDevice = device
    }

    @objc private func connectButtonTapped() {
        guard !isConnecting else { return }
        // 蓝牙未开启 / 未授权时不进入「连接中」，直接引导去设置
        guard !BluetoothUnavailableAlert.presentIfNeeded() else { return }
        let device: JL_EntityM?
        if let target = targetDevice {
            device = target
        } else {
            device = DeviceDatabaseManager.shared.queryAll().first
        }
        guard let targetDevice = device else {
            SVProgressHUD.showError(withStatus: R.string.localizable.noTargetDevice())
            return
        }
        startConnect(to: targetDevice)
    }

    private func startConnect(to targetDevice: JL_EntityM) {
        // 手动连接优先：立即中止自动回连，避免自动连接抢先失败
        if BleManager.shared.beginManualConnect(uuid: targetDevice.mUUID) {
            // 设备已经就绪，直接按成功处理，避免错过已发生的连接事件
            setConnectState(isConnected: true)
            updateBatteryInfo()
            onConnectSuccess?()
            return
        }
        isConnecting = true
        connectBtn.isEnabled = false
        SVProgressHUD.setDefaultStyle(.dark)
        SVProgressHUD.setDefaultAnimationType(.flat)
        SVProgressHUD.setDefaultMaskType(.black)
        SVProgressHUD.setCornerRadius(12)
        SVProgressHUD.setMinimumSize(CGSize(width: 100, height: 100))
        SVProgressHUD.show(withStatus: R.string.localizable.connecting())

        BleManager.shared.onDevicesUpdated = { [weak self] devices in
            guard let self = self else { return }
            for device in devices {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] onDevicesUpdated: \(device.mItem) uuid:\(device.mPeripheral?.identifier.uuidString),target:\(targetDevice.mUUID)")
            }
            if let matchedDevice = devices.first(where: { $0.mUUID == targetDevice.mUUID }) {
                BleManager.shared.stopScan()
                BleManager.shared.onDevicesUpdated = nil
                BleManager.shared.connect(to: matchedDevice)
            }
        }

        var disposable: Disposable?
        disposable = BleManager.shared.connectionStateObservable
            .subscribe(onNext: { [weak self] event in
                guard let self = self else { return }
                // 只关心目标设备；蓝牙不可用事件可能带空 UUID，需一并处理
                guard event.uuid == targetDevice.mUUID || event.status == .bleOFF else { return }
                switch event.status {
                case .paired:
                    SVProgressHUD.showSuccess(withStatus: R.string.localizable.connected())
                    self.isConnecting = false
                    disposable?.dispose()
                    BleManager.shared.onDevicesUpdated = nil
                    self.setConnectState(isConnected: true)
                    self.updateBatteryInfo()
                    self.onConnectSuccess?()
                case .connectFail:
                    // 手动会话进行中：瞬时链路失败交给 BleManager 重试/系统回连，保持「连接中」
                    guard !BleManager.shared.isManualConnecting else { break }
                    SVProgressHUD.showError(withStatus: R.string.localizable.connectionFailed())
                    self.isConnecting = false
                    disposable?.dispose()
                    BleManager.shared.stopScan()
                    BleManager.shared.onDevicesUpdated = nil
                    self.setConnectState(isConnected: false)
                case .disconnectOk:
                    guard !BleManager.shared.isManualConnecting else { break }
                    if self.isConnecting {
                        SVProgressHUD.showError(withStatus: R.string.localizable.connectionFailed())
                        self.isConnecting = false
                        disposable?.dispose()
                        BleManager.shared.stopScan()
                        BleManager.shared.onDevicesUpdated = nil
                        self.setConnectState(isConnected: false)
                    }
                case .pairFail:
                    SVProgressHUD.showError(withStatus: R.string.localizable.pairFailed())
                    self.isConnecting = false
                    disposable?.dispose()
                    BleManager.shared.stopScan()
                    BleManager.shared.onDevicesUpdated = nil
                    self.setConnectState(isConnected: false)
                case .pairTimeout:
                    // 手动会话超时由 BleManager 看门狗负责；未结束前继续等待
                    guard !BleManager.shared.isManualConnecting else { break }
                    SVProgressHUD.showError(withStatus: R.string.localizable.connectionTimeout())
                    self.isConnecting = false
                    disposable?.dispose()
                    BleManager.shared.stopScan()
                    BleManager.shared.onDevicesUpdated = nil
                    self.setConnectState(isConnected: false)
                case .bleOFF:
                    // 蓝牙不可用：结束连接中态并刷新为未连接，避免按钮一直处于「连接中」
                    self.isConnecting = false
                    disposable?.dispose()
                    BleManager.shared.stopScan()
                    BleManager.shared.onDevicesUpdated = nil
                    self.setConnectState(isConnected: false)
                default:
                    break
                }
            })

        BleManager.shared.scan()
    }

    @MainActor
    deinit {
        batteryObservation?.invalidate()
        deviceModeObservation?.invalidate()
        pcUSBOnlineObservation?.invalidate()
    }
}
