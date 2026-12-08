//
//  GlassesInfoView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import Toast_Swift
import JL_BLEKit

/// 眼镜信息主视图
/// 设备连接/未连接共用同一视图，通过 UIStackView 动态调整高度，无需隐藏
class GlassesInfoView: BaseView {

    // MARK: - 回调
    var onDeviceSwitchRequested: ((JL_EntityM) -> Void)?
    var onAddDeviceRequested: (() -> Void)?
    var onDeviceUnpaired: (() -> Void)?
    var onAudioEffectSettingsRequested: (() -> Void)?
    var onSettingsRequested: (() -> Void)?
    /// 音量详情页导航回调
    var onVolumeDetailRequested: (() -> Void)?
    /// 相机设置页导航回调
    var onCameraSettingsRequested: (() -> Void)?
    /// 翻译语言选择页导航回调（面对面翻译 / 同声传译）
    var onTranslationSceneSelected: ((SimultaneousLanguageScene) -> Void)?
    /// 手势设置页导航回调
    var onGestureSettingsRequested: (() -> Void)?
    /// 日程提醒页导航回调
    var onScheduleRequested: (() -> Void)?

    // MARK: - 属性
    private var deviceDropdownView: DeviceDropdownView?
    /// 设置按钮右侧约束（垂直条避让时动态更新）
    private var settingBtnRightConstraint: Constraint?
    /// 最近一次应用的右侧避让宽度
    private var appliedSettingTrailingAvoidance: CGFloat = -1
    private let isDropdownVisible = BehaviorRelay<Bool>(value: false)

    // MARK: - 根布局

    private lazy var mainStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.distribution = .fill
        return stack
    }()

    // MARK: - 第 1 行：标题区域

    private lazy var titleRowView: UIView = {
        let view = UIView()
        return view
    }()

    private lazy var deviceSelectorButton: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.jlaiGlasses(), for: .normal)
        btn.setTitleColor(.eHex("#000000", alpha: 0.9), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        let arrowImage = R.image.glasses_icon_down()?.withRenderingMode(.alwaysTemplate)
        btn.setImage(arrowImage, for: .normal)
        btn.tintColor = .eHex("#000000", alpha: 0.9)
        btn.semanticContentAttribute = .forceRightToLeft
        return btn
    }()

    private lazy var settingBtn: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.glasses_icon_settle(), for: .normal)
        return btn
    }()

    // MARK: - 第 2 行：产品信息（含电池/USB/WiFi 状态 + 产品图 + 连接按钮）

    private lazy var productView: GlassesProductView = {
        let view = GlassesProductView()
        return view
    }()

    // MARK: - 第 3 行：音效模式

    private lazy var audioEffectView: AudioEffectView = {
        let view = AudioEffectView()
        view.onEffectModeChanged = { [weak self] mode in
            self?.handleEffectModeChanged(mode)
        }
        view.onNextButtonTapped = { [weak self] in
            self?.handleAudioEffectNextButtonTapped()
        }
        return view
    }()

    private lazy var audioEffectContainer: UIView = {
        let container = UIView()
        container.addSubview(audioEffectView)
        audioEffectView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(12)
        }
        return container
    }()

    // MARK: - 第 4 行：音量设置

    private lazy var volumeSetView: VolumeSetView = {
        let view = VolumeSetView()
        view.onVolumeChanged = { [weak self] volume in
            self?.handleVolumeChanged(volume)
        }
        view.onNextTapped = { [weak self] in
            self?.onVolumeDetailRequested?()
        }
        return view
    }()

    private lazy var volumeSetContainer: UIView = {
        let container = UIView()
        container.addSubview(volumeSetView)
        volumeSetView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(12)
        }
        return container
    }()

    // MARK: - 功能卡片组件

    private let functionCardVM = GlassesFeatureCardViewModel()

    private lazy var recordingCardView: GlassesRecordingCardView = {
        let view = GlassesRecordingCardView()
        view.backgroundColor = .white
        view.bindViewModel(functionCardVM)
        view.onCardTapped = { [weak self] in
            self?.handleRecordingCardTapped()
        }
        view.onStopTapped = { [weak self] in
            self?.handleRecordingStopTapped()
        }
        return view
    }()

    private lazy var recordingCardContainer: UIView = {
        let container = UIView()
        container.addSubview(recordingCardView)
        recordingCardView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(12)
        }
        return container
    }()

    private lazy var featureCollectionView: GlassesFeatureCollectionView = {
        let view = GlassesFeatureCollectionView()
        view.bindViewModel(functionCardVM)
        view.onCameraTapped = { [weak self] in
            self?.onCameraSettingsRequested?()
        }
        view.onTranslateTapped = { [weak self] in
            self?.showTranslateTypePicker()
        }
        view.onGestureTapped = { [weak self] in
            self?.onGestureSettingsRequested?()
        }
        view.onScheduleTapped = { [weak self] in
            self?.onScheduleRequested?()
        }
        return view
    }()

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupConstraints()
        setupBindings()
        setupDeviceStatusBindings()
        setupRecordErrorBinding()
        startBatteryMonitoring()
        setupEQModeObserver()
        refreshDeviceInfo()
    }

    // MARK: - RxSwift 绑定

    private func setupBindings() {
        deviceSelectorButton.rx.tap
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                let newValue = !self.isDropdownVisible.value
                self.isDropdownVisible.accept(newValue)
                if newValue { self.showDeviceDropdown() }
                else { self.dismissDeviceDropdown() }
            })
            .disposed(by: disposeBag)

        isDropdownVisible
            .subscribe(onNext: { [weak self] isVisible in
                self?.updateArrowDirection(isExpanded: isVisible)
            })
            .disposed(by: disposeBag)

        NotificationCenter.default.rx
            .notification(Notification.Name("JL_GLASSES_VOLUME_DID_CHANGE"))
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.refreshVolumeDisplay()
            })
            .disposed(by: disposeBag)

        settingBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.onSettingsRequested?()
            })
            .disposed(by: disposeBag)
    }

    private func updateArrowDirection(isExpanded: Bool) {
        let rotationAngle: CGFloat = isExpanded ? .pi : 0
        UIView.animate(withDuration: 0.25) {
            self.deviceSelectorButton.imageView?.transform = CGAffineTransform(rotationAngle: rotationAngle)
        }
    }

    // MARK: - 录音 / 录像错误提示

    /// 录音 / 录像命令失败时给出可见反馈（此前只打日志，用户无感知）
    private func setupRecordErrorBinding() {
        DeviceAudioRecordService.shared.lastError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 录音失败提示: \(message)")
                self?.makeToast(message, position: .center)
            })
            .disposed(by: disposeBag)

        DeviceVideoRecordService.shared.lastError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 录像失败提示: \(message)")
                self?.makeToast(message, position: .center)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - USB / WiFi 绑定（数据驱动 ProductView）

    private func setupDeviceStatusBindings() {
        functionCardVM.isUSBConnected
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] connected in
                self?.productView.setUSBState(connected: connected)
            })
            .disposed(by: disposeBag)

        functionCardVM.wifiName
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] name in
                self?.productView.setWiFiName(name)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - UI 设置

    private func setupUI() {
        backgroundColor = .clear

        addSubview(mainStackView)

        // 标题行
        titleRowView.addSubview(deviceSelectorButton)
        titleRowView.addSubview(settingBtn)

        // 主 Stack 顺序
        mainStackView.addArrangedSubview(titleRowView)
        mainStackView.addArrangedSubview(productView)
        mainStackView.addArrangedSubview(audioEffectContainer)
        mainStackView.addArrangedSubview(volumeSetContainer)
        mainStackView.addArrangedSubview(recordingCardContainer)
        mainStackView.addArrangedSubview(featureCollectionView)

        mainStackView.setCustomSpacing(4, after: titleRowView)
        mainStackView.setCustomSpacing(10, after: productView)
        mainStackView.setCustomSpacing(10, after: audioEffectContainer)
        mainStackView.setCustomSpacing(12, after: volumeSetContainer)
        mainStackView.setCustomSpacing(12, after: recordingCardContainer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let avoidance = jl_verticalBarAvoidanceInsets()
        let inset = 16 + avoidance.right
        guard abs(inset - appliedSettingTrailingAvoidance) > 0.5 else { return }
        appliedSettingTrailingAvoidance = inset
        settingBtnRightConstraint?.update(inset: inset)
    }

    private func setupConstraints() {
        mainStackView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        deviceSelectorButton.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalToSuperview().inset(16)
            make.right.lessThanOrEqualToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-4)
            make.height.equalTo(28)
        }

        settingBtn.snp.makeConstraints { make in
            settingBtnRightConstraint = make.right.equalToSuperview().inset(16).constraint
            make.centerY.equalTo(deviceSelectorButton)
            make.width.height.equalTo(44)
        }

        recordingCardView.snp.makeConstraints { make in
            make.height.equalTo(80)
        }
    }

    // MARK: - 下拉菜单

    private func showDeviceDropdown() {
        let dropdown = DeviceDropdownView()
        dropdown.onDeviceSelected = { [weak self] device in
            self?.onDeviceSwitchRequested?(device)
            self?.isDropdownVisible.accept(false)
        }
        dropdown.onAddDevice = { [weak self] in
            self?.onAddDeviceRequested?()
            self?.isDropdownVisible.accept(false)
        }
        dropdown.onDismiss = { [weak self] in
            self?.isDropdownVisible.accept(false)
            self?.deviceDropdownView = nil
        }
        dropdown.onDeviceUnpaired = { [weak self] in
            let connectedDevices = BleManager.shared.connectedDevices
            if let remainingDevice = connectedDevices.first {
                self?.setDeviceSelectorTitle(remainingDevice.mItem)
            } else {
                self?.resetDeviceSelectorTitle()
            }
            self?.onDeviceUnpaired?()
            self?.isDropdownVisible.accept(false)
            self?.deviceDropdownView = nil
        }
        deviceDropdownView = dropdown
        guard let window = UIWindowHelper.currentWindow else { return }
        dropdown.show(from: deviceSelectorButton, in: window)
    }

    private func dismissDeviceDropdown() {
        deviceDropdownView?.dismiss()
    }

    // MARK: - 音效/音量处理

    private func handleEffectModeChanged(_ mode: AudioEffectMode) {
        let jlMode = mode.jlModeValue
        guard let assistManager = BleManager.shared.assistManager else { return }
        assistManager.mCmdManager.mSystemEQ.cmdSetSystemEQ(JL_EQMode(rawValue: jlMode) ?? .NORMAL, params: nil)
    }

    private func handleAudioEffectNextButtonTapped() {
        onAudioEffectSettingsRequested?()
    }

    private func handleVolumeChanged(_ volume: Int) {
        guard let deviceModel = BleManager.shared.deviceModel else { return }
        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 音量设置入口: ui=\(volume) sync=\(deviceModel.isSyncVoice) current=\(deviceModel.currentVol) max=\(deviceModel.maxVol) media=\(deviceModel.mediaVol) call=\(deviceModel.callVol)")
        let maxVol = max(1, Int(deviceModel.maxVol))
        let deviceVolume = Int(max(0, min(100, volume)) * maxVol / 100)
        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 音量换算: ui=\(volume) max=\(maxVol) device=\(deviceVolume)")
        setDeviceVolume(deviceVolume, deviceModel: deviceModel)
    }

    private func setDeviceVolume(_ volume: Int, deviceModel: JLModel_Device) {
        guard BleManager.shared.assistManager != nil else { return }
        let currentVol = UInt8(min(UInt(deviceModel.maxVol), UInt(volume)))
        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 音量命令下发: request=\(volume) clamped=\(currentVol) modelBefore=(current:\(deviceModel.currentVol), media:\(deviceModel.mediaVol), call:\(deviceModel.callVol), max:\(deviceModel.maxVol))")
        BleManager.shared.currentDevice?.mCmdManager.mSystemVolume.cmdSetSystemVolume(currentVol) { _, _, _ in }
    }

    // MARK: - 公共方法

    /// 取消所有功能激活（从子页面返回时调用）
    func deactivateAllFeatures() {
        functionCardVM.deactivateAll()
    }

    func refreshDeviceInfo() {
        productView.updateBatteryInfo()
        refreshVolumeDisplay()
        if let device = BleManager.shared.currentDevice {
            updateButtonTitle(BleManager.displayName(for: device))
        }
    }

    func refreshDeviceList() {
        deviceDropdownView?.refreshDeviceList()
    }

    private func refreshVolumeDisplay() {
        guard let deviceModel = BleManager.shared.deviceModel else {
            volumeSetView.setMaxVolume(100)
            volumeSetView.setVolume(50)
            return
        }
        let maxVol = max(1, deviceModel.maxVol)
        let displayVolume = Int(min(100, Int(deviceModel.currentVol) * 100 / Int(maxVol)))
        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 音量刷新(设备): deviceCurrent=\(deviceModel.currentVol) max=\(maxVol) display=\(displayVolume) media=\(deviceModel.mediaVol) call=\(deviceModel.callVol)")
        volumeSetView.setMaxVolume(100)
        volumeSetView.setVolume(displayVolume)
    }

    func setDeviceSelectorTitle(_ title: String) { updateButtonTitle(title) }
    func resetDeviceSelectorTitle() { updateButtonTitle(R.string.localizable.jlaiGlasses()) }

    private func updateButtonTitle(_ title: String) {
        deviceSelectorButton.setTitle(title, for: .normal)
        deviceSelectorButton.setTitleColor(.eHex("#000000", alpha: 0.9), for: .normal)
        deviceSelectorButton.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        let arrowImage = R.image.glasses_icon_down()?.withRenderingMode(.alwaysTemplate)
        deviceSelectorButton.setImage(arrowImage, for: .normal)
        deviceSelectorButton.tintColor = .eHex("#000000", alpha: 0.9)
        deviceSelectorButton.semanticContentAttribute = .forceRightToLeft
        // 此方法会在 initUI 阶段被调用，此时本视图尚未加入父视图且尺寸为 0。
        // 直接 layoutIfNeeded 会触发 0×0 布局，使内部 12pt 内边距等约束不可满足并被系统永久断开，
        // 因此只标记待布局，等真实尺寸确定后的下一轮布局再刷新。
        deviceSelectorButton.setNeedsLayout()
    }

    func setAudioEffectMode(_ mode: AudioEffectMode) { audioEffectView.setEffectMode(mode) }
    func setVolume(_ volume: Int) { volumeSetView.setVolume(volume) }
    func updateBattery() { productView.updateBatteryInfo() }

    // MARK: - 电量监听

    private func startBatteryMonitoring() {
        BleManager.shared.activeDeviceObservable
            .subscribe(onNext: { [weak self] _ in
                self?.productView.updateBatteryInfo()
            })
            .disposed(by: disposeBag)

        BleManager.shared.connectionStateObservable
            .filter { $0.status == .paired }
            .subscribe(onNext: { [weak self] _ in
                self?.productView.updateBatteryInfo()
            })
            .disposed(by: disposeBag)

        BleManager.shared.deviceInfoReadyObservable
            .subscribe(onNext: { [weak self] _ in
                self?.refreshVolumeDisplay()
                self?.setupEQModeObserver()
                self?.refreshAudioEffectMode()
                self?.functionCardVM.refreshDeviceStatus()
                self?.setupDeviceInitViewModel()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 连接状态更新

    func updateConnectionState(isConnected: Bool) {
        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 更新连接状态: \(isConnected)")
        productView.setConnectState(isConnected: isConnected)
        if isConnected { functionCardVM.refreshDeviceStatus() }
        audioEffectView.setConnectState(isConnected: isConnected)
        volumeSetView.setConnectState(isConnected: isConnected)
        recordingCardView.updateConnectionState(isConnected: isConnected)
        featureCollectionView.alpha = isConnected ? 1.0 : 0.4
        featureCollectionView.isUserInteractionEnabled = isConnected

        // 设备断开时清理单例
        if !isConnected {
            GlassesDeviceInitViewModel.shared.cleanup()
            DeviceAudioRecordService.shared.reset()
            DeviceVideoRecordService.shared.reset()
        }
    }

    // MARK: - 音效监听

    private var eqModeObserver: NSKeyValueObservation?

    private func setupEQModeObserver() {
        guard let assistManager = BleManager.shared.assistManager else { return }
        let systemEQ = assistManager.mCmdManager.mSystemEQ
        eqModeObserver = systemEQ.observe(\.eqMode, options: [.new, .old]) { [weak self] systemEQ, change in
            let newMode = systemEQ.eqMode.rawValue
            guard newMode != change.oldValue?.rawValue ?? 0 else { return }
            DispatchQueue.main.async {
                self?.audioEffectView.setEffectMode(AudioEffectMode.from(jlMode: newMode))
            }
        }
    }

    // MARK: - 功能卡片交互

    private func handleRecordingCardTapped() {
        switch functionCardVM.recordingState.value {
        case .idle:
            // 检查是否已忽略过录音提示
            let mobile = AccountInfoCache.shared.lastLoginMobile
            if DevRecordingTipManager.shared.hasIgnoredTips(for: mobile) {
                functionCardVM.startRecording()
            } else {
                showRecordingTipAlert()
            }
        default:         break
        }
    }

    /// 展示录音模式提示弹窗
    private func showRecordingTipAlert() {
        let alert = DevRecordingTipAlertView()

        alert.setDescriptions(
            liveTitle: R.string.localizable.onSiteRecording(),
            liveDesc: R.string.localizable.recordsAmbientSoundFromFaceToFaceConversationsAndSmallMeetingsWhenRecordingStartsWithoutActiveCallOnSiteRecordingActivatesAutomatically(),
            callTitle: R.string.localizable.phoneCallRecording(),
            callDesc: R.string.localizable.recordsSystemCallsAndVoIPCallsEGFeishuWeChatWhenRecordingStartsDuringActiveCallPhoneCallRecordingActivatesAutomatically(),
            startTitle: R.string.localizable.startRecording()
        )

        alert.onStartRecording = { [weak self] shouldNotRemindAgain in
            guard let self = self else { return }
            if shouldNotRemindAgain {
                let mobile = AccountInfoCache.shared.lastLoginMobile
                DevRecordingTipManager.shared.markIgnored(for: mobile)
            }
            self.functionCardVM.startRecording()
        }
        alert.onDismiss = {
            JLLogManager.logLevel(.DEBUG, content: "录音提示页 - 用户关闭提示")
        }
        alert.show()
    }

    private func handleRecordingStopTapped() { functionCardVM.stopRecording() }

    private func refreshAudioEffectMode() {
        guard let assistManager = BleManager.shared.assistManager else { return }
        let currentMode = assistManager.mCmdManager.mSystemEQ.eqMode.rawValue
        audioEffectView.setEffectMode(AudioEffectMode.from(jlMode: currentMode))
    }

    /// 设备信息就绪后调用 —— 通过单例 rebind + 首次绑定时建立订阅
    private func setupDeviceInitViewModel() {
        guard let manager = BleManager.shared.assistManager?.mCmdManager else {
            JLLogManager.logLevel(.WARN, content: "[GlassesInfoView] assistManager 未就绪，跳过设备初始化绑定")
            return
        }

        // 单例 rebind（内部自动清理旧状态并重建 AVManager）
        GlassesDeviceInitViewModel.shared.rebind(manager)

        // 功能卡片 VM 绑定到单例（首次建立订阅，后续 rebind 自动生效）
        functionCardVM.bindDeviceInit()

        // 同步设备侧真实的录音 / 录像状态（App 冷启、后台回前台场景）
        DeviceAudioRecordService.shared.syncWithDevice()
        DeviceVideoRecordService.shared.syncWithDevice()

        JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 设备初始化单例已 rebind")
    }

    func cleanup() {
        eqModeObserver?.invalidate()
        eqModeObserver = nil
        GlassesDeviceInitViewModel.shared.cleanup()
    }

    // MARK: - 翻译类型选择弹窗

    private func showTranslateTypePicker() {
        let picker = SelectTranslateTypeView()
        picker.onSelectType = { [weak self] type in
            JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 翻译类型选中: \(type)")
            switch type {
            case .faceToFace:
                self?.onTranslationSceneSelected?(.faceToFace)
            case .simultaneous:
                self?.onTranslationSceneSelected?(.simultaneous)
            }
        }
        picker.onDismiss = {
            JLLogManager.logLevel(.DEBUG, content: "[GlassesInfoView] 翻译类型弹窗关闭")
        }
        picker.show()
    }
}
