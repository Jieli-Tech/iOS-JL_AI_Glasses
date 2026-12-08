//
//  AIRecordDetailViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import RxSwift
import RxCocoa
import RswiftResources
import JLLogHelper

/// 录音详情页 ViewModel：音频加载、波形采样、播放控制
final class AIRecordDetailViewModel: NSObject {

    // MARK: - 输出

    let amplitudesRelay = BehaviorRelay<[Float]>(value: [])
    let isPlayingRelay = BehaviorRelay<Bool>(value: false)
    let currentTimeRelay = BehaviorRelay<TimeInterval>(value: 0)
    let durationRelay = BehaviorRelay<TimeInterval>(value: 0)
    let progressRelay = BehaviorRelay<Float>(value: 0)
    let errorRelay = PublishRelay<String>()

    /// 波形采样率（每秒采样点数量）
    let samplesPerSecond: Double = 20

    // MARK: - 内部

    private let item: AITranslateRecordItem
    private var player: AVAudioPlayer?
    private var displayLink: CADisplayLink?

    init(item: AITranslateRecordItem) {
        self.item = item
        super.init()
    }

    deinit {
        stopDisplayLink()
    }

    // MARK: - 加载

    func load() {
        guard let audioURL = item.audioURL, FileManager.default.fileExists(atPath: audioURL.path) else {
            JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 音频文件不存在")
            errorRelay.accept(R.string.localizable.audioFileNotFound())
            return
        }

        preparePlayer(url: audioURL)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let amplitudes = try WaveformSampler.sample(url: audioURL, samplesPerSecond: self.samplesPerSecond)
                DispatchQueue.main.async {
                    self.amplitudesRelay.accept(amplitudes)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 波形采样失败: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.errorRelay.accept(R.string.localizable.audioLoadingFailed())
                }
            }
        }
    }

    // MARK: - 播放控制

    func togglePlayPause() {
        guard let player = player else { return }
        if player.isPlaying {
            player.pause()
            stopDisplayLink()
            isPlayingRelay.accept(false)
        } else {
            activatePlaybackSessionIfNeeded()
            player.play()
            startDisplayLink()
            isPlayingRelay.accept(true)
        }
    }

    func seekForward15() {
        seek(to: (player?.currentTime ?? 0) + 15)
    }

    func seekBackward15() {
        seek(to: (player?.currentTime ?? 0) - 15)
    }

    /// 按 Slider 进度（0~1）跳转播放位置
    func seek(toProgress progress: Float) {
        guard let player = player else { return }
        let clamped = max(0, min(progress, 1))
        let target = Double(clamped) * player.duration
        player.currentTime = target
        currentTimeRelay.accept(target)
        progressRelay.accept(clamped)
    }

    func stopAndCleanup() {
        stopDisplayLink()
        player?.stop()
        player = nil
    }

    // MARK: - Private

    private func preparePlayer(url: URL) {
        do {
            var playURL = url
            let ext = url.pathExtension.lowercased()
            if ext == "pcm" || ext == "raw" {
                let pcm = try Data(contentsOf: url)
                let wav = PCMAudioDecoder.makeWAVData(pcm: pcm)
                let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("record_detail_\(UUID().uuidString).wav")
                try wav.write(to: tempURL, options: .atomic)
                playURL = tempURL
            }

            let audioPlayer = try AVAudioPlayer(contentsOf: playURL)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            player = audioPlayer
            durationRelay.accept(audioPlayer.duration)
            progressRelay.accept(0)
            currentTimeRelay.accept(0)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 播放器初始化失败: \(error.localizedDescription)")
            errorRelay.accept(R.string.localizable.playerInitializationFailed())
        }
    }

    private func activatePlaybackSessionIfNeeded() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 音频会话激活失败: \(error.localizedDescription)")
        }
    }

    func seek(to time: TimeInterval) {
        guard let player = player else { return }
        let target = min(max(0, time), player.duration)
        player.currentTime = target
        currentTimeRelay.accept(target)
        if player.duration > 0 {
            progressRelay.accept(Float(target / player.duration))
        }
        if !player.isPlaying {
            currentTimeRelay.accept(target)
        }
    }

    private func startDisplayLink() {
        stopDisplayLink()
        let link = CADisplayLink(target: self, selector: #selector(displayLinkTick))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func displayLinkTick() {
        guard let player = player else { return }
        currentTimeRelay.accept(player.currentTime)
        if player.duration > 0 {
            progressRelay.accept(Float(player.currentTime / player.duration))
        }
    }
}

// MARK: - AVAudioPlayerDelegate

extension AIRecordDetailViewModel: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        stopDisplayLink()
        isPlayingRelay.accept(false)
        currentTimeRelay.accept(player.duration)
        progressRelay.accept(1)
    }
}
