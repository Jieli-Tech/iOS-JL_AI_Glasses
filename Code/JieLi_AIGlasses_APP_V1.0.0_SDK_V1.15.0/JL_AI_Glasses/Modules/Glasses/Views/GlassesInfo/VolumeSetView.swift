//
//  VolumeSetView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 设备音量设置视图
/// 白色背景，圆角8
class VolumeSetView: BaseView {
    
    // MARK: - 回调
    var onVolumeChanged: ((Int) -> Void)?
    /// 点击右侧箭头按钮回调，用于导航到音量详情页
    var onNextTapped: (() -> Void)?
    
    // MARK: - 子视图
    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        view.layer.masksToBounds = true
        return view
    }()
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.deviceVolume()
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
        slider.maximumTrackTintColor = .eHex("#E5E5E5")
        slider.setThumbImage(R.image.glasses_sound_btn(), for: .normal)
        slider.trackHeight = 20.0  // 设置进度条高度为 20
        slider.trackCornerRadius = 2.0
        return slider
    }()
    

    private let nextBtn: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.icon_next(), for: .normal)
        btn.accessibilityIdentifier = "volumeDetailButton"
        return btn
    }()
        
    // MARK: - 属性
    private var currentVolume: Int = 50
    
    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }
    
    private func setupUI() {
        backgroundColor = .clear

        addSubview(containerView)
        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.addSubview(titleLabel)
        containerView.addSubview(volumeSlider)
        containerView.addSubview(nextBtn)

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(13)
            make.left.equalToSuperview().inset(16)
        }

        volumeSlider.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(20)
            make.bottom.equalToSuperview().inset(23)
        }
        
        nextBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(10)
            make.centerY.equalTo(titleLabel)
            make.width.height.equalTo(40)
        }

        // 拖动过程中只更新显示，不发送数据
        volumeSlider.addTarget(self, action: #selector(sliderValueChanged(_:)), for: .valueChanged)
        // 拖动结束（抬起手）时才发送数据
        volumeSlider.addTarget(self, action: #selector(sliderTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        nextBtn.addTarget(self, action: #selector(nextBtnTapped), for: .touchUpInside)
    }

    @objc private func sliderValueChanged(_ sender: UISlider) {
        // 拖动过程中只更新当前值，不触发回调
        currentVolume = Int(sender.value)
    }

    @objc private func sliderTouchUp(_ sender: UISlider) {
        // 抬起手时才触发回调，发送数据
        onVolumeChanged?(currentVolume)
    }

    @objc private func nextBtnTapped() {
        onNextTapped?()
    }
    
    // MARK: - 公共方法

    /// 设置音量值（0-maxValue）
    func setVolume(_ volume: Int) {
        let maxValue = Int(volumeSlider.maximumValue)
        let clampedVolume = max(0, min(maxValue, volume))
        currentVolume = clampedVolume
        volumeSlider.value = Float(clampedVolume)
    }

    /// 获取当前音量值
    func getCurrentVolume() -> Int {
        return currentVolume
    }

    /// 设置音量最大值
    /// - Parameter maxValue: 最大值（系统音量同步时=100，非系统音量时=deviceModel.maxVol）
    func setMaxVolume(_ maxValue: Int) {
        let clampedMax = max(1, maxValue)
        volumeSlider.maximumValue = Float(clampedMax)
        // 如果当前值超过新最大值，调整为最大值
        if currentVolume > clampedMax {
            currentVolume = clampedMax
            volumeSlider.value = Float(clampedMax)
        }
    }

    /// 获取当前最大值
    func getMaxVolume() -> Int {
        return Int(volumeSlider.maximumValue)
    }
    
    /// 设置连接状态
    func setConnectState(isConnected: Bool) {
        titleLabel.alpha = isConnected ? 1 : 0.5
        volumeSlider.isUserInteractionEnabled = isConnected
        volumeSlider.alpha = isConnected ? 1 : 0.5
    }
}
