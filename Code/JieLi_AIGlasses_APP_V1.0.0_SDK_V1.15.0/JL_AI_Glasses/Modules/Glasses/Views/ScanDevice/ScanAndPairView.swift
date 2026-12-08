//
//  ScanAndPairView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit
import RxSwift
import RxRelay

/// 扫描配对弹窗视图
/// 管理整个扫描配对流程的所有状态
class ScanAndPairView: BaseView {

    // MARK: - 回调

    /// 取消扫描配对
    var onCancel: (() -> Void)?
    /// 选择设备开始配对
    var onDeviceSelected: ((JL_EntityM) -> Void)?
    /// 开始配对流程
    var onStartPairing: ((JL_EntityM) -> Void)?
    /// 配对完成
    var onPairingCompleted: ((JL_EntityM, Bool) -> Void)?
    /// 手动配对
    var onManualPair: (() -> Void)?

    // MARK: - ViewModel

    var viewModel: ScanDevicesVM?

    // MARK: - 子视图

    private let backgroundView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        return view
    }()

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 20
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        return view
    }()


    private lazy var searchDeviceView: SearchDeviceView = {
        let view = SearchDeviceView()
        view.isHidden = true
        view.onDeviceSelected = { [weak self] device in
            self?.handleDeviceSelected(device)
        }
        view.onCancelTapped = { [weak self] in
            self?.dismiss()
            self?.onCancel?()
        }
        view.onManualPairTapped = { [weak self] in
            self?.handleManualPair()
        }
        view.onStartPairingTapped = { [weak self] device in
            self?.handleStartPairing(device)
        }
        return view
    }()

    private lazy var preparePairView: PreparePairView = {
        let view = PreparePairView()
        view.isHidden = true
        view.onNextStepTapped = { [weak self] in
            self?.handlePrepareNextStep()
        }
        return view
    }()

    // MARK: - 属性

    private var currentState: ScanPairState = .searching
    private var currentDevice: JL_EntityM?
    private var searchTimeoutTimer: Timer?
    private var manualPairShown = false

    /// 配对界面兜底看门狗：即使下层状态回调缺失，也不会让界面无限停留在「配对中」
    private var pairingUITimer: Timer?

    /// 配对界面兜底超时时间（秒），需大于 BleManager 的配对看门狗
    private let pairingUITimeout: TimeInterval = 20.0


    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }

    // MARK: - UI 设置

    private func setupUI() {
        backgroundColor = .clear

        addSubview(backgroundView)
        addSubview(containerView)
        // 添加各状态视图到容器
        containerView.addSubview(searchDeviceView)
        containerView.addSubview(preparePairView)

        // 背景点击关闭
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        backgroundView.addGestureRecognizer(tapGesture)

        // 布局
        backgroundView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalToSuperview().offset(400)
            make.height.equalTo(400)
        }


        // 各状态视图布局 - 使用 intrinsic content size 决定高度
        searchDeviceView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(20)
            make.top.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().inset(20)
        }

        preparePairView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(20)
            make.bottom.equalTo(containerView.snp.bottom).inset(40)
            make.top.equalToSuperview().inset(20)
        }
    }

    // MARK: - 公共方法

    /// 显示扫描配对弹窗
    /// - Parameters:
    ///   - window: 要添加到的窗口
    ///   - timeout: 搜索超时时间（秒），默认 10 秒
    func show(in window: UIWindow, searchTimeout: TimeInterval = 10.0) {
        window.addSubview(self)
        self.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        // 清空之前的状态和数据，重新开始
        resetAndStartFresh()

        // 动画显示
        containerView.snp.updateConstraints { make in
            make.bottom.equalToSuperview()
        }

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.layoutIfNeeded()
        }
    }

    /// 清空状态并重新开始搜索
    private func resetAndStartFresh() {
        JLLogManager.logLevel(.DEBUG, content: "ScanAndPairView 重置状态并重新开始")
        // 重置状态
        currentState = .preparePair(nil)
        currentDevice = nil
        manualPairShown = false
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = nil

        // 使用 ViewModel 的重置方法清空所有数据
        viewModel?.resetAll()

        // 初始状态：先显示准备配对步骤
        transitionToState(.preparePair(nil))
        JLLogManager.logLevel(.DEBUG, content: "ScanAndPairView 重置完成")
    }

    /// 更新设备列表
    /// - Parameter devices: 扫描到的设备列表
    func updateDevices(_ devices: [JL_EntityM]) {
        guard !devices.isEmpty else { return }

        // 取消超时计时器
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = nil

        // 切换到设备列表状态
        transitionToState(.deviceList(devices))
    }

    /// 更新配对状态
    /// - Parameter state: 新的配对状态
    func updatePairingState(_ state: ScanPairState) {
        transitionToState(state)
    }

    /// 绑定 ViewModel
    func bindViewModel(_ vm: ScanDevicesVM) {
        self.viewModel = vm

        vm.devices
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] devices in
                if !devices.isEmpty {
                    self?.updateDevices(devices)
                }
            })
            .disposed(by: disposeBag)

        vm.pairingState
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                self?.updatePairingState(state)
            })
            .disposed(by: disposeBag)
    }

    /// 关闭弹窗
    func dismiss() {
        searchTimeoutTimer?.invalidate()
        stopPairingUITimer()
        viewModel?.stopScan()
        searchDeviceView.stopSearching()

        containerView.snp.updateConstraints { make in
            make.bottom.equalToSuperview().offset(400)
        }

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseIn) {
            self.layoutIfNeeded()
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    // MARK: - 状态切换

    private func transitionToState(_ state: ScanPairState) {
        currentState = state

        // 只有「配对中」需要兜底看门狗，其余状态一律取消
        if case .pairing = state {
            startPairingUITimer()
        } else {
            stopPairingUITimer()
        }

        // 隐藏所有视图
        searchDeviceView.isHidden = true
        searchDeviceView.stopSearching()
        preparePairView.isHidden = true

        switch state {
        case .searching:
            searchDeviceView.isHidden = false
            searchDeviceView.startSearching()
            updateContainerHeight(460)
            // 启动搜索超时
            startSearchTimeout(timeout: 10.0)

        case .deviceList(let devices):
            searchDeviceView.isHidden = false
            searchDeviceView.showDevices(devices)

            // 如果已经显示过手动配对选项，则继续显示
            if manualPairShown {
                searchDeviceView.showManualPairOption()
            }

            // 根据设备数量调整高度
            let tableViewHeight = 100//Int(min(CGFloat(devices.count) * 100, 300))
            let height = tableViewHeight + 20 + 50 + 44 + 20 + 40 + 80
            updateContainerHeight(CGFloat(height))

        case .preparePair(let device):
            currentDevice = device
            preparePairView.isHidden = false
            updateContainerHeight(550)

        case .pairing(let device):
            searchDeviceView.isHidden = false
            currentDevice = device
            searchDeviceView.updatePairState(.pairing, device)
            updateContainerHeight(350)

        case .paired(let device):
            searchDeviceView.isHidden = false
            currentDevice = device
            searchDeviceView.updatePairState(.paired, device)
            onPairingCompleted?(device, true)

        case .pairFailed(let device, _):
            searchDeviceView.isHidden = false
            currentDevice = device
            searchDeviceView.updatePairState(.pairFailed, device)
//            updateContainerHeight(350)
        }
    }

    private func updateContainerHeight(_ height: CGFloat) {
        containerView.snp.updateConstraints { make in
            make.height.equalTo(height)
        }
        UIView.animate(withDuration: 0.3) {
            self.layoutIfNeeded()
        }
    }

    // MARK: - 配对界面兜底看门狗

    /// 启动配对界面兜底看门狗
    private func startPairingUITimer() {
        stopPairingUITimer()
        pairingUITimer = Timer.scheduledTimer(withTimeInterval: pairingUITimeout, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            // 超时后仍停留在配对中，则本地落到失败态，避免界面无限停留
            guard case .pairing(let device) = self.currentState else { return }
            JLLogManager.logLevel(.ERROR, content: "配对界面超时，自动置为失败: \(device.mUUID)")
            self.updatePairingState(.pairFailed(device, R.string.localizable.connectionTimeout()))
        }
    }

    /// 停止配对界面兜底看门狗
    private func stopPairingUITimer() {
        pairingUITimer?.invalidate()
        pairingUITimer = nil
    }

    // MARK: - 事件处理

    private func startSearchTimeout(timeout: TimeInterval) {
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            self?.handleSearchTimeout()
        }
    }

    private func handleSearchTimeout() {
        manualPairShown = true
        // 显示手动配对选项
        if case .searching = currentState {
            searchDeviceView.showManualPairOption()
        } else if case .deviceList = currentState {
            searchDeviceView.showManualPairOption()
        }
    }

    private func handleDeviceSelected(_ device: JL_EntityM) {
        currentDevice = device
        onDeviceSelected?(device)
        
        // 立即切换到配对状态，确保 PreparePairView 不显示
        searchDeviceView.transitionToPairingState(device)
        handleStartPairing(device)
    }

    /// 处理准备配对的下一步
    private func handlePrepareNextStep() {
        if let device = currentDevice {
            // 已有设备，直接开始配对
            handleStartPairing(device)
        } else {
            // 没有设备，开始搜索
            viewModel?.startScan()
            transitionToState(.searching)
            // 启动搜索超时计时器
            startSearchTimeout(timeout: 10.0)
        }
    }

    private func handleStartPairing(_ device: JL_EntityM) {
        currentDevice = device
        // 立即切换到配对状态，确保 UI 流畅切换
        searchDeviceView.transitionToPairingState(device)
        onStartPairing?(device)
        transitionToState(.pairing(device))
    }

    private func handleManualPair() {
        dismiss()
        onManualPair?()
    }

    @objc private func backgroundTapped() {
        // 配对中不允许点击空白处退出
        if case .pairing = currentState {
            return
        }
        dismiss()
        onCancel?()
    }
}

// MARK: - 便捷方法

extension ScanAndPairView {

    /// 快速显示扫描配对弹窗
    /// - Parameters:
    ///   - window: 要添加到的窗口
    ///   - onDeviceSelected: 设备选择回调
    ///   - onStartPairing: 开始配对回调
    ///   - onPairingCompleted: 配对完成回调
    ///   - onCancel: 取消回调
    /// - Returns: ScanAndPairView 实例
    @discardableResult
    static func show(
        in window: UIWindow? = nil,
        onDeviceSelected: ((JL_EntityM) -> Void)? = nil,
        onStartPairing: ((JL_EntityM) -> Void)? = nil,
        onPairingCompleted: ((JL_EntityM, Bool) -> Void)? = nil,
        onCancel: (() -> Void)? = nil,
        onManualPair: (() -> Void)? = nil
    ) -> ScanAndPairView? {
        guard let targetWindow = window ?? UIWindowHelper.currentWindow else { return nil }

        let view = ScanAndPairView()
        view.onDeviceSelected = onDeviceSelected
        view.onStartPairing = onStartPairing
        view.onPairingCompleted = onPairingCompleted
        view.onCancel = onCancel
        view.onManualPair = onManualPair
        view.show(in: targetWindow)
        return view
    }
}
