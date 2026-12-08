//
//  VideoPlayerViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import JLVideoTool
import UIKit

/// 视频播放器 ViewModel - 封装 JLLocalFilePlayerVM 的播放逻辑
class VideoPlayerViewModel: NSObject {

    // MARK: - Player

    private let player = JLLocalFilePlayerVM()

    // MARK: - State

    private(set) var videoPath: String?
    private(set) var isPlaybackFinished = false

    // MARK: - Callbacks

    /// 播放状态变更回调
    var onStateChange: ((JLLocalFilePlayerState) -> Void)?

    /// 播放进度更新回调
    var onProgressUpdate: ((TimeInterval, TimeInterval) -> Void)?

    /// 缓冲进度更新回调
    var onBufferProgressUpdate: ((Float) -> Void)?

    /// 播放错误回调
    var onError: ((Error) -> Void)?

    /// 播放完成回调
    var onPlaybackFinished: (() -> Void)?

    /// 缩略图生成完成回调
    var onThumbnailGenerated: ((UIImage?) -> Void)?

    // MARK: - Computed Properties

    var currentTime: TimeInterval {
        player.currentTime
    }

    var duration: TimeInterval {
        player.duration
    }

    var state: JLLocalFilePlayerState {
        player.state
    }

    var isPlaying: Bool {
        player.state == .playing
    }

    // MARK: - Lifecycle

    override init() {
        super.init()
        player.delegate = self
    }

    deinit {
        player.stop()
    }

    // MARK: - Public Methods

    /// 绑定渲染视图
    func bindRenderView(_ view: UIView) {
        player.bindRenderView(view)
    }
    
    /// 更新渲染视图区域（在布局变化时调用）
    func updateRenderViewFrame() {
        player.updateRenderViewFrame()
    }

    /// 加载视频文件
    func loadVideo(from filePath: String) {
        videoPath = filePath
        isPlaybackFinished = false
        player.openFile(filePath)
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 加载视频: \(filePath)")
    }

    /// 播放视频
    func play() {
        // 如果播放已结束或播放器处于 stopped/error 状态，重新打开文件
        if isPlaybackFinished || player.state == .stopped || player.state == .error {
            guard let path = videoPath else { return }
            player.openFile(path)
            isPlaybackFinished = false
            // 重新打开后需要等待 ready 状态，这里延迟确保文件打开
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.player.play()
                JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 重新开始播放")
            }
            return
        }

        player.play()
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 开始播放")
    }

    /// 暂停视频
    func pause() {
        player.pause()
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 暂停播放")
    }

    /// 恢复播放（从后台切回前台时恢复渲染管线）
    func resume() {
        player.resume()
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 恢复播放")
    }

    /// 回前台后恢复视频渲染，避免底层已恢复播放但画面未重新渲染
    func recoverAfterForeground() {
        switch player.state {
        case .playing:
            // 底层播放器已自动恢复，重建一次视频渲染管线，避免声音正常但画面黑屏
            JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 回前台重建视频渲染")
            player.pause()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let self = self else { return }
                self.player.play()
                self.player.updateRenderViewFrame()
            }

        case .paused:
            JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 回前台恢复播放")
            player.play()
            player.updateRenderViewFrame()

        default:
            break
        }
    }

    /// 停止播放
    func stop() {
        player.stop()
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 停止播放")
    }

    /// 定位播放
    func seek(to time: TimeInterval) {
        let clampedTime = max(0, min(time, player.duration))
        player.seek(toTime: clampedTime)
        JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 定位到: \(clampedTime)s")
    }

    /// 重新加载当前视频
    func reload() {
        guard let path = videoPath else { return }
        isPlaybackFinished = false
        player.openFile(path)
    }

    /// 生成视频缩略图（优先使用缓存）
    func generateThumbnail() {
        guard let path = videoPath else {
            onThumbnailGenerated?(nil)
            return
        }

        let fileId = (path as NSString).lastPathComponent

        // 首先尝试从缓存获取
        if let cachedImage = AlbumMediaCacheManager.shared.getThumbnail(for: fileId) {
            JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 缩略图缓存命中: \(fileId)")
            onThumbnailGenerated?(cachedImage)
            return
        }

        // 缓存未命中，实时生成（使用新接口获取视频信息和缩略图）
        JLVideoThumbnailGenerator.getVideoInfo(withThumbnail: path) { [weak self] info, error in
            if let error = error {
                JLLogManager.logLevel(.ERROR, content: "[VideoPlayerViewModel] 生成缩略图失败: \(error)")
            } else {
                JLLogManager.logLevel(.DEBUG, content: "[VideoPlayerViewModel] 缩略图生成成功")
            }
            self?.onThumbnailGenerated?(info?.thumbnail)
        }
    }
}

// MARK: - JLLocalFilePlayerDelegate

extension VideoPlayerViewModel: JLLocalFilePlayerDelegate {

    func playerDidChange(_ state: JLLocalFilePlayerState) {
        if state == .stopped {
            isPlaybackFinished = true
        }
        onStateChange?(state)
    }

    func playerDidUpdateTime(_ currentTime: TimeInterval, duration: TimeInterval) {
        onProgressUpdate?(currentTime, duration)
    }

    func playerDidUpdateBufferProgress(_ progress: Float) {
        onBufferProgressUpdate?(progress)
    }

    func playerDidFailWithError(_ error: Error) {
        onError?(error)
    }

    func playerDidFinishPlayback() {
        isPlaybackFinished = true
        onPlaybackFinished?()
    }
}
