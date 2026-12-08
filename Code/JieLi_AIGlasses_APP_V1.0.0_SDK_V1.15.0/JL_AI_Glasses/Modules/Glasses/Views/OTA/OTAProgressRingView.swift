//
//  OTAProgressRingView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// OTA 进度圆环视图：圆弧进度条 + 百分比 + 状态文字 + 提示文字
class OTAProgressRingView: BaseView {

    // MARK: - Constants

    private let ringDiameter: CGFloat = 180
    private let lineWidth: CGFloat = 10
    private let trackColor = UIColor.eHex("#EBECF1")
    private let progressColor = UIColor.eHex("#3D9AFF")

    // MARK: - Layers

    private let trackLayer = CAShapeLayer()
    private let progressLayer = CAShapeLayer()

    // MARK: - Subviews

    private let ringAreaView: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    private let numberLabel: UILabel = {
        let label = UILabel()
        label.text = "0"
        label.font = UIFont(name: "DINCondensed-Bold", size: 44)
            ?? UIFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        return label
    }()

    private let percentSignLabel: UILabel = {
        let label = UILabel()
        label.text = "%"
        label.font = UIFont(name: "DINCondensed-Bold", size: 21)
            ?? UIFont.monospacedDigitSystemFont(ofSize: 21, weight: .bold)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        return label
    }()

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 20)
            ?? UIFont.systemFont(ofSize: 20, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        return label
    }()

    private let hintLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 16)
            ?? UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    // MARK: - Init

    convenience init(statusText: String, hintText: String) {
        self.init()
        statusLabel.text = statusText
        hintLabel.text = hintText
    }

    // MARK: - UI

    override func initUI() {
        setupRingLayers()

        // 百分比容器
        let percentContainer = UIView()
        percentContainer.addSubview(numberLabel)
        percentContainer.addSubview(percentSignLabel)

        numberLabel.snp.makeConstraints { make in
            make.left.top.bottom.equalToSuperview()
        }
        percentSignLabel.snp.makeConstraints { make in
            make.left.equalTo(numberLabel.snp.right).offset(3.2)
            make.right.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        addSubview(ringAreaView)
        ringAreaView.addSubview(percentContainer)
        addSubview(statusLabel)
        addSubview(hintLabel)

        ringAreaView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview()
            make.width.height.equalTo(ringDiameter)
        }

        percentContainer.snp.makeConstraints { make in
            make.center.equalTo(ringAreaView)
        }

        statusLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(ringAreaView.snp.bottom).offset(42)
            make.left.right.equalToSuperview().inset(16)
        }

        hintLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(statusLabel.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(56)
            make.bottom.equalToSuperview()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateRingPath()
    }

    // MARK: - Ring Setup

    private func setupRingLayers() {
        trackLayer.fillColor = UIColor.clear.cgColor
        trackLayer.strokeColor = trackColor.cgColor
        trackLayer.lineWidth = lineWidth
        trackLayer.lineCap = .round
        layer.addSublayer(trackLayer)

        progressLayer.fillColor = UIColor.clear.cgColor
        progressLayer.strokeColor = progressColor.cgColor
        progressLayer.lineWidth = lineWidth
        progressLayer.lineCap = .round
        progressLayer.strokeEnd = 0
        layer.addSublayer(progressLayer)
    }

    private func updateRingPath() {
        let center = CGPoint(x: ringAreaView.center.x, y: ringDiameter / 2)
        let radius = (ringDiameter - lineWidth) / 2
        let startAngle: CGFloat = -.pi / 2
        let endAngle: CGFloat = startAngle + 2 * .pi
        let path = UIBezierPath(arcCenter: center, radius: radius,
                                startAngle: startAngle, endAngle: endAngle,
                                clockwise: true)
        trackLayer.path = path.cgPath
        progressLayer.path = path.cgPath
    }

    // MARK: - Public

    /// 更新进度百分比
    func updateProgress(_ percent: Int) {
        numberLabel.text = "\(percent)"
        progressLayer.strokeEnd = CGFloat(percent) / 100.0
    }

    /// 更新状态文字
    func updateStatus(_ text: String) {
        statusLabel.text = text
    }
}
