//
//  EQSliderView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// 垂直 EQ Slider 视图 - 自定义实现
/// 设计图要求：蓝色轨道从中心线(0值)延伸到滑块，数值标签在顶部固定显示
class EQSliderView: BaseView {

    var onValueChanged: ((Int, Float) -> Void)?
    private var index: Int = 0
    private var currentValue: Float = 0

    /// 频率标签（底部固定）
    private let frequencyLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.textAlignment = .center
        return label
    }()


    /// 滑块容器视图
    private let sliderContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    /// 轨道背景（灰色）
    private let trackBackgroundView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#E5E5E5")
        view.layer.cornerRadius = 2
        return view
    }()

    /// 蓝色活动轨道 - 从中心线延伸到滑块
    private let trackActiveView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#3D9AFF")
        view.layer.cornerRadius = 2
        return view
    }()


    /// 滑块
    private let thumbView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 10
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOffset = CGSize(width: 0, height: 1)
        view.layer.shadowRadius = 4
        view.layer.shadowOpacity = 0.12
        return view
    }()


    // MARK: - 配置
    var minimumValue: Float = -8
    var maximumValue: Float = 8

    override func initUI() {
        super.initUI()
        setupUI()
        setupGestures()
    }

    private func setupUI() {
        backgroundColor = .clear

        // 添加子视图
        addSubview(sliderContainer)
        addSubview(frequencyLabel)

        // 频率标签在底部
        frequencyLabel.snp.makeConstraints { make in
            make.bottom.equalToSuperview()
            make.left.right.equalToSuperview()
            make.height.equalTo(16)
        }

        // Slider 容器在中间
        sliderContainer.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(6)
            make.bottom.equalTo(frequencyLabel.snp.top).offset(-6)
            make.centerX.equalToSuperview()
            make.width.equalTo(32)
        }

        // 轨道背景 - 贯穿整个高度
        sliderContainer.addSubview(trackBackgroundView)
        trackBackgroundView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.bottom.equalToSuperview()
            make.width.equalTo(4)
        }

        // 蓝色活动轨道 - 初始高度为0
        sliderContainer.addSubview(trackActiveView)


        // 滑块
        sliderContainer.addSubview(thumbView)
        thumbView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.width.height.equalTo(20)
        }

    }

    private func setupGestures() {
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        sliderContainer.addGestureRecognizer(panGesture)

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        sliderContainer.addGestureRecognizer(tapGesture)
    }

    // MARK: - 公开方法
    func configure(frequency: Int, value: Float, index: Int) {
        self.index = index
        self.currentValue = value

        // 格式化频率显示
        if frequency >= 1000 {
            frequencyLabel.text = "\(frequency / 1000)k"
        } else {
            frequencyLabel.text = "\(frequency)"
        }

    }

    func setValue(_ value: Float) {
        currentValue = max(minimumValue, min(maximumValue, value))
        updateThumbAndTrack(animated: true)
    }


    /// 更新滑块位置和蓝色轨道
    private func updateThumbAndTrack(animated: Bool) {
        let containerHeight = sliderContainer.bounds.height
        guard containerHeight > 0 else { return }

        // 计算滑块中心位置
        // 值范围: minimumValue ~ maximumValue (默认 -12 ~ +12)
        // 位置: +12 在顶部(0), -12 在底部(containerHeight), 0 在中间
        let range = maximumValue - minimumValue
        let normalizedValue = (currentValue - minimumValue) / range // 0 ~ 1
        let thumbCenterY = CGFloat(1 - normalizedValue) * containerHeight

        // 中心线位置
        let centerY = containerHeight / 2

        // 更新滑块位置
        let updateBlock = {
            self.thumbView.snp.remakeConstraints { make in
                make.centerX.equalToSuperview()
                make.centerY.equalToSuperview().offset(thumbCenterY - centerY)
                make.width.height.equalTo(20)
            }

            // 更新蓝色轨道 - 从中心线延伸到滑块中心
            self.updateActiveTrack(thumbCenterY: thumbCenterY, centerY: centerY)

            self.layoutIfNeeded()
        }

        if animated {
            UIView.animate(withDuration: 0.2, animations: updateBlock)
        } else {
            updateBlock()
        }
    }

    /// 更新蓝色活动轨道
    /// - Parameters:
    ///   - thumbCenterY: 滑块中心 Y 坐标
    ///   - centerY: 中心线（0值）Y 坐标
    private func updateActiveTrack(thumbCenterY: CGFloat, centerY: CGFloat) {
        let trackWidth: CGFloat = 4
        let trackX = (sliderContainer.bounds.width - trackWidth) / 2
        let containerHeight = sliderContainer.bounds.height

        // 蓝色轨道从滑块中心一直延伸到底部
        let height = containerHeight - thumbCenterY
        let trackFrame = CGRect(x: trackX, y: thumbCenterY, width: trackWidth, height: height)

        trackActiveView.frame = trackFrame
        trackActiveView.layer.cornerRadius = 2
    }

    // MARK: - 手势处理
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let location = gesture.location(in: sliderContainer)
        updateValueFromLocation(location)

        if gesture.state == .ended || gesture.state == .cancelled {
            onValueChanged?(index, currentValue)
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let location = gesture.location(in: sliderContainer)
        updateValueFromLocation(location)
        onValueChanged?(index, currentValue)
    }

    private func updateValueFromLocation(_ location: CGPoint) {
        let containerHeight = sliderContainer.bounds.height
        guard containerHeight > 0 else { return }

        // 将 Y 坐标转换为值
        // Y=0 对应 maximumValue (+12)
        // Y=containerHeight 对应 minimumValue (-12)
        let clampedY = max(0, min(location.y, containerHeight))
        let normalizedValue = 1 - Float(clampedY / containerHeight)
        let range = maximumValue - minimumValue
        let newValue = minimumValue + normalizedValue * range

        // 四舍五入到整数
        currentValue = round(newValue)

        updateThumbAndTrack(animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 布局完成后更新滑块位置
        updateThumbAndTrack(animated: false)
    }
}
