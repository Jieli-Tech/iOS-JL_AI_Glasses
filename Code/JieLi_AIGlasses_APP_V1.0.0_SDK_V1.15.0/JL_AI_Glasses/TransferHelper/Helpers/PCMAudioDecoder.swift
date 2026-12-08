//
//  PCMAudioDecoder.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import JLLogHelper

/// PCM 音频解码工具
///
/// 统一把本地音频转为 16k/16bit/mono PCM，供波形采样与播放使用。
enum PCMAudioDecoder {

    /// 解码到 16k/16bit/mono PCM。
    /// `.pcm` / `.raw` 按裸 PCM 直读（假定 16k/16bit/mono）；其余走 AVFoundation 转码。
    static func decodeToPCM16kMono(url: URL) throws -> Data {
        let ext = url.pathExtension.lowercased()
        if ext == "pcm" || ext == "raw" {
            let data = try Data(contentsOf: url)
            let duration = Double(data.count) / (16000.0 * 2.0)
            JLLogManager.logLevel(.DEBUG, content: "[PCMAudioDecoder] 直读 \(ext) name=\(url.lastPathComponent) size=\(data.count) duration=\(String(format: "%.2f", duration))s")
            return data
        }
        return try decodeViaAVFoundation(url: url)
    }

    /// 将裸 PCM 包成 WAV（供 AVAudioPlayer 播放）
    static func makeWAVData(
        pcm: Data,
        sampleRate: UInt32 = 16000,
        channels: UInt16 = 1,
        bitsPerSample: UInt16 = 16
    ) -> Data {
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

    // MARK: - AVFoundation 转码

    private static func decodeViaAVFoundation(url: URL) throws -> Data {
        let file = try AVAudioFile(forReading: url)
        let srcFormat = file.processingFormat

        guard let dstFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else {
            throw NSError(domain: "PCMAudioDecoder", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "无法创建目标 PCM 格式"])
        }
        guard let converter = AVAudioConverter(from: srcFormat, to: dstFormat) else {
            throw NSError(domain: "PCMAudioDecoder", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "无法创建音频转换器"])
        }

        let srcCapacity: AVAudioFrameCount = 4096
        guard let srcBuffer = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: srcCapacity) else {
            throw NSError(domain: "PCMAudioDecoder", code: -3,
                          userInfo: [NSLocalizedDescriptionKey: "无法创建输入缓冲"])
        }
        let ratio = dstFormat.sampleRate / srcFormat.sampleRate
        let dstCapacity = AVAudioFrameCount(Double(srcCapacity) * ratio) + 1024
        guard let dstBuffer = AVAudioPCMBuffer(pcmFormat: dstFormat, frameCapacity: dstCapacity) else {
            throw NSError(domain: "PCMAudioDecoder", code: -4,
                          userInfo: [NSLocalizedDescriptionKey: "无法创建输出缓冲"])
        }

        var pcm = Data()
        while file.framePosition < file.length {
            try file.read(into: srcBuffer, frameCount: srcCapacity)
            if srcBuffer.frameLength == 0 { break }

            var inputReturned = false
            var error: NSError?
            let status = converter.convert(to: dstBuffer, error: &error) { _, outStatus in
                if inputReturned {
                    outStatus.pointee = .endOfStream
                    return nil
                }
                inputReturned = true
                outStatus.pointee = .haveData
                return srcBuffer
            }
            if let error = error { throw error }
            if status == .haveData || status == .inputRanDry {
                let frameLength = Int(dstBuffer.frameLength)
                let buffer = dstBuffer.audioBufferList.pointee.mBuffers
                if let mData = buffer.mData, frameLength > 0 {
                    let bytesPerFrame = Int(dstFormat.streamDescription.pointee.mBytesPerFrame)
                    pcm.append(Data(bytes: mData, count: frameLength * bytesPerFrame))
                }
            }
        }
        return pcm
    }
}

// MARK: - Data little-endian

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var v = value.littleEndian
        append(Data(bytes: &v, count: MemoryLayout<T>.size))
    }
}
