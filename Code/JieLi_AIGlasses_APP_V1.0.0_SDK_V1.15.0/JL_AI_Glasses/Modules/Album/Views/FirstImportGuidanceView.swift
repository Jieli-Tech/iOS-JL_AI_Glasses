//
//  FirstImportGuidanceView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/22.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVKit
import JLLogHelper
import RswiftResources
import SnapKit
import UIKit

/// 首次导入引导偏好键
enum GuidancePreferenceKeys {
    /// 是否已展示过引导弹窗
    static let hasShownImportGuidance = "has_shown_import_guidance"
    /// 用户是否选择「不再显示」
    static let neverShowGuidance = "never_show_guidance"
}

// MARK: - 视频播放视图（AVPlayerLayer 作为 backing layer，自动同步 frame）
private final class PlayerView: UIView {
    override class var layerClass: AnyClass {
        return AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer? {
        return layer as? AVPlayerLayer
    }
}

/// 首次导入引导弹窗
/// 用户首次使用相册「选择文件」功能时弹出，播放引导视频帮助用户了解操作方式
final class FirstImportGuidanceView: BaseView {

    // MARK: - 回调
    /// 弹窗关闭后的回调，参数 neverShow 表示用户是否选择了「不再显示」
    var onDismiss: ((_ neverShow: Bool) -> Void)?

    // MARK: - 视频播放
    private var player: AVPlayer?
    private var playerItemStatusObservation: NSKeyValueObservation?
    private var playbackTimeoutWorkItem: DispatchWorkItem?
    private var isPlaybackRequested = false

    // MARK: - 背景蒙版
    private let bgView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()

    // MARK: - 内容容器
    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()

    // MARK: - 标题
    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.quickStartImportFiles()
        lab.textColor = .eHex("#242424", alpha: 1.0)
        lab.font = .systemFont(ofSize: 18, weight: .medium)
        lab.textAlignment = .center
        return lab
    }()

    // MARK: - 视频播放区域
    private let videoContainerView: PlayerView = {
        let view = PlayerView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        view.layer.masksToBounds = true
        view.playerLayer?.videoGravity = .resizeAspect
        return view
    }()

    // MARK: - 描述
    private let messageLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.importGuidanceMessage()
        lab.textColor = .eHex("#666666", alpha: 1.0)
        lab.font = .systemFont(ofSize: 15, weight: .regular)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    // MARK: - 按钮
    private let gotItBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.gotIt(), for: .normal)
        btn.setTitleColor(.eHex("#1689FC", alpha: 1.0), for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        btn.backgroundColor = .white
        return btn
    }()

    private let dontShowBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.donTShowAgain(), for: .normal)
        btn.setTitleColor(.eHex("#1689FC", alpha: 1.0), for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        btn.backgroundColor = .white
        return btn
    }()

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupActions()
        preloadVideo()
    }

    // MARK: - UI 布局
    private func setupUI() {
        addSubview(bgView)
        bgView.addSubview(containerView)
        containerView.addSubview(titleLab)
        containerView.addSubview(videoContainerView)
        containerView.addSubview(messageLab)
        containerView.addSubview(gotItBtn)
        containerView.addSubview(dontShowBtn)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.left.equalToSuperview().offset(30)
            make.right.equalToSuperview().offset(-30)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.left.right.equalToSuperview()
        }

        videoContainerView.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(20)
            make.left.right.equalToSuperview()
            make.height.equalTo(self.snp.height).multipliedBy(0.55)
        }

        messageLab.snp.makeConstraints { make in
            make.top.equalTo(videoContainerView.snp.bottom).offset(16)
            make.left.right.equalToSuperview()
        }

        gotItBtn.snp.makeConstraints { make in
            make.top.equalTo(messageLab.snp.bottom).offset(24)
            make.left.equalToSuperview()
            make.height.equalTo(50)
            make.bottom.equalToSuperview()
        }

        dontShowBtn.snp.makeConstraints { make in
            make.top.equalTo(messageLab.snp.bottom).offset(24)
            make.left.equalTo(gotItBtn.snp.right)
            make.right.equalToSuperview()
            make.height.equalTo(50)
            make.width.equalTo(gotItBtn.snp.width)
            make.bottom.equalToSuperview()
        }
    }

    private func setupActions() {
        gotItBtn.addTarget(self, action: #selector(gotItTapped), for: .touchUpInside)
        dontShowBtn.addTarget(self, action: #selector(dontShowTapped), for: .touchUpInside)
        // 点击背景不关闭弹窗，防止误触
    }

    // MARK: - 视频预加载
    private func preloadVideo() {
        guard let videoURL = R.file.guidanceVideoMp4.url() else {
            JLLogManager.logLevel(.ERROR, content: "[FirstImportGuidanceView] 无法找到 GuidanceVideo.mp4")
            return
        }

        let asset = AVURLAsset(url: videoURL)
        let playerItem = AVPlayerItem(asset: asset)
        let avPlayer = AVPlayer(playerItem: playerItem)
        avPlayer.isMuted = true
        avPlayer.allowsExternalPlayback = false
        avPlayer.automaticallyWaitsToMinimizeStalling = false

        player = avPlayer
        videoContainerView.playerLayer?.player = avPlayer
        observePlayerItem(playerItem)
        observePlaybackEnd(for: playerItem)
    }

    private func observePlayerItem(_ playerItem: AVPlayerItem) {
        playerItemStatusObservation = playerItem.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch item.status {
                case .readyToPlay:
                    self.playbackTimeoutWorkItem?.cancel()
                    self.playbackTimeoutWorkItem = nil
                    if self.isPlaybackRequested {
                        self.beginPlayback()
                    } else if let player = self.player, player.status == .readyToPlay {
                        player.preroll(atRate: 1.0) { _ in }
                    }
                case .failed:
                    JLLogManager.logLevel(.ERROR, content: "[FirstImportGuidanceView] 视频加载失败: \(String(describing: item.error))")
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    private func observePlaybackEnd(for playerItem: AVPlayerItem) {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePlaybackEnd(_:)),
            name: .AVPlayerItemDidPlayToEndTime,
            object: playerItem
        )
    }

    @objc private func handlePlaybackEnd(_: Notification) {
        guard let player = player else { return }
        player.seek(to: .zero) { [weak self] _ in
            guard let self = self, self.isPlaybackRequested else { return }
            self.beginPlayback()
        }
    }

    private func startPlaybackWhenReady() {
        guard let player = player, let playerItem = player.currentItem else {
            schedulePlaybackTimeout()
            return
        }

        if playerItem.status == .readyToPlay {
            beginPlayback()
        } else {
            schedulePlaybackTimeout()
        }
    }

    private func schedulePlaybackTimeout() {
        playbackTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.isPlaybackRequested else { return }
            self.playbackTimeoutWorkItem = nil
            self.beginPlayback()
        }
        playbackTimeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: workItem)
    }

    private func beginPlayback() {
        guard isPlaybackRequested else { return }
        player?.play()
    }

    private func cleanupPlayback() {
        isPlaybackRequested = false
        playbackTimeoutWorkItem?.cancel()
        playbackTimeoutWorkItem = nil
        playerItemStatusObservation?.invalidate()
        playerItemStatusObservation = nil
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: nil)
        player?.pause()
        player?.replaceCurrentItem(with: nil)
    }

    // MARK: - 按钮事件
    @objc private func gotItTapped() {
        dismiss(neverShow: false)
    }

    @objc private func dontShowTapped() {
        dismiss(neverShow: true)
    }

    // MARK: - 显示/关闭动画
    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        window.addSubview(self)
        snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        alpha = 0
        containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        isPlaybackRequested = true

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.containerView.transform = .identity
        } completion: { [weak self] _ in
            self?.startPlaybackWhenReady()
        }
    }

    private func dismiss(neverShow: Bool) {
        cleanupPlayback()

        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.alpha = 0
            self.containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { [weak self] _ in
            self?.removeFromSuperview()
            self?.onDismiss?(neverShow)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cleanupPlayback()
        }
    }
}
