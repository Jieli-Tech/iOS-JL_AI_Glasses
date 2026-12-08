//
//  ChatVAD.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 本地能量 VAD 事件
enum ChatVADEvent {
    case speechStart
    case speechActivity
    case speechEnd
}

/// 本地能量 VAD 抽象
protocol ChatVADProtocol {

    /// 输入 PCM 帧，返回端点事件（一帧可能触发一个事件）
    @discardableResult
    func feed(pcm: Data) -> ChatVADEvent?

    /// 复位状态机
    func reset()
}

/// 上行 PCM 增益补偿：设备侧解码电平偏低，放大后防溢出
enum ChatPCMGain {

    /// 对 16bit 小端 PCM 应用增益（逐字节解析，避免未对齐 bindMemory）
    static func apply(_ pcm: Data, gain: Double) -> Data {
        guard gain > 0, gain != 1.0, !pcm.isEmpty else { return pcm }
        let raw = [UInt8](pcm)
        var output = Data()
        output.reserveCapacity(raw.count)
        var index = 0
        while index + 1 < raw.count {
            let sample = Int16(bitPattern: UInt16(raw[index]) | (UInt16(raw[index + 1]) << 8))
            let scaled = Double(sample) * gain
            let clamped: Int16
            if scaled > 32767.0 {
                clamped = Int16.max
            } else if scaled < -32768.0 {
                clamped = Int16.min
            } else {
                clamped = Int16(scaled)
            }
            let value = UInt16(bitPattern: clamped)
            output.append(UInt8(value & 0xFF))
            output.append(UInt8((value >> 8) & 0xFF))
            index += 2
        }
        return output
    }
}

/// 本地能量 VAD 状态机（silence → speech → pending → silence）
final class ChatVAD: ChatVADProtocol {

    private enum State {
        case silence
        case speech
        case pending
    }

    /// 每帧时长（20ms）
    private let frameDurationMs = 20
    /// 16k/16bit/mono 每帧字节数
    private let frameBytes = 320

    private let config: ChatConfig.VAD
    private var state: State = .silence
    /// 未对齐帧的残余 PCM
    private var pendingPCM = Data()
    /// 连续语音帧数
    private var speechFrames = 0
    /// 连续静音帧数
    private var silenceFrames = 0
    /// 起始确认：连续超阈值帧数（未确认前仍处于 silence）
    private var startCandidateFrames = 0
    /// 起始确认所需连续帧数（3 帧 = 60ms），抑制瞬态噪声误触发
    private let startConfirmFrames = 3

    // MARK: - 初始化

    init(config: ChatConfig.VAD) {
        self.config = config
    }

    // MARK: - ChatVADProtocol

    func reset() {
        state = .silence
        pendingPCM.removeAll()
        speechFrames = 0
        silenceFrames = 0
        startCandidateFrames = 0
    }

    @discardableResult
    func feed(pcm: Data) -> ChatVADEvent? {
        guard !pcm.isEmpty else { return nil }
        pendingPCM.append(pcm)
        var result: ChatVADEvent?
        var offset = 0
        // 用偏移量取帧，避免 Data.removeFirst 后 startIndex 前移导致绝对索引越界
        while pendingPCM.count - offset >= frameBytes {
            let frame = pendingPCM.subdata(in: offset..<(offset + frameBytes))
            offset += frameBytes
            if let event = processFrame(frame) {
                result = event
            }
        }
        if offset > 0 {
            pendingPCM = pendingPCM.subdata(in: offset..<pendingPCM.count)
        }
        return result
    }

    // MARK: - 状态机

    private func processFrame(_ frame: Data) -> ChatVADEvent? {
        let rms = Self.rms(frame)
        let speechThreshold = state == .silence ? config.startThreshold : config.endThreshold
        let isSpeech = rms >= speechThreshold

        switch state {
        case .silence:
            if isSpeech {
                startCandidateFrames += 1
                guard startCandidateFrames >= startConfirmFrames else { return nil }
                state = .speech
                speechFrames = startCandidateFrames
                silenceFrames = 0
                startCandidateFrames = 0
                JLLogManager.logLevel(.DEBUG, content: "[AIChatVAD] 语音开始")
                return .speechStart
            }
            startCandidateFrames = 0
        case .speech:
            if isSpeech {
                speechFrames += 1
                silenceFrames = 0
                if speechFrames * frameDurationMs >= config.maxUtteranceMs {
                    return finishSpeech()
                }
                return .speechActivity
            } else {
                silenceFrames += 1
                if silenceFrames * frameDurationMs >= config.hangoverMs {
                    state = .pending
                }
            }
        case .pending:
            if isSpeech {
                state = .speech
                speechFrames += 1
                silenceFrames = 0
                return .speechActivity
            } else {
                silenceFrames += 1
                if silenceFrames * frameDurationMs >= config.maxSilenceMs {
                    return finishSpeech()
                }
            }
        }
        return nil
    }

    private func finishSpeech() -> ChatVADEvent? {
        let enoughSpeech = speechFrames * frameDurationMs >= config.minSpeechMs
        state = .silence
        speechFrames = 0
        silenceFrames = 0
        startCandidateFrames = 0
        if enoughSpeech {
            JLLogManager.logLevel(.DEBUG, content: "[AIChatVAD] 语音结束")
            return .speechEnd
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatVAD] 语音过短，丢弃")
        return nil
    }

    // MARK: - RMS

    /// 计算 16bit 小端 PCM 的归一化 RMS（0~1）
    private static func rms(_ frame: Data) -> Double {
        // 逐字节解析小端 Int16，避免 bindMemory 对未对齐 Data 存储的未定义行为
        let samples = frame.withUnsafeBytes { rawBuffer -> [Int16] in
            var result: [Int16] = []
            result.reserveCapacity(rawBuffer.count / 2)
            var index = 0
            while index + 1 < rawBuffer.count {
                let value = UInt16(rawBuffer[index]) | (UInt16(rawBuffer[index + 1]) << 8)
                result.append(Int16(bitPattern: value))
                index += 2
            }
            return result
        }
        guard !samples.isEmpty else { return 0 }
        let squareSum = samples.reduce(into: 0.0) { partial, sample in
            let value = Double(sample) / 32768.0
            partial += value * value
        }
        return (squareSum / Double(samples.count)).squareRoot()
    }
}
