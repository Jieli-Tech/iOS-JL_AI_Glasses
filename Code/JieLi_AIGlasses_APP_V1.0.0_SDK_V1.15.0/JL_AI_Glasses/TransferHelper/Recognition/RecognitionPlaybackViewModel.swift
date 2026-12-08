//
//  RecognitionPlaybackViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import RxSwift
import RxCocoa
import JLLogHelper

/// 播放页一段文本
struct RecognitionPlaybackSegment {
    let sourceText: String
    let targetText: String
    let speaker: String
    let startTime: TimeInterval
    let endTime: TimeInterval

    var hasTranslation: Bool {
        !targetText.isEmpty
    }
}

/// 本地录音识别播放 ViewModel（播放原音频 + 按时间高亮）
final class RecognitionPlaybackViewModel: NSObject {

    // MARK: - 输出

    let segmentsRelay = BehaviorRelay<[RecognitionPlaybackSegment]>(value: [])
    let isPlayingRelay = BehaviorRelay<Bool>(value: false)
    let currentTimeRelay = BehaviorRelay<TimeInterval>(value: 0)
    let totalDurationRelay = BehaviorRelay<TimeInterval>(value: 0)
    let currentSegmentIndexRelay = BehaviorRelay<Int>(value: 0)
    let errorRelay = PublishRelay<String>()

    // MARK: - 私有

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var segments: [RecognitionPlaybackSegment] = []

    // MARK: - 加载

    func load(sessionId: String) {
        cleanup()

        guard let session = AIRecordDataManager.shared.session(with: sessionId) else {
            errorRelay.accept("找不到识别记录")
            return
        }

        segments = session.segments.map { segment in
            RecognitionPlaybackSegment(
                sourceText: segment.sourceText,
                targetText: segment.targetText,
                speaker: segment.speaker,
                startTime: Double(segment.startMs) / 1000.0,
                endTime: Double(segment.endMs) / 1000.0
            )
        }
        segmentsRelay.accept(segments)

        let sessionDuration = Double(session.durationMs) / 1000.0
        let segmentEnd = segments.map { $0.endTime }.max() ?? 0
        totalDurationRelay.accept(max(sessionDuration, segmentEnd))
        currentTimeRelay.accept(0)
        currentSegmentIndexRelay.accept(0)

        guard !session.audioFilePath.isEmpty, FileManager.default.fileExists(atPath: session.audioFilePath) else {
            JLLogManager.logLevel(.WARN, content: "[RecognitionPlayback] 原音频不存在: \(session.audioFilePath)")
            return
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[RecognitionPlayback] 音频会话激活失败: \(error.localizedDescription)")
        }

        do {
            var playURL = URL(fileURLWithPath: session.audioFilePath)
            let ext = playURL.pathExtension.lowercased()
            if ext == "pcm" || ext == "raw" {
                let pcm = try Data(contentsOf: playURL)
                let wav = PCMAudioDecoder.makeWAVData(pcm: pcm)
                let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("recognition_playback_\(UUID().uuidString).wav")
                try wav.write(to: tempURL, options: .atomic)
                playURL = tempURL
            }

            let player = try AVAudioPlayer(contentsOf: playURL)
            player.delegate = self
            player.prepareToPlay()
            self.player = player
            JLLogManager.logLevel(.DEBUG, content: "[RecognitionPlayback] 加载 \(segments.count) 段, 时长 \(player.duration)s")
        } catch {
            errorRelay.accept("播放器初始化失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 控制

    func togglePlayPause() {
        guard let player = player else { return }
        if player.isPlaying {
            player.pause()
            stopTimer()
            isPlayingRelay.accept(false)
        } else {
            player.play()
            startTimer()
            isPlayingRelay.accept(true)
        }
    }

    func seek(to time: TimeInterval) {
        guard let player = player else { return }
        player.currentTime = min(max(0, time), player.duration)
        currentTimeRelay.accept(player.currentTime)
        updateCurrentSegment()
    }

    func seekForward15() {
        seek(to: (player?.currentTime ?? 0) + 15)
    }

    func seekBackward15() {
        seek(to: (player?.currentTime ?? 0) - 15)
    }

    func stop() {
        player?.stop()
        player?.currentTime = 0
        stopTimer()
        isPlayingRelay.accept(false)
        currentTimeRelay.accept(0)
        currentSegmentIndexRelay.accept(0)
    }

    // MARK: - 定时高亮

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let player = player else { return }
        currentTimeRelay.accept(player.currentTime)
        updateCurrentSegment()
    }

    private func updateCurrentSegment() {
        let time = player?.currentTime ?? 0
        var index = 0
        for (i, segment) in segments.enumerated() where time >= segment.startTime && time < segment.endTime {
            index = i
            break
        }
        currentSegmentIndexRelay.accept(index)
    }

    private func cleanup() {
        stopTimer()
        player?.stop()
        player = nil
        segments.removeAll()
    }
}

// MARK: - AVAudioPlayerDelegate

extension RecognitionPlaybackViewModel: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        stopTimer()
        isPlayingRelay.accept(false)
        currentTimeRelay.accept(player.duration)
        updateCurrentSegment()
    }
}
