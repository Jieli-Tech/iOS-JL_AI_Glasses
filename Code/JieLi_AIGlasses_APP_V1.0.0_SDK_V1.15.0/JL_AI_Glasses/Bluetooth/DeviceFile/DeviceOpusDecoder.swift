//
//  DeviceOpusDecoder.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLAudioUnitKit
import JLLogHelper
import RxSwift

/// 杰理无头 OPUS -> PCM 解码器
final class DeviceOpusDecoder: NSObject {

    private var decoder: JLOpusDecoder?
    private var delegateCallbackCount = 0
    private var delegateCallbackBytes = 0

    func decode(opusURL: URL, pcmURL: URL) -> Observable<URL> {
        Observable.create { observer in
            self.delegateCallbackCount = 0
            self.delegateCallbackBytes = 0

            let format = JLOpusFormat.defaultFormats()
            // 解码目标：16bit 有符号小端 PCM，采样率 16kHz，单声道
            format.sampleRate = 16000
            format.channels = 1
            format.frameDuration = 20
            format.bitRate = 16000
            format.usVoipSlik = false
            // 设备端为无头 OPUS，无文件头
            format.hasDataHeader = false

            Self.logDecodeInput(opusURL: opusURL, format: format)

            if self.decoder == nil {
                self.decoder = JLOpusDecoder(decoder: format, delegate: self)
            }else{
                self.decoder?.resetOpusFramet(format)
            }

            let startTime = CFAbsoluteTimeGetCurrent()
            // 录音文件可能达到数分钟，使用 SDK 的大文件流式解码接口
            // chunkBytes / aggregateThreshold 传 0 表示按设备内存自动选择
            JLLogManager.logLevel(.DEBUG, content: "[DeviceOpusDecoder] 使用大文件解码接口 chunkBytes=auto aggregate=auto")
            try? FileManager.default.removeItem(at: pcmURL)
            self.decoder?.opusDecodeLargeFileEx(
                opusURL.path,
                output: pcmURL.path,
                chunkBytes: 0,
                aggregateThreshold: 0
            ) { outputPath, error in
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                if let error = error {
                    JLLogManager.logLevel(.ERROR, content: "[DeviceOpusDecoder] 解码失败 elapsed=\(String(format: "%.0f", elapsedMs))ms error=\(error.localizedDescription) callbackCount=\(self.delegateCallbackCount) callbackBytes=\(self.delegateCallbackBytes)")
                    observer.onError(error)
                } else if let outputPath = outputPath, !outputPath.isEmpty {
                    Self.logDecodeStats(
                        opusURL: opusURL,
                        pcmURL: pcmURL,
                        format: format,
                        elapsedMs: elapsedMs,
                        callbackCount: self.delegateCallbackCount,
                        callbackBytes: self.delegateCallbackBytes
                    )
                    observer.onNext(URL(fileURLWithPath: outputPath))
                    observer.onCompleted()
                } else {
                    JLLogManager.logLevel(.ERROR, content: "[DeviceOpusDecoder] 解码失败: 输出路径为空 callbackCount=\(self.delegateCallbackCount) callbackBytes=\(self.delegateCallbackBytes)")
                    observer.onError(NSError(domain: "DeviceOpusDecoder", code: -1, userInfo: [NSLocalizedDescriptionKey: "输出路径为空"]))
                }
            }

            return Disposables.create {
                self.decoder?.opusOnRelease()
            }
        }
    }

    private static func logDecodeInput(opusURL: URL, format: JLOpusFormat) {
        let opusBytes = fileSize(opusURL)
        let header = hexPreview(opusURL)
        JLLogManager.logLevel(.DEBUG, content: "[DeviceOpusDecoder] 输入 name=\(opusURL.lastPathComponent) size=\(opusBytes) header=[\(header)]")
        JLLogManager.logLevel(.DEBUG, content: "[DeviceOpusDecoder] 格式 sampleRate=\(format.sampleRate) channels=\(format.channels) frameDuration=\(format.frameDuration) frameSize=\(format.frameSize) dataSize=\(format.dataSize) bitRate=\(format.bitRate) hasDataHeader=\(format.hasDataHeader) voipSlik=\(format.usVoipSlik)")
    }

    /// 按无头定长帧估算期望 PCM 长度，识别解码截断
    private static func logDecodeStats(
        opusURL: URL,
        pcmURL: URL,
        format: JLOpusFormat,
        elapsedMs: Double,
        callbackCount: Int,
        callbackBytes: Int
    ) {
        let opusBytes = fileSize(opusURL)
        let pcmBytes = fileSize(pcmURL)
        let duration = Double(pcmBytes) / (Double(format.sampleRate) * Double(format.channels) * 2)
        let dataSize = Int(format.dataSize)
        let frames = dataSize > 0 ? opusBytes / dataSize : 0
        let remainder = dataSize > 0 ? opusBytes % dataSize : 0
        let expectedPcm = frames * Int(format.frameSize) * Int(format.channels) * 2

        let message = "[DeviceOpusDecoder] 解码统计 opus=\(opusBytes) pcm=\(pcmBytes) duration=\(String(format: "%.2f", duration))s frames≈\(frames) remainder=\(remainder) expectedPcm≈\(expectedPcm) elapsed=\(String(format: "%.0f", elapsedMs))ms callbackCount=\(callbackCount) callbackBytes=\(callbackBytes)"
        if expectedPcm > 0 && pcmBytes < expectedPcm / 2 {
            JLLogManager.logLevel(.WARN, content: "\(message) 疑似解码截断")
        } else if remainder != 0 {
            JLLogManager.logLevel(.WARN, content: "\(message) OPUS 长度无法被 dataSize 整除，帧可能错位")
        } else {
            JLLogManager.logLevel(.DEBUG, content: message)
        }
    }

    private static func hexPreview(_ url: URL, maxLength: Int = 16) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "nil" }
        defer { try? handle.close() }
        let data = handle.readData(ofLength: maxLength)
        return data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    private static func fileSize(_ url: URL) -> Int {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return 0
        }
        return size.intValue
    }
}

extension DeviceOpusDecoder: JLOpusDecoderDelegate {

    func opusDecoder(_ decoder: JLOpusDecoder, data: Data?, error: Error?) {
        if let data = data {
            delegateCallbackCount += 1
            delegateCallbackBytes += data.count
        }
        if let error = error {
            JLLogManager.logLevel(.WARN, content: "[DeviceOpusDecoder] 帧解码回调异常 count=\(delegateCallbackCount) bytes=\(delegateCallbackBytes) error=\(error.localizedDescription)")
        }
    }
}
