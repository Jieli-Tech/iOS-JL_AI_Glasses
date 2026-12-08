//
//  JLAudioRecoder.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVFoundation
import JLLogHelper

// MARK: - 录音配置

struct RecorderConfig {
    let sampleRate: Double
    let bitDepth: Int
    let channels: AVAudioChannelCount
    let bufferSize: AVAudioFrameCount

    var commonFormat: AVAudioCommonFormat {
        switch bitDepth {
        case 32: return .pcmFormatFloat32
        default: return .pcmFormatInt16
        }
    }

    var bytesPerFrame: Int { (bitDepth / 8) * Int(channels) }

    static let `default` = RecorderConfig(
        sampleRate: 16000,
        bitDepth: 16,
        channels: 1,
        bufferSize: 1024
    )
}

// MARK: - 主录音类

class JLAudioRecoder {
    static let shared = JLAudioRecoder()

    private var audioEngine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private var frameCallback: ((Data) -> Void)?
    private var isRecording = false

    /// 回调帧计数器（前 N 帧打日志）
    private var callbackFrameCount: Int = 0

    /// 按帧回调 PCM 数据（不写入文件）
    func startRecording(frameCallback: @escaping (Data) -> Void,
                        config: RecorderConfig = .default) throws {
        self.frameCallback = frameCallback
        self.callbackFrameCount = 0
        try commonStart(config: config)
        installTap(config: config)
        try startEngine()
    }

    func stop() {
        JLLogManager.logLevel(.DEBUG, content: "[AudioRec] ⏹ 停止录音, 共 \(callbackFrameCount) 帧")
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        isRecording = false
        frameCallback = nil
    }

    func destroy() {
        stop()
        audioEngine = nil
        converter = nil
    }

    // MARK: - Private

    private func commonStart(config: RecorderConfig) throws {
        guard PermissionManager.shared.status(for: .microphone).isUsable else {
            throw NSError(domain: "JLAudioRecoder", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "麦克风权限未授权"])
        }
        try JLAudioSessionManager.shared.activateForSimulTranslate()

        audioEngine = AVAudioEngine()
        guard let inputNode = audioEngine?.inputNode else {
            throw NSError(domain: "JLAudioRecoder", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "AVAudioEngine 初始化失败"])
        }

        let inputFormat = inputNode.outputFormat(forBus: 0)
        JLLogManager.logLevel(.DEBUG, content: "[AudioRec] 输入格式: \(inputFormat.sampleRate)Hz/\(inputFormat.channelCount)ch")

        let outputFormat = AVAudioFormat(
            commonFormat: config.commonFormat,
            sampleRate: config.sampleRate,
            channels: config.channels,
            interleaved: false
        )!
        converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        JLLogManager.logLevel(.DEBUG, content: "[AudioRec] 目标格式: \(outputFormat.sampleRate)Hz/\(outputFormat.channelCount)ch/\(config.bitDepth)bit")
    }

    private func installTap(config: RecorderConfig) {
        guard let engine = audioEngine,
              let converter = converter else { return }
        let outFmt = converter.outputFormat

        let inputNode = engine.inputNode
        inputNode.installTap(onBus: 0,
                             bufferSize: config.bufferSize,
                             format: inputNode.outputFormat(forBus: 0)) { [weak self] buffer, _ in
            guard let self = self else { return }
            let frameCount = AVAudioFrameCount(Double(buffer.frameLength) * outFmt.sampleRate / buffer.format.sampleRate)
            guard let pcmBuffer = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: frameCount) else { return }

            var error: NSError?
            _ = converter.convert(to: pcmBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }
            if error != nil { return }

            let byteCount = Int(pcmBuffer.frameLength) * config.bytesPerFrame
            let mBuf = pcmBuffer.audioBufferList.pointee.mBuffers
            guard let dataPtr = mBuf.mData else { return }
            let data = Data(bytes: dataPtr, count: byteCount)

            // 前 3 帧打日志确认数据流
            self.callbackFrameCount += 1
            self.frameCallback?(data)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AudioRec] ✅ Tap 已安装, bufferSize=\(config.bufferSize)")
    }

    private func startEngine() throws {
        guard let engine = audioEngine, !isRecording else { return }
        try engine.start()
        isRecording = true
        JLLogManager.logLevel(.DEBUG, content: "[AudioRec] ✅ 引擎已启动, isRecording=true")
    }
}
