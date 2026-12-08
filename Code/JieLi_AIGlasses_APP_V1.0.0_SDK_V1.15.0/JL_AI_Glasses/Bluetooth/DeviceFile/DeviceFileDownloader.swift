//
//  DeviceFileDownloader.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RxSwift

/// 设备文件簇号下载与解码编排
final class DeviceFileDownloader {

    func download(
        file: DeviceAudioFile,
        manager: JL_ManagerM,
        opusURL: URL,
        pcmURL: URL
    ) -> Observable<DeviceDownloadProgress> {
        Observable.create { observer in
            let fileManager = manager.mFileManager
            fileManager.setCurrentFileHandleType(Self.handleType(for: file.cardType))

            let directory = opusURL.deletingLastPathComponent()
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
            } catch {
                observer.onError(error)
                return Disposables.create()
            }

            FileManager.default.createFile(atPath: opusURL.path, contents: nil, attributes: nil)
            guard let outputHandle = try? FileHandle(forWritingTo: opusURL) else {
                let error = NSError(domain: "DeviceFileDownloader", code: -1, userInfo: [NSLocalizedDescriptionKey: "创建本地文件失败"])
                observer.onError(error)
                return Disposables.create()
            }

            var innerDisposable: Disposable?
            var disposed = false
            var expectedSize: UInt32 = 0
            var receivedBytes = 0

            fileManager.cmdFileReadContent(withFileClus: file.fileClus) { result, size, data, progress in
                guard !disposed else { return }

                switch result {
                case .start:
                    expectedSize = size
                    receivedBytes = 0
                    try? outputHandle.truncate(atOffset: 0)
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceFileDownload] 开始下载 file=\(file.fileName) cluster=\(file.fileClus) deviceSize=\(size)")

                case .reading:
                    if let data = data {
                        outputHandle.write(data)
                        receivedBytes += data.count
                    }
                    observer.onNext(DeviceDownloadProgress(
                        completedCount: 0,
                        totalCount: 0,
                        currentFileName: file.fileName,
                        currentFileProgress: progress,
                        overallProgress: progress
                    ))

                case .end:
                    try? outputHandle.close()
                    // 设备报告的文件大小与实际写入不一致，说明传输被截断，禁止用残文件解码
                    if expectedSize > 0 && receivedBytes != Int(expectedSize) {
                        let message = "录音文件下载不完整: \(file.fileName) deviceSize=\(expectedSize) received=\(receivedBytes)"
                        JLLogManager.logLevel(.ERROR, content: "[DeviceFileDownload] \(message)")
                        try? FileManager.default.removeItem(at: opusURL)
                        observer.onError(NSError(domain: "DeviceFileDownloader", code: -1, userInfo: [NSLocalizedDescriptionKey: message]))
                        return
                    }
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceFileDownload] 下载完成 file=\(file.fileName) deviceSize=\(expectedSize) received=\(receivedBytes) opusFileSize=\(Self.fileSize(opusURL))")
                    let decoder = DeviceOpusDecoder()
                    innerDisposable = decoder.decode(opusURL: opusURL, pcmURL: pcmURL)
                        .subscribe(onNext: { _ in
                            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileDownload] 解码完成 file=\(file.fileName) opusFileSize=\(Self.fileSize(opusURL)) pcmFileSize=\(Self.fileSize(pcmURL))")
                            observer.onNext(DeviceDownloadProgress(
                                completedCount: 1,
                                totalCount: 1,
                                currentFileName: file.fileName,
                                currentFileProgress: 1,
                                overallProgress: 1
                            ))
                            observer.onCompleted()
                        }, onError: { error in
                            observer.onError(error)
                        })

                case .fail, .crcFail, .null, .dataError, .cancel:
                    try? outputHandle.close()
                    try? FileManager.default.removeItem(at: opusURL)
                    let message = Self.message(for: result)
                    observer.onError(NSError(domain: "DeviceFileDownloader", code: -1, userInfo: [NSLocalizedDescriptionKey: message]))

                default:
                    break
                }
            }

            return Disposables.create {
                disposed = true
                innerDisposable?.dispose()
                try? outputHandle.close()
            }
        }
    }

    private static func handleType(for cardType: JL_CardType) -> JL_FileHandleType {
        switch cardType {
        case .USB:
            return .USB
        case .SD_0:
            return .SD_0
        case .SD_1:
            return .SD_1
        case .FLASH:
            return .FLASH
        case .FLASH2:
            return .FLASH2
        case .FLASH3:
            return .FLASH3
        default:
            return .SD_0
        }
    }

    private static func fileSize(_ url: URL) -> Int {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return 0
        }
        return size.intValue
    }

    private static func message(for result: JL_FileContentResult) -> String {
        switch result {
        case .crcFail:
            return "设备文件 CRC 校验失败"
        case .null:
            return "设备文件不存在"
        case .dataError:
            return "设备文件数据错误"
        case .cancel:
            return "设备文件读取已取消"
        default:
            return "设备文件读取失败"
        }
    }
}
