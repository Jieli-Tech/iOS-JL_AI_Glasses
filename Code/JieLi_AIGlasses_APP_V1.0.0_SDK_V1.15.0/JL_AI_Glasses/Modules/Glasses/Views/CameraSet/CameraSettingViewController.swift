//
//  CameraSettingViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper

/// 相机设置页面
/// 当前功能：视频录制时长设置
final class CameraSettingViewController: BaseViewController {

    // MARK: - 录像时长选项

    fileprivate struct DurationOption {
        /// 最长录制时长（秒）
        let maxDurationSeconds: UInt32
        let displayText: String
    }

    private let durationOptions: [DurationOption] = [
        DurationOption(maxDurationSeconds: 15, displayText: "15s"),
        DurationOption(maxDurationSeconds: 30, displayText: "30s"),
        DurationOption(maxDurationSeconds: 60, displayText: "60s"),
        DurationOption(maxDurationSeconds: 180, displayText: "3min"),
        DurationOption(maxDurationSeconds: 540, displayText: "9min")
    ]

    /// 当前选中的时长索引
    private var selectedIndexRelay = BehaviorRelay<Int>(value: 1) // 默认 30s

    // MARK: - AV Control Manager

    private lazy var avControlManager: JLAVControlManager? = {
        guard let cmdManager = BleManager.shared.currentDevice?.mCmdManager else { return nil }
        return JLAVControlManager.sharedManager(withManager: cmdManager)
    }()

    // MARK: - 子视图

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.alwaysBounceVertical = true
        return sv
    }()

    /// 视频录制时长卡片
    private let durationCardView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        return view
    }()

    private let durationTitleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.videoRecordingDuration()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .eHex("#242424")
        return label
    }()

    private let durationValueLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 14)
            ?? UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.textAlignment = .center
        return label
    }()

    private let arrowImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_next()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        setupBindings()
        loadCurrentConfig()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
    }

    // MARK: - 导航栏

    private func setupNavigation() {
        navigationView.title = R.string.localizable.camera()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")

        view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        scrollView.addSubview(durationCardView)
        durationCardView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().offset(-20)
        }

        durationCardView.addSubview(durationTitleLabel)
        durationCardView.addSubview(arrowImageView)
        durationCardView.addSubview(durationValueLabel)

        durationTitleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
            make.top.bottom.equalToSuperview().inset(18)
        }

        arrowImageView.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        durationValueLabel.snp.makeConstraints { make in
            make.right.equalTo(arrowImageView.snp.left).offset(-4)
            make.centerY.equalToSuperview()
        }

        // 点击手势
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(durationCardTapped))
        durationCardView.addGestureRecognizer(tapGesture)
    }

    // MARK: - 绑定

    private func setupBindings() {
        selectedIndexRelay
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] index in
                self?.updateDurationDisplay(index: index)
            })
            .disposed(by: disposeBag)
    }

    private func updateDurationDisplay(index: Int) {
        guard index < durationOptions.count else { return }
        durationValueLabel.text = durationOptions[index].displayText
    }

    // MARK: - 设备配置读写

    private func loadCurrentConfig() {
        guard let av = avControlManager else {
            JLLogManager.logLevel(.DEBUG, content: "[CameraSet] 设备未连接，使用默认时长")
            return
        }

        av.getVideoRecordConfig { [weak self] status, _, data in
            guard let self = self,
                  let data = data,
                  let config = JLAVVideoRecordConfig.parse(fromLTVData: data) else {
                JLLogManager.logLevel(.DEBUG, content: "[CameraSet] 读取录像配置失败")
                return
            }
            let index = self.findIndex(for: config.maxDuration)
            DispatchQueue.main.async {
                self.selectedIndexRelay.accept(index)
            }
            JLLogManager.logLevel(.DEBUG,
                content: "[CameraSet] 读取录像配置: min=\(config.minDuration)s, max=\(config.maxDuration)s")
        }
    }

    private func setVideoRecordConfig(index: Int) {
        guard let av = avControlManager else {
            JLLogManager.logLevel(.DEBUG, content: "[CameraSet] 设备未连接，无法设置时长")
            return
        }

        let option = durationOptions[index]
        let config = JLAVVideoRecordConfig()
        config.maxDuration = option.maxDurationSeconds
        // 保留其他配置不变（minDuration / orientation / locationEnabled 不修改）
        // 先读取当前配置再合并设置
        av.getVideoRecordConfig { _, _, data in
            guard let data = data,
                  let current = JLAVVideoRecordConfig.parse(fromLTVData: data) else {
                // 读取失败，直接设置
                av.setVideoRecordConfig(config) { s, _, _ in
                    JLLogManager.logLevel(.DEBUG,
                        content: "[CameraSet] 设置录像时长: \(option.displayText) status=\(s.rawValue)")
                }
                return
            }
            config.minDuration = current.minDuration
            config.orientation = current.orientation
            config.locationEnabled = current.locationEnabled
            av.setVideoRecordConfig(config) { s, _, _ in
                JLLogManager.logLevel(.DEBUG,
                    content: "[CameraSet] 设置录像时长: \(option.displayText) status=\(s.rawValue)")
            }
        }
    }

    private func findIndex(for maxDuration: UInt32) -> Int {
        for (i, opt) in durationOptions.enumerated() {
            if opt.maxDurationSeconds == maxDuration {
                return i
            }
        }
        return 1 // 默认 30s
    }

    // MARK: - 选择弹窗

    @objc private func durationCardTapped() {
        showDurationPicker()
    }

    private func showDurationPicker() {
        let pickerVC = DurationPickerViewController(
            options: durationOptions,
            selectedIndex: selectedIndexRelay.value
        )
        pickerVC.onSelect = { [weak self] index in
            self?.selectedIndexRelay.accept(index)
            self?.setVideoRecordConfig(index: index)
        }
        pickerVC.modalPresentationStyle = .overFullScreen
        pickerVC.modalTransitionStyle = .crossDissolve
        present(pickerVC, animated: true, completion: nil)
    }
}

// MARK: - 时长选择弹窗

/// 视频录制时长选择弹窗（底部弹出）
private final class DurationPickerViewController: UIViewController {

    // MARK: - 回调
    var onSelect: ((Int) -> Void)?

    // MARK: - 数据
    private let options: [CameraSettingViewController.DurationOption]
    private let selectedIndex: Int

    // MARK: - 子视图

    private let overlayView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let sheetView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 16
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.videoRecordingDuration()
        label.font = UIFont(name: "PingFangSC-Medium", size: 16)
            ?? UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        return label
    }()

    private let closeButton: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.icon_close_16(), for: .normal)
        return btn
    }()

    private let optionStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 0
        stack.distribution = .fillEqually
        return stack
    }()

    // MARK: - 初始化

    init(options: [CameraSettingViewController.DurationOption], selectedIndex: Int) {
        self.options = options
        self.selectedIndex = selectedIndex
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupOptions()
        setupGestures()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        animateIn()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .clear

        view.addSubview(overlayView)
        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        view.addSubview(sheetView)
        // 初始位置在屏幕外，动画推入
        sheetView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        let headerView = UIView()
        sheetView.addSubview(headerView)
        headerView.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.height.equalTo(46)
        }

        headerView.addSubview(titleLabel)
        headerView.addSubview(closeButton)

        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        // 分隔线
        let separator = UIView()
        separator.backgroundColor = .eHex("#E5E5E5")
        sheetView.addSubview(separator)
        separator.snp.makeConstraints { make in
            make.top.equalTo(headerView.snp.bottom)
            make.left.right.equalToSuperview()
            make.height.equalTo(0.5)
        }

        sheetView.addSubview(optionStackView)
        optionStackView.snp.makeConstraints { make in
            make.top.equalTo(separator.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-20)
        }
    }

    private func setupOptions() {
        for (index, option) in options.enumerated() {
            let row = createOptionRow(text: option.displayText, isSelected: index == selectedIndex, index: index)
            optionStackView.addArrangedSubview(row)
        }
    }

    private func createOptionRow(text: String, isSelected: Bool, index: Int) -> UIView {
        let container = UIView()

        let label = UILabel()
        label.text = text
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = isSelected ? .eHex("#3D9AFF") : .eHex("#000000", alpha: 0.9)
        container.addSubview(label)

        label.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.left.equalToSuperview()
        }

        if isSelected {
            let checkmark = UIImageView()
            checkmark.image = R.image.login_icon_choose_sel()
            checkmark.contentMode = .scaleAspectFit
            container.addSubview(checkmark)

            checkmark.snp.makeConstraints { make in
                make.right.equalToSuperview()
                make.centerY.equalToSuperview()
                make.width.height.equalTo(24)
            }
        }

        container.snp.makeConstraints { make in
            make.height.equalTo(50)
        }

        // 点击手势
        let tap = UITapGestureRecognizer(target: self, action: #selector(optionTapped(_:)))
        container.tag = index
        container.addGestureRecognizer(tap)
        container.isUserInteractionEnabled = true

        return container
    }

    private func setupGestures() {
        let overlayTap = UITapGestureRecognizer(target: self, action: #selector(dismissPicker))
        overlayView.addGestureRecognizer(overlayTap)

        closeButton.addTarget(self, action: #selector(dismissPicker), for: .touchUpInside)
    }

    // MARK: - 动画

    private func animateIn() {
        // 先将 sheet 移到屏幕外
        sheetView.transform = CGAffineTransform(translationX: 0, y: sheetView.bounds.height)
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.sheetView.transform = .identity
        }
    }

    private func animateOut(completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.sheetView.transform = CGAffineTransform(translationX: 0, y: self.sheetView.bounds.height)
        } completion: { _ in
            completion?()
        }
    }

    // MARK: - 事件

    @objc private func optionTapped(_ sender: UITapGestureRecognizer) {
        guard let index = sender.view?.tag else { return }
        onSelect?(index)
        animateOut { [weak self] in
            self?.dismiss(animated: false)
        }
    }

    @objc private func dismissPicker() {
        animateOut { [weak self] in
            self?.dismiss(animated: false)
        }
    }
}
