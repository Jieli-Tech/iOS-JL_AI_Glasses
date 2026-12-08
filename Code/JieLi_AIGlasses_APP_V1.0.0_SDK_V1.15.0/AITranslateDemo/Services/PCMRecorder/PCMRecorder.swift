//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import AVFoundation
import os.log

/// PCM 录音模块 — AVAudioEngine 采集 16kHz 16bit mono PCM
class PCMRecorder: NSObject {

    // MARK: - Properties

    private(set) var isRecording = false

    /// 每 40ms 回调一帧 PCM Data（1280 bytes）
    var onAudioData: ((Data) -> Void)?

    /// 录音错误回调
    var onError: ((Error) -> Void)?

    /// 麦克风权限被拒绝回调
    var onPermissionDenied: (() -> Void)?

    private let engine = AVAudioEngine()
    private let sampleRate: Double = 16000
    private let frameSamples = 640  // 40ms @ 16kHz

    // MARK: - Public API

    /// 请求麦克风权限
    func requestPermission(completion: @escaping (Bool) -> Void) {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            completion(true)
        case .denied:
            onPermissionDenied?()
            completion(false)
        case .undetermined:
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                DispatchQueue.main.async {
                    if !granted { self?.onPermissionDenied?() }
                    completion(granted)
                }
            }
        @unknown default:
            completion(false)
        }
    }

    /// 开始录音
    func startRecording() throws {
        guard !isRecording else { return }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .allowBluetooth])
        try session.setPreferredSampleRate(sampleRate)
        try session.setActive(true)

        let recordingFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        ) ?? {
            // Fallback: 如果硬件不支持 Int16，用 Float32 + 手动转换
            return AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: 1,
                interleaved: false
            )
        }()
        guard let recordingFormat = recordingFormat else {
            throw RecorderError.formatNotSupported
        }

        let inputNode = engine.inputNode

        // 以 recordingFormat (16kHz mono) 安装 tap，AVAudioEngine 自动完成采样率转换
        inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(frameSamples), format: recordingFormat) { [weak self] buffer, _ in
            self?.processBuffer(buffer, format: recordingFormat)
        }

        engine.prepare()
        try engine.start()
        isRecording = true
        os_log(.info, "PCMRecorder started (format: %{public}@)", recordingFormat.description)
    }

    /// 停止录音
    func stopRecording() {
        guard isRecording else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        os_log(.info, "PCMRecorder stopped")
    }

    // MARK: - Private

    private func processBuffer(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) {
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return }

        var pcmData = Data(capacity: frameLength * 2)

        if format.commonFormat == .pcmFormatInt16,
           let channelData = buffer.int16ChannelData {
            // 硬件支持 Int16，直接拷贝
            let samples = UnsafeBufferPointer(start: channelData[0], count: frameLength)
            for sample in samples {
                var littleEndian = sample.littleEndian
                pcmData.append(Data(bytes: &littleEndian, count: 2))
            }
        } else if let channelData = buffer.floatChannelData {
            // Float32 → Int16 (little-endian), 单声道
            let samples = channelData[0]
            for i in 0 ..< frameLength {
                let clamped = max(-1.0, min(1.0, samples[i]))
                let sample = Int16(clamped * Float(Int16.max))
                var littleEndian = sample.littleEndian
                pcmData.append(Data(bytes: &littleEndian, count: 2))
            }
        }

        DispatchQueue.main.async { [weak self] in
            self?.onAudioData?(pcmData)
        }
    }
}

enum RecorderError: Error {
    case formatNotSupported
    case engineStartFailed
}
