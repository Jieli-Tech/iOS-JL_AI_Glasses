//
//  VolumeDetailViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit
import RxSwift
import RxCocoa

/// 音量详情设置页面
/// 展示系统音量、通话音量、媒体音量三项调节
final class VolumeDetailViewController: BaseViewController {

    // MARK: - 属性

    private lazy var mSystemVolume: JL_SystemVolume? = {
        BleManager.shared.currentDevice?.mCmdManager.mSystemVolume
    }()

    /// 各音量卡片的引用
    private var systemVolumeCard: VolumeCardView?
    private var callVolumeCard: VolumeCardView?
    private var mediaVolumeCard: VolumeCardView?

    // MARK: - 子视图

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.alwaysBounceVertical = true
        return sv
    }()

    private let contentStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.distribution = .fill
        return stack
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        setupVolumeCards()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
        loadCurrentVolumes()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
    }

    // MARK: - 导航栏

    private func setupNavigation() {
        navigationView.title = R.string.localizable.glassesSound()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")

        view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        scrollView.addSubview(contentStackView)
        contentStackView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().offset(-20)
            make.width.equalTo(scrollView.frameLayoutGuide.snp.width).offset(-24)
        }
    }

    // MARK: - 音量卡片

    private func setupVolumeCards() {
        // 系统音量 - 始终显示
        let systemCard = VolumeCardView(title: R.string.localizable.systemVolume())
        systemCard.onVolumeChanged = { [weak self] volume in
            self?.handleSystemVolumeChanged(volume)
        }
        contentStackView.addArrangedSubview(systemCard)
        systemVolumeCard = systemCard

        // 通话音量 - 多通道时显示
        if mSystemVolume?.supportMultiChannelVolume == true {
            let callCard = VolumeCardView(title: R.string.localizable.callVolume())
            callCard.onVolumeChanged = { [weak self] volume in
                self?.handleCallVolumeChanged(volume)
            }
            contentStackView.addArrangedSubview(callCard)
            callVolumeCard = callCard
        }

        // 媒体音量 - 多通道时显示
        if mSystemVolume?.supportMultiChannelVolume == true {
            let mediaCard = VolumeCardView(title: R.string.localizable.mediaVolume())
            mediaCard.onVolumeChanged = { [weak self] volume in
                self?.handleMediaVolumeChanged(volume)
            }
            contentStackView.addArrangedSubview(mediaCard)
            mediaVolumeCard = mediaCard
        }
    }

    // MARK: - 加载当前音量

    private func loadCurrentVolumes() {
        guard let deviceModel = BleManager.shared.deviceModel else { return }

        let maxVol = max(1, Int(deviceModel.maxVol))
        let systemDisplay = displayValue(fromDeviceValue: deviceModel.currentVol, maxVol: maxVol)
        let mediaDisplay = displayValue(fromDeviceValue: deviceModel.mediaVol, maxVol: maxVol)
        let callDisplay = displayValue(fromDeviceValue: deviceModel.callVol, maxVol: maxVol)
        JLLogManager.logLevel(.DEBUG, content: "[VolumeDetail] 加载音量: model=(current:\(deviceModel.currentVol), media:\(deviceModel.mediaVol), call:\(deviceModel.callVol), max:\(maxVol)) display=(system:\(systemDisplay), media:\(mediaDisplay), call:\(callDisplay)) supportMulti=\(mSystemVolume?.supportMultiChannelVolume == true)")
        systemVolumeCard?.setVolume(systemDisplay)
        mediaVolumeCard?.setVolume(mediaDisplay)
        callVolumeCard?.setVolume(callDisplay)
    }

    // MARK: - 音量变更处理

    private func handleSystemVolumeChanged(_ volume: Int) {
        guard let systemVolume = mSystemVolume else { return }
        let deviceValue = deviceValue(fromDisplayValue: volume)
        JLLogManager.logLevel(.DEBUG, content: "[VolumeDetail] 设置系统音量: ui=\(volume) send=\(deviceValue) modelBefore=(current:\(BleManager.shared.deviceModel?.currentVol ?? 0), media:\(BleManager.shared.deviceModel?.mediaVol ?? 0), call:\(BleManager.shared.deviceModel?.callVol ?? 0), max:\(BleManager.shared.deviceModel?.maxVol ?? 0))")
        systemVolume.cmdSetSystemVolume(deviceValue)
    }

    private func handleCallVolumeChanged(_ volume: Int) {
        guard let systemVolume = mSystemVolume,
              systemVolume.supportMultiChannelVolume else { return }
        let deviceValue = deviceValue(fromDisplayValue: volume)
        JLLogManager.logLevel(.DEBUG, content: "[VolumeDetail] 设置通话音量: ui=\(volume) send=\(deviceValue) modelBefore=(current:\(BleManager.shared.deviceModel?.currentVol ?? 0), media:\(BleManager.shared.deviceModel?.mediaVol ?? 0), call:\(BleManager.shared.deviceModel?.callVol ?? 0), max:\(BleManager.shared.deviceModel?.maxVol ?? 0))")
        systemVolume.cmdSetCall(deviceValue)
    }

    private func handleMediaVolumeChanged(_ volume: Int) {
        guard let systemVolume = mSystemVolume,
              systemVolume.supportMultiChannelVolume else { return }
        let deviceValue = deviceValue(fromDisplayValue: volume)
        JLLogManager.logLevel(.DEBUG, content: "[VolumeDetail] 设置媒体音量: ui=\(volume) send=\(deviceValue) modelBefore=(current:\(BleManager.shared.deviceModel?.currentVol ?? 0), media:\(BleManager.shared.deviceModel?.mediaVol ?? 0), call:\(BleManager.shared.deviceModel?.callVol ?? 0), max:\(BleManager.shared.deviceModel?.maxVol ?? 0))")
        systemVolume.cmdSetMediaVolume(deviceValue)
    }

    private func displayValue(fromDeviceValue deviceValue: UInt, maxVol: Int) -> Int {
        let clampedMax = max(1, maxVol)
        return Int(min(100, Int(deviceValue) * 100 / clampedMax))
    }

    private func deviceValue(fromDisplayValue displayValue: Int) -> UInt8 {
        let maxVol = max(1, Int(BleManager.shared.deviceModel?.maxVol ?? 100))
        let clampedDisplay = max(0, min(100, displayValue))
        let scaledValue = clampedDisplay * maxVol / 100
        return UInt8(max(0, min(255, scaledValue)))
    }

    // MARK: - 公共方法

    /// 刷新多通道显示状态（在设备配置更新后调用）
    func refreshMultiChannelState() {
        mSystemVolume = BleManager.shared.currentDevice?.mCmdManager.mSystemVolume
        // 清除旧卡片
        contentStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        systemVolumeCard = nil
        callVolumeCard = nil
        mediaVolumeCard = nil
        setupVolumeCards()
        loadCurrentVolumes()
    }
}

// MARK: - 音量卡片组件

/// 音量卡片视图（白色圆角背景 + 标题 + 滑块）
private final class VolumeCardView: BaseView {

    // MARK: - 回调
    var onVolumeChanged: ((Int) -> Void)?

    // MARK: - 属性
    private var currentVolume: Int = 50

    // MARK: - 子视图

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.7)
        return label
    }()

    private let volumeSlider: CustomHeightSlider = {
        let slider = CustomHeightSlider()
        slider.minimumValue = 0
        slider.maximumValue = 100
        slider.value = 50
        slider.minimumTrackTintColor = .eHex("#3D9AFF")
        slider.maximumTrackTintColor = .eHex("#E7E7E7")
        slider.trackHeight = 20.0
        slider.trackCornerRadius = 2.0
        // 使用白色竖线作为滑块图标
        let thumbImage = createThumbIndicator(width: 2, height: 20)
        slider.setThumbImage(thumbImage, for: .normal)
        return slider
    }()

    // MARK: - 初始化

    init(title: String) {
        super.init()
        titleLabel.text = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - UI

    override func initUI() {
        super.initUI()
        backgroundColor = .white
        layer.cornerRadius = 8
        layer.masksToBounds = true

        addSubview(titleLabel)
        addSubview(volumeSlider)

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.left.equalToSuperview().inset(16)
        }

        volumeSlider.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(20)
            make.bottom.equalToSuperview().offset(-24)
        }

        volumeSlider.addTarget(self, action: #selector(sliderValueChanged(_:)), for: .valueChanged)
        volumeSlider.addTarget(self, action: #selector(sliderTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    // MARK: - 滑块事件

    @objc private func sliderValueChanged(_ sender: UISlider) {
        currentVolume = Int(sender.value)
    }

    @objc private func sliderTouchUp(_ sender: UISlider) {
        onVolumeChanged?(currentVolume)
    }

    // MARK: - 公共方法

    func setVolume(_ volume: Int) {
        let clamped = max(0, min(100, volume))
        currentVolume = clamped
        volumeSlider.value = Float(clamped)
    }

    func getVolume() -> Int {
        return currentVolume
    }
}

// MARK: - 滑块指示器工具

/// 创建滑块拇指指示器图片（垂直白色线条）
private func createThumbIndicator(width: CGFloat, height: CGFloat) -> UIImage? {
    let size = CGSize(width: width + 8, height: height) // 给触摸区域留出一些 padding
    UIGraphicsBeginImageContextWithOptions(size, false, UIWindowHelper.screenScale)
    defer { UIGraphicsEndImageContext() }

    guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

    // 绘制白色竖线（拇指指示器），位于居中位置
    ctx.setFillColor(UIColor.white.cgColor)
    let indicatorRect = CGRect(x: (size.width - width) / 2, y: 4, width: width, height: height - 8)
    let path = UIBezierPath(roundedRect: indicatorRect, cornerRadius: width / 2)
    path.fill()

    return UIGraphicsGetImageFromCurrentImageContext()
}
