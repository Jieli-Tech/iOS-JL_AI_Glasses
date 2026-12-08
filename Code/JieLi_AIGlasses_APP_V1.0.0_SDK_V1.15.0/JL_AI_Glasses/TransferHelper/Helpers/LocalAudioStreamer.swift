//
//  LocalAudioStreamer.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 本地音频文件流式读取器
///
/// 将任意 AVFoundation 可解码的音频文件统一解码为 16k/16bit/mono PCM，
/// 按固定毫秒切片、按固定间隔匀速回调，供 ASR / AST 两条链路复用。
final class LocalAudioStreamer {

    private let emitQueue = DispatchQueue(label: "com.zh-jieli.localAudioStreamer")
    private var emitTimer: DispatchSourceTimer?
    private var isCancelled = false

    // MARK: - Public

    func start(
        url: URL,
        chunkMilliseconds: Int = 200,
        intervalMilliseconds: Int = 200,
        onChunk: @escaping (Data) -> Void,
        onFinished: @escaping () -> Void,
        onError: @escaping (String) -> Void
    ) {
        isCancelled = false
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let pcm = try Self.decodeToPCM16kMono(url: url)
                guard !pcm.isEmpty else {
                    DispatchQueue.main.async { onError("解码后无 PCM 数据") }
                    return
                }
                JLLogManager.logLevel(.DEBUG, content: "[AudioStreamer] 解码完成 \(pcm.count) bytes")
                self.startEmitting(
                    pcm: pcm,
                    chunkMilliseconds: chunkMilliseconds,
                    intervalMilliseconds: intervalMilliseconds,
                    onChunk: onChunk,
                    onFinished: onFinished
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AudioStreamer] 解码失败: \(error.localizedDescription)")
                DispatchQueue.main.async { onError(error.localizedDescription) }
            }
        }
    }

    func cancel() {
        isCancelled = true
        cancelTimer()
    }

    // MARK: - Private

    private func startEmitting(
        pcm: Data,
        chunkMilliseconds: Int,
        intervalMilliseconds: Int,
        onChunk: @escaping (Data) -> Void,
        onFinished: @escaping () -> Void
    ) {
        let bytesPerMillisecond = 16000 * 2 / 1000
        let chunkBytes = max(1, bytesPerMillisecond * chunkMilliseconds)

        // 快速模式：interval <= 0 表示连续灌入（分包大小保持不变）
        if intervalMilliseconds <= 0 {
            emitAllBackToBack(pcm: pcm, chunkBytes: chunkBytes, onChunk: onChunk, onFinished: onFinished)
            return
        }

        let interval = DispatchTimeInterval.milliseconds(max(1, intervalMilliseconds))
        var offset = 0
        var sentChunks = 0
        let startTime = CFAbsoluteTimeGetCurrent()
        var lastTickTime: CFAbsoluteTime = 0
        var totalTimerDriftMs = 0.0
        var maxTimerDriftMs = 0.0
        var totalCallbackMs = 0.0
        var maxCallbackMs = 0.0
        let timer = DispatchSource.makeTimerSource(queue: emitQueue)
        emitTimer = timer

        timer.schedule(deadline: .now(), repeating: interval)
        timer.setEventHandler { [weak self] in
            guard let self = self, !self.isCancelled else { return }

            let tickTime = CFAbsoluteTimeGetCurrent()
            if lastTickTime > 0 {
                // 实际间隔 - 期望间隔，正值表示定时器被调度延迟
                let drift = (tickTime - lastTickTime) * 1000 - Double(max(1, intervalMilliseconds))
                totalTimerDriftMs += drift
                maxTimerDriftMs = max(maxTimerDriftMs, drift)
            }
            lastTickTime = tickTime

            if offset >= pcm.count {
                self.cancelTimer()
                JLLogManager.logLevel(.DEBUG, content: "[AudioStreamer] 发送完成 chunks=\(sentChunks) bytes=\(offset)/\(pcm.count) elapsed=\(String(format: "%.1f", CFAbsoluteTimeGetCurrent() - startTime))s timerDriftAvg=\(String(format: "%.1f", totalTimerDriftMs / Double(max(sentChunks, 1))))ms maxDrift=\(String(format: "%.1f", maxTimerDriftMs))ms callbackAvg=\(String(format: "%.1f", totalCallbackMs / Double(max(sentChunks, 1))))ms maxCallback=\(String(format: "%.1f", maxCallbackMs))ms")
                onFinished()
                return
            }

            let end = min(offset + chunkBytes, pcm.count)
            let chunk = pcm.subdata(in: offset..<end)
            offset = end
            sentChunks += 1

            let callbackStart = CFAbsoluteTimeGetCurrent()
            onChunk(chunk)
            let callbackMs = (CFAbsoluteTimeGetCurrent() - callbackStart) * 1000
            totalCallbackMs += callbackMs
            maxCallbackMs = max(maxCallbackMs, callbackMs)
            if callbackMs > 50 {
                JLLogManager.logLevel(.WARN, content: "[AudioStreamer] 单次发送回调耗时 \(String(format: "%.1f", callbackMs))ms chunks=\(sentChunks)")
            }

            if sentChunks % 50 == 0 {
                let percentText = pcm.isEmpty ? "0.0" : String(format: "%.1f", Double(offset) / Double(pcm.count) * 100)
                // 注意：日志底层按 format 解析，内容里不能直接出现未转义的 %
                JLLogManager.logLevel(.DEBUG, content: "[AudioStreamer] 发送进度 chunks=\(sentChunks) percent=\(percentText) elapsed=\(String(format: "%.1f", CFAbsoluteTimeGetCurrent() - startTime))s timerDriftAvg=\(String(format: "%.1f", totalTimerDriftMs / Double(max(sentChunks - 1, 1))))ms maxDrift=\(String(format: "%.1f", maxTimerDriftMs))ms callbackAvg=\(String(format: "%.1f", totalCallbackMs / Double(sentChunks)))ms maxCallback=\(String(format: "%.1f", maxCallbackMs))ms")
            }
        }
        timer.resume()
    }

    private func emitAllBackToBack(
        pcm: Data,
        chunkBytes: Int,
        onChunk: (Data) -> Void,
        onFinished: () -> Void
    ) {
        var offset = 0
        while offset < pcm.count {
            if isCancelled { return }
            let end = min(offset + chunkBytes, pcm.count)
            onChunk(pcm.subdata(in: offset..<end))
            offset = end
        }
        if !isCancelled {
            onFinished()
        }
    }

    private func cancelTimer() {
        emitTimer?.setEventHandler { }
        emitTimer?.cancel()
        emitTimer = nil
    }

    // MARK: - 解码

    private static func decodeToPCM16kMono(url: URL) throws -> Data {
        try PCMAudioDecoder.decodeToPCM16kMono(url: url)
    }
}
