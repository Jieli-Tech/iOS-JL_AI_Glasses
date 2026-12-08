//
//  FaceToFacePlaybackViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import RxSwift
import RxCocoa
import JLLogHelper
import RswiftResources

/// 面对面翻译播放页 ViewModel
final class FaceToFacePlaybackViewModel: NSObject {

    // MARK: - 输出

    let segmentsRelay = BehaviorRelay<[F2FPlaybackSegment]>(value: [])
    let isPlayingRelay = BehaviorRelay<Bool>(value: false)
    let currentTimeRelay = BehaviorRelay<TimeInterval>(value: 0)
    let totalDurationRelay = BehaviorRelay<TimeInterval>(value: 0)
    let currentSegmentIndexRelay = BehaviorRelay<Int>(value: 0)
    let errorRelay = PublishRelay<String>()

    // MARK: - 私有

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var wavURL: URL?
    private var segments: [F2FPlaybackSegment] = []

    private var sampleRate: UInt32 = 16000
    private var channels: UInt16 = 1
    private var bitsPerSample: UInt16 = 16

    // MARK: - 加载

    func load(sessionId: String) {
        cleanup()

        guard let session = FaceToFaceDataManager.shared.session(with: sessionId) else {
            errorRelay.accept(R.string.localizable.noTranslationRecords())
            return
        }

        var pcm = Data()
        var elapsed: TimeInterval = 0
        var builtSegments: [F2FPlaybackSegment] = []

        for message in session.completedMessages {
            let audioData = message.targetAudio
            if let wav = parseWAV(audioData) {
                if sampleRate != wav.sampleRate || channels != wav.channels || bitsPerSample != wav.bitsPerSample {
                    sampleRate = wav.sampleRate
                    channels = wav.channels
                    bitsPerSample = wav.bitsPerSample
                }
                let duration = duration(of: wav.pcmData, sampleRate: wav.sampleRate, channels: wav.channels, bits: wav.bitsPerSample)
                builtSegments.append(F2FPlaybackSegment(
                    speaker: message.speaker,
                    sourceText: message.sourceText,
                    targetText: message.targetText,
                    startTime: elapsed,
                    duration: duration
                ))
                pcm.append(wav.pcmData)
                elapsed += duration
            } else if !audioData.isEmpty {
                // 兜底：按 24k / mono / 16bit 裸 PCM 处理
                let fallbackRate: UInt32 = 16000
                let duration = Double(audioData.count) / Double(fallbackRate * 2)
                builtSegments.append(F2FPlaybackSegment(
                    speaker: message.speaker,
                    sourceText: message.sourceText,
                    targetText: message.targetText,
                    startTime: elapsed,
                    duration: duration
                ))
                pcm.append(audioData)
                elapsed += duration
            } else {
                builtSegments.append(F2FPlaybackSegment(
                    speaker: message.speaker,
                    sourceText: message.sourceText,
                    targetText: message.targetText,
                    startTime: elapsed,
                    duration: 0
                ))
            }
        }

        segments = builtSegments
        segmentsRelay.accept(builtSegments)
        totalDurationRelay.accept(elapsed)
        currentTimeRelay.accept(0)
        currentSegmentIndexRelay.accept(0)

        guard !pcm.isEmpty else {
            JLLogManager.logLevel(.WARN, content: "[F2FPlayback] 会话无 TTS 音频")
            return
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[F2FPlayback] 音频会话激活失败: \(error.localizedDescription)")
        }

        let wavData = makeWAVData(from: pcm, sampleRate: sampleRate, channels: channels, bitsPerSample: bitsPerSample)
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("f2f_\(UUID().uuidString).wav")
        do {
            try wavData.write(to: url, options: .atomic)
            wavURL = url
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.prepareToPlay()
            JLLogManager.logLevel(.DEBUG, content: "[F2FPlayback] 加载 \(builtSegments.count) 句, 总时长 \(elapsed)s, 采样率 \(sampleRate)Hz")
        } catch {
            errorRelay.accept("播放器初始化失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 播放控制

    func togglePlayPause() {
        guard let player = player else { return }
        if player.isPlaying {
            player.pause()
            isPlayingRelay.accept(false)
            stopTimer()
        } else {
            if player.currentTime >= player.duration - 0.01 {
                player.currentTime = 0
            }
            player.play()
            isPlayingRelay.accept(true)
            startTimer()
            updateCurrentSegment()
        }
    }

    func seek(to time: TimeInterval) {
        guard let player = player else { return }
        let clamped = max(0, min(time, player.duration))
        player.currentTime = clamped
        currentTimeRelay.accept(clamped)
        updateCurrentSegment()
    }

    func stop() {
        player?.stop()
        isPlayingRelay.accept(false)
        stopTimer()
        currentTimeRelay.accept(0)
        currentSegmentIndexRelay.accept(0)
    }

    func cleanup() {
        stopTimer()
        player?.stop()
        player = nil
        if let wavURL = wavURL {
            try? FileManager.default.removeItem(at: wavURL)
        }
        wavURL = nil
        segments.removeAll()
    }

    // MARK: - 计时器

    private func startTimer() {
        stopTimer()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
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
        guard let player = player, !segments.isEmpty else {
            currentSegmentIndexRelay.accept(0)
            return
        }
        let time = player.currentTime
        var index = segments.count - 1
        for (i, segment) in segments.enumerated() {
            if time >= segment.startTime && time < segment.endTime {
                index = i
                break
            }
        }
        currentSegmentIndexRelay.accept(index)
    }

    // MARK: - 时长

    private func duration(of pcm: Data, sampleRate: UInt32, channels: UInt16, bits: UInt16) -> TimeInterval {
        let bytesPerSample = UInt32(channels) * UInt32(bits / 8)
        let byteRate = sampleRate * bytesPerSample
        return byteRate > 0 ? Double(pcm.count) / Double(byteRate) : 0
    }

    // MARK: - WAV 解析与生成

    private struct WAVAudio {
        let sampleRate: UInt32
        let channels: UInt16
        let bitsPerSample: UInt16
        let pcmData: Data
    }

    private func parseWAV(_ data: Data) -> WAVAudio? {
        guard data.count > 44,
              data.prefix(4) == Data("RIFF".utf8),
              data.subdata(in: 8..<12) == Data("WAVE".utf8) else {
            return nil
        }

        var offset = 12
        var sampleRate: UInt32 = 0
        var channels: UInt16 = 0
        var bits: UInt16 = 0
        var pcm = Data()

        while offset + 8 <= data.count {
            let chunkID = data.subdata(in: offset..<(offset + 4))
            let chunkSize = readUInt32LE(data, at: offset + 4)
            let dataStart = offset + 8
            let dataEnd = min(dataStart + Int(chunkSize), data.count)

            if chunkID == Data("fmt ".utf8), dataStart + 16 <= dataEnd {
                let fmt = data.subdata(in: dataStart..<dataEnd)
                channels = readUInt16LE(fmt, at: 2)
                sampleRate = readUInt32LE(fmt, at: 4)
                bits = readUInt16LE(fmt, at: 14)
            } else if chunkID == Data("data".utf8) {
                pcm = data.subdata(in: dataStart..<dataEnd)
            }

            offset = dataEnd
            if chunkSize % 2 != 0 {
                offset += 1
            }
        }

        guard sampleRate > 0, channels > 0, bits > 0 else { return nil }
        return WAVAudio(sampleRate: sampleRate, channels: channels, bitsPerSample: bits, pcmData: pcm)
    }

    private func makeWAVData(from pcm: Data, sampleRate: UInt32, channels: UInt16, bitsPerSample: UInt16) -> Data {
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = UInt16(channels) * UInt16(bitsPerSample / 8)

        var data = Data()
        data.append(Data("RIFF".utf8))
        data.appendLittleEndian(UInt32(36 + pcm.count))
        data.append(Data("WAVE".utf8))
        data.append(Data("fmt ".utf8))
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1))
        data.appendLittleEndian(channels)
        data.appendLittleEndian(sampleRate)
        data.appendLittleEndian(byteRate)
        data.appendLittleEndian(blockAlign)
        data.appendLittleEndian(bitsPerSample)
        data.append(Data("data".utf8))
        data.appendLittleEndian(UInt32(pcm.count))
        data.append(pcm)
        return data
    }

    private func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        guard offset + 1 < data.count else { return 0 }
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        guard offset + 3 < data.count else { return 0 }
        return UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}

// MARK: - AVAudioPlayerDelegate

extension FaceToFacePlaybackViewModel: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        stopTimer()
        isPlayingRelay.accept(false)
        currentTimeRelay.accept(player.duration)
        updateCurrentSegment()
        JLLogManager.logLevel(.DEBUG, content: "[F2FPlayback] 播放结束")
    }
}

// MARK: - Data little-endian

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var v = value.littleEndian
        append(Data(bytes: &v, count: MemoryLayout<T>.size))
    }
}
