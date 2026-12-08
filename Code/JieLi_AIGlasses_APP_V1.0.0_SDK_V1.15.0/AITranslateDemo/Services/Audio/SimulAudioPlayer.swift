//
//  SimulAudioPlayer.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright  2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import Combine

class SimulAudioPlayer: ObservableObject {
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var progress: Double = 0
    @Published var hasAudio = false
    @Published var errorMessage: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    deinit {
        reset()
    }

    func load(filePath: String) {
        reset()

        guard FileManager.default.fileExists(atPath: filePath) else {
            errorMessage = "Audio file not found"
            return
        }

        let url = URL(fileURLWithPath: filePath)
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.prepareToPlay()
            duration = player?.duration ?? 0
            hasAudio = true
        } catch {
            errorMessage = "Failed to load audio: \(error.localizedDescription)"
            hasAudio = false
        }
    }

    func play() {
        guard let player = player else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        player.play()
        isPlaying = true
        startTimer()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTimer()
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func seek(to progress: Double) {
        guard let player = player else { return }
        let clamped = max(0, min(1, progress))
        player.currentTime = player.duration * clamped
        self.progress = clamped
        currentTime = player.currentTime
    }

    func reset() {
        stopTimer()
        player?.stop()
        player = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        progress = 0
        hasAudio = false
        errorMessage = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, let player = self.player else { return }
            self.currentTime = player.currentTime
            if player.duration > 0 {
                self.progress = player.currentTime / player.duration
            }
            if !player.isPlaying {
                self.isPlaying = false
                self.stopTimer()
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
