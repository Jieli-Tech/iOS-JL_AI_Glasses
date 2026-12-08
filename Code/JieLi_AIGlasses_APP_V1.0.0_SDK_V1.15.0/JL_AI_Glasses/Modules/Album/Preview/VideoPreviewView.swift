//
//  VideoPreviewView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import JLVideoTool
import RswiftResources
import SnapKit
import SVProgressHUD
import UIKit

/// 视频预览视图 - 使用 VideoPlayerViewModel 实现本地视频播放
class VideoPreviewView: BaseView {

    // MARK: - Subviews

    /// 视频渲染容器视图
    private let renderView: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        return view
    }()

    /// 视频缩略图预览
    private let thumbnailImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.isHidden = true
        return imageView
    }()

    /// 中心播放按钮（首次播放）
    private let centerPlayButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.photo_icon_play(), for: .normal)
        btn.isHidden = true
        return btn
    }()

    /// 底部控制栏
    private let controlBar: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        return view
    }()

    /// 播放/暂停按钮（左下角）
    private let playPauseButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.photo_icon_play(), for: .normal)
        return btn
    }()

    /// 时间标签（当前时间/总时长）
    private let timeLabel: UILabel = {
        let label = UILabel()
        label.text = "00:00/00:00"
        label.textColor = .white
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .right
        return label
    }()

    /// 进度条
    private let progressSlider: UISlider = {
        let slider = UISlider()
        slider.minimumTrackTintColor = .white
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.3)
        slider.setThumbImage(VideoPreviewView.makeThumbImage(size: 12), for: .normal)
        return slider
    }()

    /// 全屏切换按钮
    private let fullScreenButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.photo_full(), for: .normal)
        return btn
    }()

    /// 横屏返回按钮
    private let backButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_back_white(), for: .normal)
        btn.isHidden = true
        return btn
    }()

    /// 横屏顶部日期标签
    private let landscapeDateLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        label.textAlignment = .center
        label.isHidden = true
        return label
    }()

    /// 横屏顶部时间标签
    private let landscapeTimeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textAlignment = .center
        label.isHidden = true
        return label
    }()

    // MARK: - ViewModel

    private let viewModel = VideoPlayerViewModel()

    // MARK: - State

    private(set) var isFullScreen = false
    private var isSeeking = false
    private var controlsHidden = false
    private let controlsAutoHideDelay: TimeInterval = 3
    private var controlsAutoHideWorkItem: DispatchWorkItem?
    private var controlsAutoHideGeneration = 0
    private weak var controlsTapGesture: UITapGestureRecognizer?

    /// 标记切后台前是否正在播放，用于回前台时恢复
    private var wasPlayingBeforeBackground = false

    /// GPU 渲染画面的最后一帧快照视图（暂停/停止时显示）
    private var lastFrameSnapshot: UIView?

    // MARK: - Callbacks

    var onFullScreenToggle: ((Bool) -> Void)?
    var onBackButtonTapped: (() -> Void)?
    var onControlsVisibilityChanged: ((Bool) -> Void)?

    // MARK: - Lifecycle

    override func initUI() {
        super.initUI()
        backgroundColor = .black
        setupSubviews()
        setupConstraints()
        setupActions()
        bindViewModel()
        setupAppLifecycleObservers()
    }

    private func setupAppLifecycleObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func handleAppWillResignActive() {
        cancelControlsAutoHide()
        wasPlayingBeforeBackground = viewModel.isPlaying
        if wasPlayingBeforeBackground {
            JLLogManager.logLevel(.DEBUG, content: "[VideoPreviewView] 切后台，记录播放状态")
        }
    }

    @objc private func handleAppDidBecomeActive() {
        guard wasPlayingBeforeBackground else { return }
        JLLogManager.logLevel(.DEBUG, content: "[VideoPreviewView] 回前台，恢复视频渲染")
        viewModel.recoverAfterForeground()
        showControls()
        wasPlayingBeforeBackground = false
    }

    private func setupSubviews() {
        addSubview(renderView)
        addSubview(thumbnailImageView)
        addSubview(centerPlayButton)
        addSubview(controlBar)
        addSubview(backButton)
        addSubview(landscapeDateLabel)
        addSubview(landscapeTimeLabel)

        controlBar.addSubview(playPauseButton)
        controlBar.addSubview(progressSlider)
        controlBar.addSubview(timeLabel)
        controlBar.addSubview(fullScreenButton)

        // 配置 SVProgressHUD
        SVProgressHUD.setDefaultStyle(.dark)
        SVProgressHUD.setDefaultAnimationType(.flat)
    }

    private func setupConstraints() {
        renderView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        thumbnailImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        centerPlayButton.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(64)
        }

        controlBar.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(safeAreaLayoutGuide.snp.bottom)
            make.height.equalTo(44)
        }

        playPauseButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }

        progressSlider.snp.makeConstraints { make in
            make.leading.equalTo(playPauseButton.snp.trailing).offset(12)
            make.centerY.equalToSuperview()
        }

        timeLabel.snp.makeConstraints { make in
            make.leading.equalTo(progressSlider.snp.trailing).offset(12)
            make.centerY.equalToSuperview()
        }

        fullScreenButton.snp.makeConstraints { make in
            make.leading.equalTo(timeLabel.snp.trailing).offset(12)
            make.trailing.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }

        backButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(8)
            make.top.equalTo(safeAreaLayoutGuide.snp.top).offset(4)
            make.width.height.equalTo(44)
        }

        landscapeDateLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(safeAreaLayoutGuide.snp.top).offset(8)
        }

        landscapeTimeLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(landscapeDateLabel.snp.bottom).offset(2)
        }
    }

    private func setupActions() {
        centerPlayButton.addTarget(self, action: #selector(centerPlayTapped), for: .touchUpInside)
        playPauseButton.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        fullScreenButton.addTarget(self, action: #selector(fullScreenTapped), for: .touchUpInside)
        backButton.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)

        progressSlider.addTarget(self, action: #selector(sliderTouchDown(_:)), for: .touchDown)
        progressSlider.addTarget(self, action: #selector(sliderTouchUp(_:)), for: [.touchUpInside, .touchUpOutside])
        progressSlider.addTarget(self, action: #selector(sliderValueChanged(_:)), for: .valueChanged)

        // 添加 tap gesture 用于显示/隐藏控件
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tapGesture.numberOfTapsRequired = 1
        tapGesture.delegate = self
        controlsTapGesture = tapGesture
        addGestureRecognizer(tapGesture)
    }

    private func bindViewModel() {
        viewModel.bindRenderView(renderView)

        viewModel.onStateChange = { [weak self] state in
            self?.handlePlayerStateChange(state)
        }

        viewModel.onProgressUpdate = { [weak self] currentTime, duration in
            self?.updateProgressUI(currentTime: currentTime, duration: duration)
        }

        viewModel.onPlaybackFinished = { [weak self] in
            self?.handlePlaybackFinished()
        }

        viewModel.onThumbnailGenerated = { [weak self] image in
            DispatchQueue.main.async {
                self?.thumbnailImageView.image = image
                self?.thumbnailImageView.isHidden = (image == nil)
            }
        }
    }

    // MARK: - Public

    func loadVideo(from filePath: String) {
        removeLastFrame()
        SVProgressHUD.show()
        showControls(animated: false)
        centerPlayButton.isHidden = true
        playPauseButton.setImage(R.image.photo_icon_play(), for: .normal)
        thumbnailImageView.isHidden = true
        thumbnailImageView.image = nil
        viewModel.loadVideo(from: filePath)
        viewModel.generateThumbnail()
    }

    func play() {
        removeLastFrame()
        viewModel.play()
        scheduleControlsAutoHide()
    }

    func pause() {
        // 暂停前创建渲染视图快照，避免 GPU 渲染层暂停后变黑
        if viewModel.isPlaying {
            captureLastFrame()
        }
        viewModel.pause()
        showControls()
    }

    func stop() {
        // 停止前创建渲染视图快照，避免 GPU 渲染层停止后变黑
        if viewModel.isPlaying {
            captureLastFrame()
        }
        viewModel.stop()
        showControls()
        updateProgressUI()
    }

    func setFullScreen(_ fullScreen: Bool, animated: Bool = true) {
        isFullScreen = fullScreen
        updateLandscapeUI()
        let visibleAlpha: CGFloat = fullScreen ? 0.6 : 1.0
        let alpha: CGFloat = controlsHidden ? 0 : visibleAlpha

        if fullScreen {
            controlBar.snp.remakeConstraints { make in
                make.leading.trailing.equalToSuperview()
                make.bottom.equalTo(self.snp.bottom)
                make.height.equalTo(44)
            }
            backButton.snp.remakeConstraints { make in
                make.leading.equalToSuperview().offset(8)
                make.top.equalTo(self.snp.top).offset(4)
                make.width.height.equalTo(44)
            }

            landscapeDateLabel.snp.remakeConstraints { make in
                make.centerX.equalToSuperview()
                make.top.equalTo(self.snp.top).offset(8)
            }
        } else {
            controlBar.snp.remakeConstraints { make in
                make.leading.trailing.equalToSuperview()
                make.bottom.equalTo(safeAreaLayoutGuide.snp.bottom)
                make.height.equalTo(44)
            }
            backButton.snp.remakeConstraints { make in
                make.leading.equalToSuperview().offset(8)
                make.top.equalTo(safeAreaLayoutGuide.snp.top).offset(4)
                make.width.height.equalTo(44)
            }

            landscapeDateLabel.snp.remakeConstraints { make in
                make.centerX.equalToSuperview()
                make.top.equalTo(safeAreaLayoutGuide.snp.top).offset(8)
            }
        }
        if animated {
            UIView.animate(withDuration: 0.3) {
                self.controlBar.alpha = alpha
                // 强制布局更新，确保渲染视图正确适应新尺寸
                self.renderView.setNeedsLayout()
                self.renderView.layoutIfNeeded()
                self.setNeedsLayout()
                self.layoutIfNeeded()
            } completion: { _ in
                // 动画完成后更新播放器渲染区域
                self.updateRenderFrame()
            }
        } else {
            controlBar.alpha = alpha
            // 强制布局更新
            renderView.setNeedsLayout()
            renderView.layoutIfNeeded()
            setNeedsLayout()
            layoutIfNeeded()
            // 更新播放器渲染区域
            updateRenderFrame()
        }
    }

    /// 更新视频渲染区域（在布局变化后调用）
    private func updateRenderFrame() {
        viewModel.updateRenderViewFrame()
    }

    /// 重置视频到初始状态：停止播放并回到0秒
    func resetToInitialState() {
        removeLastFrame()
        viewModel.stop()
        viewModel.seek(to: 0)
        updateProgressUI(currentTime: 0, duration: viewModel.duration)
        thumbnailImageView.isHidden = false
        centerPlayButton.isHidden = false
        playPauseButton.setImage(R.image.photo_icon_play(), for: .normal)
        showControls(animated: false)
        JLLogManager.logLevel(.DEBUG, content: "[VideoPreviewView] 重置到初始状态")
    }

    // MARK: - Private

    private func updateVideoInfo() {
        let duration = viewModel.duration
        progressSlider.maximumValue = Float(duration)
        updateTimeLabel(current: 0, total: duration)
    }

    private func updateTimeLabel(current: TimeInterval, total: TimeInterval) {
        timeLabel.text = "\(formatTime(current))/\(formatTime(total))"
    }

    private func updateProgressUI(currentTime: TimeInterval? = nil, duration: TimeInterval? = nil) {
        let current = currentTime ?? viewModel.currentTime
        let total = duration ?? viewModel.duration

        updateTimeLabel(current: current, total: total)

        if !isSeeking {
            progressSlider.value = Float(current)
        }
    }

    private func handlePlayerStateChange(_ state: JLLocalFilePlayerState) {
        switch state {
        case .ready:
            SVProgressHUD.dismiss()
            updateVideoInfo()
            centerPlayButton.isHidden = false
            showControls()

        case .playing:
            SVProgressHUD.dismiss()
            removeLastFrame()
            thumbnailImageView.isHidden = true
            centerPlayButton.isHidden = true
            playPauseButton.setImage(R.image.photo_icon_pause(), for: .normal)
            showControls()

        case .paused:
            centerPlayButton.isHidden = false
            playPauseButton.setImage(R.image.photo_icon_play(), for: .normal)
            showControls()

        case .stopped:
            centerPlayButton.isHidden = false
            playPauseButton.setImage(R.image.photo_icon_play(), for: .normal)
            let duration = viewModel.duration
            updateTimeLabel(current: duration, total: duration)
            progressSlider.value = Float(duration)
            showControls()

        case .loading:
            SVProgressHUD.show()
            centerPlayButton.isHidden = true
            showControls()

        case .error:
            SVProgressHUD.dismiss()
            centerPlayButton.isHidden = false
            showControls()

        default:
            break
        }
    }

    private func handlePlaybackFinished() {
        // 播放完成时创建快照，避免渲染视图变黑
        captureLastFrame()
        centerPlayButton.isHidden = false
        playPauseButton.setImage(R.image.photo_icon_play(), for: .normal)
        let duration = viewModel.duration
        updateTimeLabel(current: duration, total: duration)
        progressSlider.value = Float(duration)
        showControls()
    }

    // MARK: - Actions

    @objc private func handleTap() {
        guard viewModel.isPlaying else {
            showControls()
            return
        }

        if controlsHidden {
            showControls()
        } else {
            hideControls()
        }
    }

    /// 显示控件并在播放状态下重新开始自动隐藏计时
    private func showControls(animated: Bool = true) {
        cancelControlsAutoHide()
        controlsHidden = false
        applyControlsVisibility(animated: animated)
        scheduleControlsAutoHide()
    }

    /// 立即隐藏控件
    private func hideControls(animated: Bool = true) {
        cancelControlsAutoHide()
        guard !controlsHidden else { return }
        controlsHidden = true
        applyControlsVisibility(animated: animated)
    }

    /// 播放开始或用户操作后，延迟自动隐藏控件
    private func scheduleControlsAutoHide() {
        cancelControlsAutoHide()
        guard viewModel.isPlaying, !isSeeking, !controlsHidden else { return }

        let generation = controlsAutoHideGeneration
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self,
                  self.controlsAutoHideGeneration == generation,
                  self.viewModel.isPlaying,
                  !self.isSeeking else { return }
            self.hideControls()
        }
        controlsAutoHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + controlsAutoHideDelay, execute: workItem)
    }

    private func cancelControlsAutoHide() {
        controlsAutoHideWorkItem?.cancel()
        controlsAutoHideWorkItem = nil
        controlsAutoHideGeneration += 1
    }

    /// 应用控件显隐状态，并同步交互与无障碍状态
    private func applyControlsVisibility(animated: Bool) {
        let visibleAlpha: CGFloat = isFullScreen ? 0.6 : 1
        let alpha: CGFloat = controlsHidden ? 0 : visibleAlpha
        controlBar.isUserInteractionEnabled = !controlsHidden
        controlBar.accessibilityElementsHidden = controlsHidden
        backButton.isUserInteractionEnabled = !controlsHidden
        backButton.accessibilityElementsHidden = controlsHidden
        landscapeDateLabel.accessibilityElementsHidden = controlsHidden
        landscapeTimeLabel.accessibilityElementsHidden = controlsHidden

        let updates = {
            self.controlBar.alpha = alpha
            self.backButton.alpha = alpha
            self.landscapeDateLabel.alpha = alpha
            self.landscapeTimeLabel.alpha = alpha
        }
        if animated {
            UIView.animate(withDuration: 0.3, animations: updates)
        } else {
            updates()
        }
        onControlsVisibilityChanged?(controlsHidden)
    }

    @objc private func centerPlayTapped() {
        play()
    }

    @objc private func playPauseTapped() {
        if viewModel.isPlaybackFinished {
            play()
        } else if viewModel.isPlaying {
            pause()
        } else {
            play()
        }
    }

    @objc private func fullScreenTapped() {
        showControls(animated: false)
        isFullScreen.toggle()
        updateLandscapeUI()
        onFullScreenToggle?(isFullScreen)
    }

    @objc private func backButtonTapped() {
        showControls(animated: false)
        if isFullScreen {
            isFullScreen = false
            updateLandscapeUI()
            onFullScreenToggle?(false)
        } else {
            onBackButtonTapped?()
        }
    }

    /// 更新横屏/竖屏 UI
    private func updateLandscapeUI() {
        if isFullScreen {
            // 横屏模式
            backButton.isHidden = false
            landscapeDateLabel.isHidden = false
            landscapeTimeLabel.isHidden = false
            fullScreenButton.isHidden = true
        } else {
            // 竖屏模式
            backButton.isHidden = true
            landscapeDateLabel.isHidden = true
            landscapeTimeLabel.isHidden = true
            fullScreenButton.isHidden = false
        }
    }

    /// 设置横屏日期时间
    func setLandscapeDateTime(date: String, time: String) {
        landscapeDateLabel.text = date
        landscapeTimeLabel.text = time
    }

    @objc private func sliderTouchDown(_ slider: UISlider) {
        cancelControlsAutoHide()
        isSeeking = true
    }

    @objc private func sliderTouchUp(_ slider: UISlider) {
        isSeeking = false
        let targetTime = TimeInterval(slider.value)

        if viewModel.isPlaybackFinished {
            viewModel.reload()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.updateVideoInfo()
                self?.viewModel.seek(to: targetTime)
                self?.play()
            }
        } else {
            viewModel.seek(to: targetTime)
        }
        scheduleControlsAutoHide()
    }

    @objc private func sliderValueChanged(_ slider: UISlider) {
        let current = TimeInterval(slider.value)
        let total = viewModel.duration
        updateTimeLabel(current: current, total: total)
    }

    // MARK: - Helpers

    /// 截取渲染视图当前帧作为快照视图（GPU 兼容，支持 Metal/OpenGL）
    private func captureLastFrame() {
        lastFrameSnapshot?.removeFromSuperview()
        guard let snapshot = renderView.snapshotView(afterScreenUpdates: false) else { return }
        snapshot.frame = renderView.bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        renderView.addSubview(snapshot)
        lastFrameSnapshot = snapshot
    }

    /// 移除最后一帧快照
    private func removeLastFrame() {
        lastFrameSnapshot?.removeFromSuperview()
        lastFrameSnapshot = nil
    }

    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "00:00" }
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private static func makeThumbImage(size: CGFloat) -> UIImage? {
        let rect = CGRect(origin: .zero, size: CGSize(width: size, height: size))
        UIGraphicsBeginImageContextWithOptions(rect.size, false, 0)
        UIColor.white.setFill()
        UIBezierPath(ovalIn: rect).fill()
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }
}

// MARK: - UIGestureRecognizerDelegate

extension VideoPreviewView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === controlsTapGesture else { return true }
        if touch.view?.isDescendant(of: controlBar) == true {
            return false
        }
        if touch.view?.isDescendant(of: backButton) == true {
            return false
        }
        if touch.view?.isDescendant(of: centerPlayButton) == true {
            return false
        }
        return true
    }
}
