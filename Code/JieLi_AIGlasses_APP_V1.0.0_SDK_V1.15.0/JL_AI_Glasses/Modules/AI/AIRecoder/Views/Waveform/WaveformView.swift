//
//  WaveformView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 渐进式滚动波形视图 + 底部时间刻度
///
/// - 波形条与时间绑定，随播放连续向左滑动（无振幅跳变）；
/// - 中线固定显示 `record_icon_zhen`；
/// - 底部时间刻度与波形共用同一时间坐标系；
/// - 支持拖拽波形联动播放进度。
final class WaveformView: BaseView {

    // MARK: - 数据

    var samples: [Float] = [] {
        didSet { setNeedsDisplay() }
    }

    var samplesPerSecond: Double = 20 {
        didSet { setNeedsDisplay() }
    }

    var currentTime: TimeInterval = 0 {
        didSet { setNeedsDisplay() }
    }

    /// 用户拖拽波形时的回调（目标时间，秒）
    var onScrub: ((TimeInterval) -> Void)?

    private var scrubStartTime: TimeInterval = 0

    // MARK: - 波形样式（拟定尺寸：细条 + 小间距，滚动更平滑）

    var barWidth: CGFloat = 1.8
    var barSpacing: CGFloat = 1.2
    var barCornerRadius: CGFloat = 0.6
    var verticalPadding: CGFloat = 8
    var minBarHeight: CGFloat = 2
    var playedColor: UIColor = .eHex("#C0C0C0")
    var unplayedColor: UIColor = .eHex("#C0C0C0")

    // MARK: - 时间刻度样式

    /// 底部时间刻度区域高度
    var timeRulerHeight: CGFloat = 50
    var majorTickInterval: TimeInterval = 2
    var majorTickHeight: CGFloat = 10
    var minorTickHeight: CGFloat = 5
    var tickColor: UIColor = .eHex("#C0C0C0")
    var tickLabelColor: UIColor = .eHex("#999999")
    var tickLabelFont: UIFont = UIFont(name: "PingFangSC-Regular", size: 10) ?? .systemFont(ofSize: 10)

    // MARK: - 中线

    private let needleImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.record_icon_zhen()
        imgv.contentMode = .scaleAspectFit
        imgv.isUserInteractionEnabled = false
        return imgv
    }()

    // MARK: - Init

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        isOpaque = false

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)

        addSubview(needleImageView)
        needleImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview()
            make.bottom.equalToSuperview().offset(-timeRulerHeight)
            make.width.equalTo(7)
        }
    }

    // MARK: - 坐标换算

    private var barStep: CGFloat {
        barWidth + barSpacing
    }

    /// 每秒对应的像素（波形与刻度共用）
    private var pointsPerSecond: Double {
        samplesPerSecond * Double(barStep)
    }

    private func xPosition(of time: TimeInterval) -> CGFloat {
        let centerX = bounds.width / 2
        return centerX + CGFloat((time - currentTime) * pointsPerSecond)
    }

    // MARK: - Draw

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.clear(rect)
        guard bounds.width > 0, bounds.height > 0, pointsPerSecond > 0 else { return }

        let centerX = bounds.width / 2
        let leftTime = currentTime - Double(centerX) / pointsPerSecond
        let rightTime = currentTime + Double(bounds.width - centerX) / pointsPerSecond

        let waveformHeight = max(bounds.height - timeRulerHeight, 0)
        if waveformHeight > 0, !samples.isEmpty {
            drawWaveform(context: context, leftTime: leftTime, rightTime: rightTime, waveformHeight: waveformHeight)
        }
        if timeRulerHeight > 0 {
            drawTimeRuler(context: context, leftTime: leftTime, rightTime: rightTime)
        }
    }

    private func drawWaveform(context: CGContext, leftTime: TimeInterval, rightTime: TimeInterval, waveformHeight: CGFloat) {
        let sps = max(1, samplesPerSecond)
        let firstIndex = max(0, Int(floor(leftTime * sps)))
        let lastIndex = min(samples.count - 1, Int(ceil(rightTime * sps)))
        guard lastIndex >= firstIndex else { return }

        let usableHeight = max(waveformHeight - verticalPadding * 2, 1)
        let midY = waveformHeight / 2

        for index in firstIndex...lastIndex {
            let time = Double(index) / sps
            let x = xPosition(of: time)
            let normalized = max(0, min(CGFloat(samples[index]), 1))
            let height = max(minBarHeight, normalized * usableHeight)
            let y = midY - height / 2
            let rect = CGRect(x: x, y: y, width: barWidth, height: height)

            let color = time <= currentTime ? playedColor : unplayedColor
            color.setFill()
            let path = UIBezierPath(roundedRect: rect, cornerRadius: min(barCornerRadius, barWidth / 2))
            path.fill()
        }
    }

    private func drawTimeRuler(context: CGContext, leftTime: TimeInterval, rightTime: TimeInterval) {
        let rulerTop = bounds.height - timeRulerHeight
        let majorStep = majorTickInterval
        let minorStep = majorStep / 4.0
        // 0 之前没有数据，不绘制刻度
        let drawStart = max(0, leftTime)

        // 小刻度：两个大刻度之间 3 个
        var minor = ceil(drawStart / minorStep) * minorStep
        while minor <= rightTime + minorStep {
            let isMajor = minor.truncatingRemainder(dividingBy: majorStep) < 0.0001
            if !isMajor {
                let x = xPosition(of: minor)
                drawTickLine(context: context, x: x, top: rulerTop, height: minorTickHeight)
            }
            minor += minorStep
        }

        // 大刻度 + 时间文字
        var major = ceil(drawStart / majorStep) * majorStep
        while major <= rightTime + majorStep {
            let x = xPosition(of: major)
            drawTickLine(context: context, x: x, top: rulerTop, height: majorTickHeight)

            let text = formatTickTime(major)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: tickLabelFont,
                .foregroundColor: tickLabelColor
            ]
            let textSize = text.size(withAttributes: attrs)
            text.draw(
                at: CGPoint(x: x - textSize.width / 2, y: rulerTop + majorTickHeight + 2),
                withAttributes: attrs
            )
            major += majorStep
        }
    }

    private func drawTickLine(context: CGContext, x: CGFloat, top: CGFloat, height: CGFloat) {
        tickColor.setStroke()
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x, y: top))
        path.addLine(to: CGPoint(x: x, y: top + height))
        path.lineWidth = 1
        path.stroke()
    }

    private func formatTickTime(_ time: TimeInterval) -> String {
        let total = max(0, Int(time.rounded(.down)))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    // MARK: - 拖拽联动进度

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard bounds.width > 0, samplesPerSecond > 0, pointsPerSecond > 0 else { return }
        let duration = Double(samples.count) / samplesPerSecond
        guard duration > 0 else { return }

        switch gesture.state {
        case .began:
            scrubStartTime = currentTime

        case .changed:
            let translationX = gesture.translation(in: self).x
            let deltaSeconds = -Double(translationX) / pointsPerSecond
            var target = scrubStartTime + deltaSeconds
            target = max(0, min(target, duration))
            currentTime = target
            onScrub?(target)

        default:
            break
        }
    }
}
