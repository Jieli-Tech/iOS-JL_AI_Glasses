//
//  GlassesRecordingCardView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import SnapKit
import RswiftResources
import JLLogHelper

/// 录音功能卡片（独立全宽组件，与音量区同级）
final class GlassesRecordingCardView: BaseView {

    // MARK: - 回调

    /// 录音卡片点击回调
    var onCardTapped: (() -> Void)?
    /// 停止按钮点击回调
    var onStopTapped: (() -> Void)?

    // MARK: - ViewModel

    private var viewModel: GlassesFeatureCardViewModel?

    // MARK: - 子视图

    /// 白色圆角容器
    private lazy var containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        view.layer.masksToBounds = true
        return view
    }()

    // MARK: 默认态视图

    private lazy var defaultStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 12
        stack.alignment = .center
        return stack
    }()

    /// 图标圆形背景（蓝色）
    private lazy var iconBackgroundView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.17)
        view.layer.cornerRadius = 24
        view.layer.masksToBounds = true
        return view
    }()

    /// 图标
    private lazy var iconImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleToFill
        imgv.image = UIImage(named: R.image.glasses_icon_play.name, in: R.image.glasses_icon_play.bundle, compatibleWith: nil)?.withRenderingMode(.alwaysTemplate)
        imgv.tintColor = UIColor.eHex("#3D9AFF")
        return imgv
    }()

    /// 标题 "AI录音"
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.aiRecording()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return label
    }()

    // MARK: 录音态视图

    /// 录音态容器（替代 UIStackView，用 SnapKit 精确布局）
    private lazy var recordingContainerView: UIView = {
        return UIView()
    }()

    /// 计时器标签 (04:32)
    private lazy var timerLabel: UILabel = {
        let label = UILabel()
        label.text = "00:00"
        label.font = UIFont(name: "PingFangSC-Medium", size: 20)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return label
    }()

    /// 状态副标题 "现场录音"
    private lazy var statusLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.recordingInProgress()
        label.font = UIFont(name: "PingFangSC-Medium", size: 10)
        label.textColor = UIColor.eHex("#000000", alpha: 0.5)
        return label
    }()

    /// 停止按钮（红色圆形）
    private lazy var stopButton: UIButton = {
        let btn = UIButton()
        btn.backgroundColor = UIColor.eHex("#F9564D", alpha: 0.2)
        btn.layer.cornerRadius = 24
        btn.layer.masksToBounds = true
        return btn
    }()

    /// 停止图标（内部红色方块，cornerRadius 2）
    private lazy var stopIconView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#F9564D")
        view.layer.cornerRadius = 2
        view.layer.masksToBounds = true
        view.isUserInteractionEnabled = false
        return view
    }()

    // MARK: - 脉冲动画

    private var pulseAnimation: CABasicAnimation?

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        setupUI()
        setupConstraints()
        setupGesture()
    }

    // MARK: - UI 设置

    private func setupUI() {
        addSubview(containerView)

        // 默认态
        iconBackgroundView.addSubview(iconImageView)
        defaultStackView.addArrangedSubview(iconBackgroundView)
        defaultStackView.addArrangedSubview(titleLabel)
        containerView.addSubview(defaultStackView)

        // 录音态（全部加入 recordingContainerView）
        recordingContainerView.addSubview(timerLabel)
        recordingContainerView.addSubview(statusLabel)
        stopButton.addSubview(stopIconView)
        recordingContainerView.addSubview(stopButton)
        containerView.addSubview(recordingContainerView)

        // 初始隐藏录音态
        recordingContainerView.isHidden = true

        setupAccessibility()
    }

    // MARK: - 无障碍

    /// 录音态整卡不可点，需把停止按钮暴露为独立无障碍元素
    private func setupAccessibility() {
        stopButton.accessibilityIdentifier = "recordingStopButton"
        stopButton.accessibilityLabel = R.string.localizable.stopRecording()
        stopButton.accessibilityTraits = .button
        refreshAccessibility(for: .idle)
    }

    /// 按状态切换整卡的无障碍形态
    ///
    /// 待机态整卡是一个按钮（激活即开始录音）；录音态整卡退化为容器，
    /// 让内部的停止按钮成为独立可访问元素。
    private func refreshAccessibility(for state: RecordingState) {
        switch state {
        case .idle, .paused:
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityIdentifier = "recordingCard"
            accessibilityLabel = R.string.localizable.aiRecording()
        case .recording:
            isAccessibilityElement = false
            accessibilityIdentifier = nil
            accessibilityLabel = nil
        }
    }

    override func accessibilityActivate() -> Bool {
        guard isUserInteractionEnabled, !recordingContainerView.isHidden else { return false }
        onCardTapped?()
        return true
    }

    private func setupConstraints() {
        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview().priority(999)
        }

        // 默认态约束
        defaultStackView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.top.greaterThanOrEqualToSuperview().offset(8).priority(999)
            make.bottom.lessThanOrEqualToSuperview().offset(-8).priority(999)
            make.centerY.equalToSuperview()
        }

        iconBackgroundView.snp.makeConstraints { make in
            make.width.height.equalTo(48)
        }

        iconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(48)
        }

        // 录音态容器约束
        recordingContainerView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.top.bottom.equalToSuperview()
        }

        // 计时器标签
        timerLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(10)
            make.width.equalTo(100)
            make.left.equalToSuperview()
        }

        // 状态副标题
        statusLabel.snp.makeConstraints { make in
            make.top.equalTo(timerLabel.snp.bottom).offset(2)
            make.left.equalToSuperview()
            make.bottom.equalToSuperview().offset(-10)
        }

        // 停止按钮
        stopButton.snp.makeConstraints { make in
            make.left.equalTo(timerLabel.snp.right)
            make.right.lessThanOrEqualToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(48)
        }

        // 停止图标
        stopIconView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(16)
        }
    }

    private func setupGesture() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleCardTap))
        containerView.addGestureRecognizer(tap)
        containerView.isUserInteractionEnabled = true

        stopButton.addTarget(self, action: #selector(handleStopTap), for: .touchUpInside)
    }

    // MARK: - 手势处理

    @objc private func handleCardTap() {
        onCardTapped?()
    }

    @objc private func handleStopTap() {
        onStopTapped?()
    }

    // MARK: - 绑定 ViewModel

    /// 绑定 ViewModel 并订阅状态变化
    func bindViewModel(_ viewModel: GlassesFeatureCardViewModel) {
        self.viewModel = viewModel

        // 订阅录音状态
        viewModel.recordingState
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                self?.updateUI(for: state)
            })
            .disposed(by: disposeBag)

        // 订阅计时器
        viewModel.timerDisplay
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] display in
                self?.timerLabel.text = display
            })
            .disposed(by: disposeBag)

        // 订阅全局互斥（其他功能激活时禁用自己）
        viewModel.activeFunction
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] activeFunc in
                let disabled = (activeFunc != nil && activeFunc != .recording)
                self?.isFunctionBlocked = disabled
                self?.refreshEnabledState()
            })
            .disposed(by: disposeBag)

        // 订阅设备能力（不支持录音文件功能时置灰）
        viewModel.isRecordSupported
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] supported in
                self?.isRecordSupported = supported
                self?.refreshEnabledState()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 可用状态

    /// 是否被其他功能互斥禁用
    private var isFunctionBlocked = false

    /// 设备是否支持录音文件功能
    private var isRecordSupported = true

    /// 设备连接状态
    private var isDeviceConnected = true

    /// 统一刷新可交互状态与置灰表现
    private func refreshEnabledState() {
        let enabled = isDeviceConnected && isRecordSupported && !isFunctionBlocked
        containerView.alpha = enabled ? 1.0 : 0.4
        isUserInteractionEnabled = enabled
    }

    // MARK: - UI 更新

    private func updateUI(for state: RecordingState) {
        refreshAccessibility(for: state)
        switch state {
        case .idle:
            defaultStackView.isHidden = false
            recordingContainerView.isHidden = true
            titleLabel.text = R.string.localizable.aiRecording()
            stopPulseAnimation()
            iconBackgroundView.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.17)

        case .recording:
            UIView.transition(
                with: containerView,
                duration: 0.25,
                options: .transitionCrossDissolve,
                animations: {
                    self.defaultStackView.isHidden = true
                    self.recordingContainerView.isHidden = false
                },
                completion: nil
            )
            stopPulseAnimation()
            startPulseAnimation(on: stopButton, color: UIColor.eHex("#F9564D", alpha: 0.35))

        case .paused:
            UIView.transition(
                with: containerView,
                duration: 0.25,
                options: .transitionCrossDissolve,
                animations: {
                    self.defaultStackView.isHidden = false
                    self.recordingContainerView.isHidden = true
                },
                completion: nil
            )
            titleLabel.text = R.string.localizable.paused()
            stopPulseAnimation()
            iconBackgroundView.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        }
    }

    // MARK: - 脉冲动画

    private func startPulseAnimation(on view: UIView, color: UIColor) {
        stopPulseAnimation()
        let animation = CABasicAnimation(keyPath: "backgroundColor")
        animation.fromValue = color.cgColor
        animation.toValue = color.withAlphaComponent(color.cgColor.alpha * 0.3).cgColor
        animation.duration = 1.0
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        view.layer.add(animation, forKey: "pulse")
        pulseAnimation = animation
    }

    private func stopPulseAnimation() {
        iconBackgroundView.layer.removeAnimation(forKey: "pulse")
        stopButton.layer.removeAnimation(forKey: "pulse")
        pulseAnimation = nil
    }

    // MARK: - 连接状态

    /// 更新连接状态
    func updateConnectionState(isConnected: Bool) {
        isDeviceConnected = isConnected
        refreshEnabledState()
    }
}
