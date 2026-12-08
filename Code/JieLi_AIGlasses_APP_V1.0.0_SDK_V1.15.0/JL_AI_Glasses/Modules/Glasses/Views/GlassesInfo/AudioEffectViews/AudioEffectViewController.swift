//
//  AudioEffectViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit
import RxSwift
import RxCocoa

/// 音效设置界面
/// 分为上下两个区域：上方 EQ 模式选择，下方自定义 EQ 调节
class AudioEffectViewController: BaseViewController {

    // MARK: - 属性
    private var currentMode: AudioEffectMode = .normal
    private var eqSliders: [EQSliderView] = []
    private var eqValues: [Float] = []
    private var eqFrequencies: [Int] = []
    private var defaultEQValues: [Float] = []
    private var systemEQ: JL_SystemEQ?
    private var isLoadingEQData = false // 防止循环获取标志

    // MARK: - 子视图

    /// 上方容器视图 - EQ 模式选择
    private let topContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        return view
    }()

    /// 下方容器视图 - 自定义 EQ 调节
    private let bottomContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 12
        return view
    }()

    /// EQ 模式 CollectionView - 使用复用组件
    private lazy var modeCollectionView: EQModeCollectionView = {
        let cv = EQModeCollectionView(
            scrollDirection: .vertical,
            itemSize: CGSize(width: 64, height: 70),
            isScrollEnabled: false
        )
        cv.delegate = self
        return cv
    }()

    /// 自定义区域标题
    private let customTitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        return label
    }()

    /// 重置按钮
    private let resetButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.reset(), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        btn.layer.cornerRadius = 14
        btn.layer.borderWidth = 1
        return btn
    }()

    private let maxLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        label.textColor = .eHex("#878787")
        label.textAlignment = .center
        label.text = "+8"
        return label
    }()

    private let zeroLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        label.textColor = .eHex("#878787")
        label.textAlignment = .center
        label.text = "0"
        return label
    }()

    private let minLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .regular)
        label.textColor = .eHex("#878787")
        label.textAlignment = .center
        label.text = "-8"
        return label
    }()

    /// Slider 容器视图 - 使用 UIScrollView 支持横向滑动
    private let slidersContainerView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.backgroundColor = .clear
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        return scrollView
    }()

    // MARK: - 生命周期
    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        setupBindings()
        loadEQData()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setupEQObserver()
        // 隐藏 TabBar
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        removeEQObserver()
        // 显示 TabBar
        tabBarController?.tabBar.isHidden = false
    }

    // MARK: - 设置导航栏
    private func setupNavigation() {
        navigationView.title = R.string.localizable.soundEffectMode()
    }

    // MARK: - UI 设置
    private func setupUI() {
        view.backgroundColor = .eHex("#F5F6FB")

        view.addSubview(topContainerView)
        view.addSubview(bottomContainerView)

        // 上方容器
        topContainerView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(180)
        }

        topContainerView.addSubview(modeCollectionView)
        modeCollectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(8)
        }

        // 下方容器
        bottomContainerView.snp.makeConstraints { make in
            make.top.equalTo(topContainerView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.bottom).offset(-16)
        }

        bottomContainerView.addSubview(customTitleLabel)
        bottomContainerView.addSubview(resetButton)
        bottomContainerView.addSubview(maxLabel)
        bottomContainerView.addSubview(zeroLabel)
        bottomContainerView.addSubview(minLabel)
        bottomContainerView.addSubview(slidersContainerView)

        customTitleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.top.equalToSuperview().inset(20)
        }

        resetButton.snp.makeConstraints { make in
            make.centerY.equalTo(customTitleLabel)
            make.right.equalToSuperview().inset(16)
            make.width.equalTo(60)
            make.height.equalTo(28)
        }
        maxLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(22)
            make.top.equalTo(slidersContainerView.snp.top)
        }
        zeroLabel.snp.makeConstraints { make in
            make.centerY.equalTo(slidersContainerView.snp.centerY).offset(-10)
            make.centerX.equalTo(maxLabel.snp.centerX)
        }
        minLabel.snp.makeConstraints { make in
            make.centerX.equalTo(zeroLabel.snp.centerX)
            make.bottom.equalTo(slidersContainerView.snp.bottom).offset(-22)
        }

        slidersContainerView.snp.makeConstraints { make in
            make.top.equalTo(customTitleLabel.snp.bottom).offset(20)
            make.right.equalToSuperview().inset(16)
            make.left.equalTo(maxLabel.snp.right).offset(8)
            make.height.equalTo(356)
            make.bottom.equalToSuperview().offset(-16)
        }

        updateResetButtonState()
    }

    // MARK: - 绑定
    private func setupBindings() {
        resetButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.handleResetButtonTapped()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - EQ 数据加载
    private func loadEQData() {
        guard let assistManager = BleManager.shared.assistManager else {
            JLLogManager.logLevel(.ERROR, content: "[AudioEffectViewController] 获取 assistManager 失败")
            return
        }

        systemEQ = assistManager.mCmdManager.mSystemEQ

        // 查询当前 EQ 设置
        systemEQ?.cmdGet { [weak self] status, model in
            guard let self = self, status == .success, let model = model else { return }

            DispatchQueue.main.async {
                self.currentMode = AudioEffectMode.from(jlMode: model.eqMode.rawValue)

                // 获取 EQ 参数
                self.eqValues = model.eqArray.compactMap { Float(truncating: $0 as! NSNumber) }
                self.defaultEQValues = self.eqValues

                // 获取频率数组
                self.eqFrequencies = model.eqFrequencyArray.compactMap { Int(truncating: $0 as! NSNumber) }

                JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] EQ 数据加载: 模式=\(self.currentMode.title), 数量=\(self.eqValues.count), 频率=\(self.eqFrequencies)")

                self.modeCollectionView.setSelectedMode(self.currentMode, animated: false)
                self.updateCustomView()
            }
        }
    }

    // MARK: - 从设备加载 EQ 数据
    private func loadEQDataFromDevice() {
        // 防止循环获取
        guard !isLoadingEQData, let systemEQ = systemEQ else { return }
        isLoadingEQData = true

        systemEQ.cmdGet { [weak self] status, model in
            guard let self = self else {
                self?.isLoadingEQData = false
                return
            }

            defer { self.isLoadingEQData = false }

            guard status == .success, let model = model else { return }

            DispatchQueue.main.async {
                // 获取 EQ 参数
                self.eqValues = model.eqArray.compactMap { Float(truncating: $0 as! NSNumber) }

                // 获取频率数组
                self.eqFrequencies = model.eqFrequencyArray.compactMap { Int(truncating: $0 as! NSNumber) }

                JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] 从设备获取 EQ 数据: 数量=\(self.eqValues.count), 值=\(self.eqValues)")

                // 更新 Slider 显示
                self.updateSlidersValue()
            }
        }
    }

    // MARK: - EQ 监听
    private var eqModeObserver: NSKeyValueObservation?

    private func setupEQObserver() {
        guard let systemEQ = systemEQ else { return }

        // 监听 EQ 模式变化
        eqModeObserver = systemEQ.observe(\.eqMode, options: [.new]) { [weak self] (systemEQ: JL_SystemEQ, change: NSKeyValueObservedChange<JL_EQMode>) in
            guard let self = self else { return }

            // 如果正在加载数据，跳过此次更新
            guard !self.isLoadingEQData else { return }

            let newMode = systemEQ.eqMode.rawValue

            DispatchQueue.main.async {
                self.currentMode = AudioEffectMode.from(jlMode: newMode)
                self.modeCollectionView.setSelectedMode(self.currentMode, animated: true)
                self.updateCustomView()

                // 当切换到非自定义模式时，从设备获取最新的EQ参数并更新Slider
                if self.currentMode != .custom {
                    self.loadEQDataFromDevice()
                }

                JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] EQ 模式变化: \(self.currentMode.title)")
            }
        }
    }

    private func removeEQObserver() {
        eqModeObserver?.invalidate()
        eqModeObserver = nil
    }

    // MARK: - 更新自定义区域
    private func updateCustomView() {
        // 更新标题
        customTitleLabel.text = currentMode.title

        // 更新重置按钮状态
        updateResetButtonState()

        // 创建或更新 Slider
        setupSliders()
    }

    private func updateResetButtonState() {
        let isCustom = currentMode == .custom
        resetButton.isEnabled = isCustom
        resetButton.alpha = isCustom ? 1.0 : 0.5

        if isCustom {
            resetButton.setTitleColor(.eHex("#000000", alpha: 0.9), for: .normal)
            resetButton.layer.borderColor = UIColor.eHex("#C1C1C1").cgColor
            resetButton.backgroundColor = .white
        } else {
            resetButton.setTitleColor(.eHex("#999999"), for: .normal)
            resetButton.layer.borderColor = UIColor.eHex("#E5E5E5").cgColor
            resetButton.backgroundColor = .eHex("#F5F6FB")
        }
    }

    // MARK: - Slider 设置
    private func setupSliders() {
        // 清除旧的 Slider 和内容视图
        eqSliders.forEach { $0.removeFromSuperview() }
        eqSliders.removeAll()
        slidersContainerView.subviews.forEach { $0.removeFromSuperview() }

        let count = eqValues.count
        guard count > 0 else { return }

        // 创建内容视图
        let contentView = UIView()
        contentView.backgroundColor = .clear
        slidersContainerView.addSubview(contentView)

        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalToSuperview()
        }

        // 计算 Slider 宽度
        let spacing: CGFloat = 8
        let sliderMinWidth: CGFloat = 32 // 最小宽度
        let containerWidth = slidersContainerView.bounds.width

        // 判断是否能完整显示所有 Slider
        let totalMinWidth = sliderMinWidth * CGFloat(count) + spacing * CGFloat(count - 1)
        let canFitAll = totalMinWidth <= containerWidth

        let sliderWidth: CGFloat
        if canFitAll {
            // 能放下，平均分配宽度
            let totalSpacing = spacing * CGFloat(count - 1)
            sliderWidth = (containerWidth - totalSpacing) / CGFloat(count)
            slidersContainerView.isScrollEnabled = false
        } else {
            // 放不下，使用最小宽度，启用滑动
            sliderWidth = sliderMinWidth
            slidersContainerView.isScrollEnabled = true
        }

        // 设置内容宽度
        let contentWidth = sliderWidth * CGFloat(count) + spacing * CGFloat(count - 1)
        contentView.snp.makeConstraints { make in
            make.width.equalTo(contentWidth)
        }

        for i in 0..<count {
            let frequency = i < eqFrequencies.count ? eqFrequencies[i] : 0
            let value = i < eqValues.count ? eqValues[i] : 0

            let sliderView = EQSliderView()
            sliderView.configure(frequency: frequency, value: value, index: i)
            sliderView.onValueChanged = { [weak self] index, newValue in
                self?.handleSliderValueChanged(index: index, value: newValue)
            }

            contentView.addSubview(sliderView)
            eqSliders.append(sliderView)

            sliderView.snp.makeConstraints { make in
                make.top.bottom.equalToSuperview()
                make.width.equalTo(sliderWidth)
                if i == 0 {
                    make.left.equalToSuperview()
                } else {
                    make.left.equalTo(eqSliders[i - 1].snp.right).offset(spacing)
                }
            }
        }
    }

    private func updateSlidersValue() {
        for (index, sliderView) in eqSliders.enumerated() {
            guard index < eqValues.count else { continue }
            sliderView.setValue(eqValues[index])
        }
    }

    // MARK: - 事件处理
    private func handleSliderValueChanged(index: Int, value: Float) {
        guard index < eqValues.count else { return }
        eqValues[index] = value

        // 更新数值显示
        updateValueLabel(index: index, value: value)

        // 如果当前不是自定义模式，自动切换到自定义模式
        if currentMode != .custom {
            // 切换到自定义模式
            setEQMode(.custom, shouldSendCommand: false)
        }

        // 发送自定义EQ命令，包含完整的数组
        let params = eqValues.map { NSNumber(value: $0) }
        systemEQ?.cmdSetSystemEQ(.CUSTOM, params: params)
        JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] Slider 修改，EQ 设置: \(eqValues)")
    }

    /// 更新指定索引的数值标签
    private func updateValueLabel(index: Int, value: Float) {
        // 数值已在 Slider 内部更新，这里可以添加额外的UI更新逻辑
        // 如果需要在外部显示数值，可以在这里实现
    }

    private func handleResetButtonTapped() {
        // 只有在自定义模式下才能重置
        guard currentMode == .custom else { return }

        // 将所有 slider 数值重置为零
        eqValues = Array(repeating: 0, count: eqValues.count)

        // 更新 Slider 显示
        updateSlidersValue()

        // 发送全零数组到设备
        let params = eqValues.map { NSNumber(value: $0) }
        systemEQ?.cmdSetSystemEQ(.CUSTOM, params: params)

        JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] EQ 重置为全零: \(eqValues)")
    }

    private func setEQMode(_ mode: AudioEffectMode, shouldSendCommand: Bool = true) {
        currentMode = mode

        // 发送命令设置 EQ 模式
        if shouldSendCommand {
            if mode == .custom {
                // 自定义模式需要传入当前参数
                let params = eqValues.map { NSNumber(value: $0) }
                systemEQ?.cmdSetSystemEQ(JL_EQMode(rawValue: mode.jlModeValue) ?? .NORMAL, params: params)
            } else {
                // 预设模式不需要参数
                systemEQ?.cmdSetSystemEQ(JL_EQMode(rawValue: mode.jlModeValue) ?? .NORMAL, params: nil)
            }
        }

        modeCollectionView.setSelectedMode(mode, animated: true)
        updateCustomView()

        JLLogManager.logLevel(.DEBUG, content: "[AudioEffectViewController] 设置 EQ 模式: \(mode.title)")
    }

    /// 更新 Slider 的数值标签显示
    private func updateSlidersValueDisplay() {
        for (index, sliderView) in eqSliders.enumerated() {
            guard index < eqValues.count else { continue }
            // 更新 Slider 的值显示
            sliderView.setValue(eqValues[index])
        }
    }
}

// MARK: - EQModeCollectionViewDelegate
extension AudioEffectViewController: EQModeCollectionViewDelegate {
    func eqModeCollectionView(_ collectionView: EQModeCollectionView, didSelectMode mode: AudioEffectMode) {
        setEQMode(mode)
    }
}
