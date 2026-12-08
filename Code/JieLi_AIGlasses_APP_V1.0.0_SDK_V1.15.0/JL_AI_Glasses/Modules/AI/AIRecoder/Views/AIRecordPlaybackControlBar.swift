//
//  AIRecordPlaybackControlBar.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 录音详情页底部控制条：Slider 进度条 + 时间 + 播放/±15s
final class AIRecordPlaybackControlBar: BaseView {

    var onPlayPause: (() -> Void)?
    var onRewind: (() -> Void)?
    var onForward: (() -> Void)?
    /// 用户拖拽 Slider 时回调（0~1）
    var onSeek: ((Float) -> Void)?

    // MARK: - UI

    private let slider: UISlider = {
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = 0
        slider.setMinimumTrackImage(
            AIRecordPlaybackControlBar.makeTrackImage(color: UIColor.eHex("#448EFF")),
            for: .normal
        )
        slider.setMaximumTrackImage(
            AIRecordPlaybackControlBar.makeTrackImage(color: UIColor.eHex("#EBEBEB")),
            for: .normal
        )
        slider.setThumbImage(R.image.record_slider_top(), for: .normal)
        return slider
    }()

    private let currentTimeLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        return lab
    }()

    private let totalTimeLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    private let rewindButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_last_15s(), for: .normal)
        btn.contentMode = .scaleAspectFit
        return btn
    }()

    private let forwardButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_next_15s(), for: .normal)
        btn.contentMode = .scaleAspectFit
        return btn
    }()

    private let playButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.contentMode = .scaleAspectFit
        return btn
    }()

    // MARK: - Init

    override func initUI() {
        super.initUI()
        backgroundColor = UIColor.eHex("#F9F9F9")

        addSubview(slider)
        addSubview(currentTimeLabel)
        addSubview(totalTimeLabel)
        addSubview(rewindButton)
        addSubview(playButton)
        addSubview(forwardButton)

        slider.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.right.equalToSuperview().inset(16)
        }

        currentTimeLabel.snp.makeConstraints { make in
            make.top.equalTo(slider.snp.bottom).offset(4)
            make.left.equalToSuperview().offset(16)
        }

        totalTimeLabel.snp.makeConstraints { make in
            make.top.equalTo(slider.snp.bottom).offset(4)
            make.right.equalToSuperview().offset(-16)
        }

        playButton.snp.makeConstraints { make in
            make.top.equalTo(currentTimeLabel.snp.bottom).offset(6)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(32)
        }

        rewindButton.snp.makeConstraints { make in
            make.centerY.equalTo(playButton)
            make.right.equalTo(playButton.snp.left).offset(-28)
            make.width.height.equalTo(24)
        }

        forwardButton.snp.makeConstraints { make in
            make.centerY.equalTo(playButton)
            make.left.equalTo(playButton.snp.right).offset(28)
            make.width.height.equalTo(24)
        }

        playButton.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        rewindButton.addTarget(self, action: #selector(rewindTapped), for: .touchUpInside)
        forwardButton.addTarget(self, action: #selector(forwardTapped), for: .touchUpInside)
        slider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
    }

    // MARK: - Configure

    func configure(currentTime: String, totalTime: String, progress: Float, isPlaying: Bool) {
        currentTimeLabel.text = currentTime
        totalTimeLabel.text = totalTime

        // 用户拖拽时不要用播放进度回写 Slider，避免抢手势
        if !slider.isTracking {
            slider.value = max(0, min(progress, 1))
        }

        let image = isPlaying ? R.image.recod_icon_pause() : R.image.recod_icon_play()
        playButton.setImage(image, for: .normal)
    }

    // MARK: - Actions

    @objc private func playPauseTapped() {
        onPlayPause?()
    }

    @objc private func rewindTapped() {
        onRewind?()
    }

    @objc private func forwardTapped() {
        onForward?()
    }

    @objc private func sliderValueChanged(_ sender: UISlider) {
        onSeek?(sender.value)
    }

    /// 生成 4px 高度的可拉伸轨道图片
    private static func makeTrackImage(color: UIColor, height: CGFloat = 4) -> UIImage {
        let size = CGSize(width: 2, height: height)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        color.setFill()
        UIRectFill(CGRect(origin: .zero, size: size))
        let image = UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
        UIGraphicsEndImageContext()
        return image.resizableImage(withCapInsets: .zero, resizingMode: .stretch)
    }
}
