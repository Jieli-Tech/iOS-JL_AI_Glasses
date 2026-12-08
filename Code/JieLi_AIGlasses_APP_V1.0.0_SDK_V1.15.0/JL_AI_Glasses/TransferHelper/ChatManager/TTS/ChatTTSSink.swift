//
//  ChatTTSSink.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLAudioUnitKit
import JL_BLEKit
import JLLogHelper

/// TTS 音频输出抽象：本地播放或下发设备，二选一
protocol ChatTTSSinking: AnyObject {

    /// 播放/下发一段 PCM
    func play(_ pcm: Data)

    /// 停止当前输出
    func stop()

    /// 冲刷尾部数据，所有数据完成发送或播放后回调
    func flush(completion: @escaping () -> Void)

    /// 致命错误回调（编码/下发失败时触发，调用方应中止整轮并退出会话）
    var onFatalError: (() -> Void)? { get set }

    /// 本地播放完成回调；设备播放完成由设备 WAITING 状态驱动
    var onPlaybackFinished: (() -> Void)? { get set }
}

/// 本地播放 Sink：PCM 流式播放
final class LocalPlaybackSink: NSObject, ChatTTSSinking {

    var onFatalError: (() -> Void)?
    var onPlaybackFinished: (() -> Void)?

    private var pcmPlayer: JLAudioUnitPlayer?
    private var totalPCMBytes = 0
    private var completionTimer: Timer?
    private var hasNotifiedCompletion = false

    func play(_ pcm: Data) {
        guard !pcm.isEmpty else { return }
        totalPCMBytes += pcm.count
        ensurePlayer()
        if pcmPlayer?.isPlaying != true {
            pcmPlayer?.play()
        }
        pcmPlayer?.appendPCMData(pcm)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 本地播放追加 PCM \(pcm.count) bytes")
    }

    func stop() {
        completionTimer?.invalidate()
        completionTimer = nil
        hasNotifiedCompletion = false
        pcmPlayer?.stop()
        pcmPlayer = nil
        totalPCMBytes = 0
    }

    func flush(completion: @escaping () -> Void) {
        pcmPlayer?.endPCMStream()
        completionTimer?.invalidate()
        let duration = Double(totalPCMBytes) / 32000.0
        let fallbackDelay = max(0.2, duration + 0.5)
        completionTimer = Timer.scheduledTimer(withTimeInterval: fallbackDelay, repeats: false) { [weak self] _ in
            self?.notifyCompletion()
        }
        completion()
    }

    private func ensurePlayer() {
        guard pcmPlayer == nil else { return }
        var format = AudioStreamBasicDescription()
        format.mSampleRate = 16000
        format.mFormatID = kAudioFormatLinearPCM
        format.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
        format.mBitsPerChannel = 16
        format.mChannelsPerFrame = 1
        format.mBytesPerFrame = 2
        format.mBytesPerPacket = 2
        format.mFramesPerPacket = 1
        let player = JLAudioUnitPlayer(pcmFormat: format)
        player.delegate = self
        pcmPlayer = player
    }

    private func notifyCompletion() {
        guard !hasNotifiedCompletion else { return }
        hasNotifiedCompletion = true
        completionTimer?.invalidate()
        completionTimer = nil
        pcmPlayer = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 本地播放结束")
        onPlaybackFinished?()
    }
}

extension LocalPlaybackSink: JLAudioPlayerDelegate {

    func audioPlayerDidFinishPlaying(_ player: JLAudioUnitPlayer) {
        notifyCompletion()
    }

    func audioPlayer(_ player: JLAudioUnitPlayer, didFailWithError error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] 本地播放错误: \(error.localizedDescription)")
        pcmPlayer = nil
        onFatalError?()
    }
}

/// 设备下发 Sink：PCM 按帧补零 → JLOpusEncoder → 按 5/10 包攒片 → 串行下发并等待 ACK
final class DeviceTTSSink: NSObject, ChatTTSSinking {

    /// 16k/16bit/单声道，一个 20ms PCM 帧为 640 字节
    private static let pcmFrameBytes = 640
    /// 首片 5 包（5 × 40B = 200B）
    private static let firstChunkPacketCount = 5
    /// 后续片 10 包（10 × 40B = 400B）
    private static let followingChunkPacketCount = 10
    /// 发送/编码收口超时
    private static let flushTimeout: TimeInterval = 30

    var onFatalError: (() -> Void)?
    var onPlaybackFinished: (() -> Void)?

    private let bridge: ChatDeviceBridging
    private let sendQueue = DispatchQueue(label: "com.zh-jieli.aichat.deviceTTS")

    private var opusEncoder: JLOpusEncoder?
    private var pcmBuffer = Data()
    private var chunkBuffer = Data()
    private var chunkPacketCount = 0
    private var isFirstChunk = true
    private var expectedPacketCount = 0
    private var encodedPacketCount = 0
    private var pendingSendCount = 0
    private var flushRequested = false
    private var flushCompletion: (() -> Void)?
    private var flushTimeoutWorkItem: DispatchWorkItem?
    private var didFail = false
    private var isStopped = false

    init(bridge: ChatDeviceBridging) {
        self.bridge = bridge
    }

    // MARK: - ChatTTSSinking

    func play(_ pcm: Data) {
        guard !pcm.isEmpty else { return }
        sendQueue.async { [weak self] in
            guard let self = self, !self.isStopped else { return }
            self.pcmBuffer.append(pcm)
            self.encodeFullPCMFrames()
        }
    }

    func stop() {
        sendQueue.sync {
            isStopped = true
            flushTimeoutWorkItem?.cancel()
            flushTimeoutWorkItem = nil
            flushRequested = false
            flushCompletion = nil
            expectedPacketCount = 0
            encodedPacketCount = 0
            pendingSendCount = 0
            pcmBuffer.removeAll()
            chunkBuffer.removeAll()
            chunkPacketCount = 0
            isFirstChunk = true
            releaseEncoder()
        }
    }

    func flush(completion: @escaping () -> Void) {
        sendQueue.async { [weak self] in
            guard let self = self, !self.isStopped else {
                DispatchQueue.main.async {
                    completion()
                }
                return
            }
            self.flushRequested = true
            self.flushCompletion = completion
            self.encodePCMTailIfNeeded()
            self.startFlushTimeout()
            self.completeFlushIfPossible()
        }
    }

    // MARK: - PCM 成帧与 Opus 编码

    private func encodeFullPCMFrames() {
        while pcmBuffer.count >= Self.pcmFrameBytes {
            let frame = Data(pcmBuffer.prefix(Self.pcmFrameBytes))
            pcmBuffer.removeFirst(Self.pcmFrameBytes)
            encodePCMFrame(frame)
        }
    }

    private func encodePCMTailIfNeeded() {
        guard !pcmBuffer.isEmpty else { return }
        let paddingCount = max(0, Self.pcmFrameBytes - pcmBuffer.count)
        if paddingCount > 0 {
            pcmBuffer.append(Data(count: paddingCount))
            JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] TTS 尾帧补零 \(paddingCount) bytes")
        }
        let frame = Data(pcmBuffer.prefix(Self.pcmFrameBytes))
        pcmBuffer.removeAll()
        encodePCMFrame(frame)
    }

    private func encodePCMFrame(_ frame: Data) {
        if opusEncoder == nil {
            opusEncoder = JLOpusEncoder(format: .defaultJL(), delegate: self)
        }
        expectedPacketCount += 1
        opusEncoder?.opusEncode(frame)
    }

    private func releaseEncoder() {
        opusEncoder?.delegate = nil
        opusEncoder?.opusOnRelease()
        opusEncoder = nil
    }

    // MARK: - 攒片与下发

    private func appendEncodedPacket(_ packet: Data) {
        encodedPacketCount += 1
        chunkBuffer.append(packet)
        chunkPacketCount += 1
        sendChunkIfReady()
    }

    private func sendChunkIfReady() {
        let target = isFirstChunk ? Self.firstChunkPacketCount : Self.followingChunkPacketCount
        guard chunkPacketCount >= target else { return }
        sendCurrentChunk()
    }

    private func sendCurrentChunk() {
        guard !chunkBuffer.isEmpty else { return }
        let chunk = chunkBuffer
        let packetCount = chunkPacketCount
        chunkBuffer.removeAll()
        chunkPacketCount = 0
        isFirstChunk = false
        sendChunk(chunk, packetCount: packetCount)
    }

    private func sendChunk(_ chunk: Data, packetCount: Int) {
        pendingSendCount += 1
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] 下发 OPUS 分片 packets=\(packetCount) bytes=\(chunk.count)")
        bridge.sendTTSAudio(chunk) { [weak self] status in
            guard let self = self else { return }
            self.sendQueue.async {
                guard !self.isStopped else { return }
                self.pendingSendCount = max(0, self.pendingSendCount - 1)
                guard status == .sendSuccess else {
                    self.handleFlushFailure(message: "TTS 分片发送失败 status=\(status.rawValue)")
                    return
                }
                self.completeFlushIfPossible()
            }
        }
    }

    private func completeFlushIfPossible() {
        guard flushRequested, !isStopped else { return }
        guard encodedPacketCount >= expectedPacketCount else { return }
        guard pendingSendCount == 0 else { return }
        if chunkPacketCount > 0 {
            sendCurrentChunk()
            return
        }
        finishFlush()
    }

    private func finishFlush() {
        flushTimeoutWorkItem?.cancel()
        flushTimeoutWorkItem = nil
        flushRequested = false
        releaseEncoder()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTTS] OPUS 全部分片发送完成 packets=\(encodedPacketCount)")
        let completion = flushCompletion
        flushCompletion = nil
        DispatchQueue.main.async {
            completion?()
        }
    }

    private func startFlushTimeout() {
        flushTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.handleFlushFailure(message: "TTS 编码/发送收口超时")
        }
        flushTimeoutWorkItem = workItem
        sendQueue.asyncAfter(deadline: .now() + Self.flushTimeout, execute: workItem)
    }

    private func handleFlushFailure(message: String) {
        guard !isStopped, !didFail else { return }
        didFail = true
        JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] \(message)")
        flushTimeoutWorkItem?.cancel()
        flushTimeoutWorkItem = nil
        flushRequested = false
        flushCompletion = nil
        releaseEncoder()
        onFatalError?()
    }
}

// MARK: - JLOpusEncoderDelegate

extension DeviceTTSSink: JLOpusEncoderDelegate {

    func opusEncoder(_ encoder: JLOpusEncoder, data: Data?, error: Error?) {
        if let error = error {
            JLLogManager.logLevel(.ERROR, content: "[AIChatTTS] OPUS 编码失败: \(error.localizedDescription)")
            sendQueue.async { [weak self] in
                self?.handleFlushFailure(message: "OPUS 编码失败: \(error.localizedDescription)")
            }
            return
        }
        guard let opusData = data, !opusData.isEmpty else { return }
        if opusData.count != 40 {
            JLLogManager.logLevel(.WARN, content: "[AIChatTTS] OPUS 帧长度异常 \(opusData.count) bytes")
        }
        sendQueue.async { [weak self] in
            guard let self = self, !self.isStopped else { return }
            self.appendEncodedPacket(opusData)
            self.completeFlushIfPossible()
        }
    }
}
