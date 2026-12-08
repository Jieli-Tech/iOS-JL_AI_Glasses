//
//  PlaybackProgressBar.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// 同声传译播放进度条（可拖拽）
final class PlaybackProgressBar: UIView {

    var onSeekBegin: (() -> Void)?
    var onSeek: ((CGFloat) -> Void)?

    private let trackView = UIView()
    private let fillView = UIView()
    private let thumbView = UIView()

    private let thumbDiameter: CGFloat = 12
    private var isDragging = false
    private(set) var progress: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear

        trackView.backgroundColor = UIColor.eHex("#EBEBEB")
        trackView.layer.cornerRadius = 2
        addSubview(trackView)
        trackView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.centerY.equalToSuperview()
            make.height.equalTo(2)
        }

        fillView.backgroundColor = UIColor.eHex("#3D9AFF")
        fillView.layer.cornerRadius = 2
        trackView.addSubview(fillView)

        thumbView.backgroundColor = UIColor.eHex("#3D9AFF")
        thumbView.layer.cornerRadius = thumbDiameter / 2
        addSubview(thumbView)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let trackWidth = max(bounds.width - thumbDiameter, 0)
        let fillWidth = trackWidth * progress
        fillView.frame = CGRect(x: 0, y: 0, width: fillWidth, height: 2)
        thumbView.center = CGPoint(x: thumbDiameter / 2 + fillWidth, y: bounds.midY)
        thumbView.bounds = CGRect(x: 0, y: 0, width: thumbDiameter, height: thumbDiameter)
    }

    func setProgress(_ value: CGFloat) {
        guard !isDragging else { return }
        progress = max(0, min(1, value))
        setNeedsLayout()
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            isDragging = true
            onSeekBegin?()
            updateProgress(with: gesture)
        case .changed:
            updateProgress(with: gesture)
        case .ended, .cancelled:
            updateProgress(with: gesture)
            isDragging = false
            onSeek?(progress)
        default:
            break
        }
    }

    private func updateProgress(with gesture: UIPanGestureRecognizer) {
        let x = gesture.location(in: self).x
        let trackWidth = max(bounds.width - thumbDiameter, 0)
        let normalized = trackWidth > 0 ? (x - thumbDiameter / 2) / trackWidth : 0
        // 拖拽期间直接更新，不受外部 setProgress 的 isDragging 保护影响
        progress = max(0, min(1, normalized))
        setNeedsLayout()
    }
}
