//
//  WaveformSampler.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// PCM 波形采样器：按时间（每秒 N 个采样点）产出振幅数组，供滚动波形使用
enum WaveformSampler {

    /// 采样波形。`samplesPerSecond` 为每秒采样点数量（默认 30）。
    static func sample(url: URL, samplesPerSecond: Double = 30) throws -> [Float] {
        let pcm = try PCMAudioDecoder.decodeToPCM16kMono(url: url)
        return downsample(pcm: pcm, samplesPerSecond: samplesPerSecond)
    }

    /// 对 16k/16bit/mono PCM 按时间分桶，做峰值归一化
    static func downsample(pcm: Data, samplesPerSecond: Double) -> [Float] {
        let sampleRate = 16000
        let framesPerBucket = max(1, Int(Double(sampleRate) / max(1, samplesPerSecond)))
        let totalFrames = pcm.count / MemoryLayout<Int16>.size
        guard totalFrames > 0 else { return [] }

        let bucketCount = (totalFrames + framesPerBucket - 1) / framesPerBucket
        var amplitudes: [Float] = []
        amplitudes.reserveCapacity(bucketCount)

        pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            var offset = 0
            while offset < totalFrames {
                let end = min(offset + framesPerBucket, totalFrames)
                var peak: Int32 = 0
                for j in offset..<end {
                    let value = abs(Int32(samples[j]))
                    if value > peak { peak = value }
                }
                amplitudes.append(Float(peak) / Float(Int16.max))
                offset = end
            }
        }
        return amplitudes
    }
}
