//
//  DeviceFileBrowser.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RxSwift

/// 设备端目录浏览封装，负责分页状态机与 OPUS 过滤
final class DeviceFileBrowser {

    func browse(
        manager: JL_ManagerM,
        deviceUUID: String,
        userId: Int64
    ) -> Observable<DeviceFileBrowseState> {
        Observable.create { observer in
            let cardInfo = manager.getDeviceModel().cardInfo
            Self.logCardStatus(cardInfo, deviceUUID: deviceUUID)
            let primaryName = Self.cardName(AIRecordDeviceFileConfig.primaryBrowseCardType)
            let fallbackName = Self.cardName(AIRecordDeviceFileConfig.fallbackBrowseCardType)
            let targetPath = "/" + AIRecordDeviceFileConfig.recordingPathComponents.joined(separator: "/")

            if Self.isCardOnline(AIRecordDeviceFileConfig.primaryBrowseCardType, cardInfo: cardInfo) {
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 主卡 \(primaryName) 在线，浏览 \(primaryName) 根目录下 \(targetPath)")
                observer.onNext(.browsing(receivedCount: 0))
                let sub = Self.browseRecordingDirectory(
                    manager: manager,
                    cardType: AIRecordDeviceFileConfig.primaryBrowseCardType,
                    deviceUUID: deviceUUID,
                    userId: userId
                )
                .subscribe(onNext: { files in
                    observer.onNext(.finished(files: files))
                    observer.onCompleted()
                }, onError: { error in
                    observer.onNext(.failed(Self.normalizedError(error)))
                    observer.onCompleted()
                })
                return Disposables.create { sub.dispose() }
            }

            if Self.isCardOnline(AIRecordDeviceFileConfig.fallbackBrowseCardType, cardInfo: cardInfo) {
                JLLogManager.logLevel(.WARN, content: "[DeviceFileBrowse] \(primaryName) 不在线，回退 \(fallbackName) 卡浏览根目录")
                observer.onNext(.browsing(receivedCount: 0))
                let sub = Self.browseFlashRoot(manager: manager, deviceUUID: deviceUUID, userId: userId)
                    .subscribe(onNext: { files in
                        observer.onNext(.finished(files: files))
                        observer.onCompleted()
                    }, onError: { error in
                        observer.onNext(.failed(Self.normalizedError(error)))
                        observer.onCompleted()
                    })
                return Disposables.create { sub.dispose() }
            }

            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] \(primaryName) 与 \(fallbackName) 均不在线，无可用存储卡")
            observer.onNext(.failed(.cardUnavailable))
            observer.onCompleted()
            return Disposables.create()
        }
    }

    // MARK: - 录音目录浏览：卡根 -> /JL_REC -> OPUS

    private static func browseRecordingDirectory(
        manager: JL_ManagerM,
        cardType: JL_CardType,
        deviceUUID: String,
        userId: Int64
    ) -> Observable<[DeviceAudioFile]> {
        let components = AIRecordDeviceFileConfig.recordingPathComponents
        guard !components.isEmpty else {
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] recordingPathComponents 未配置，无法定位录音目录")
            return .error(DeviceFileBrowseError.browseFailed("录音目录路径未配置"))
        }
        let targetPath = "/" + components.joined(separator: "/")

        // 优先使用上次记录的录音目录簇号直接浏览，跳过整卡根目录遍历
        if components.count == 1,
           let cachedCluster = cachedRecordingCluster(deviceUUID: deviceUUID, cardType: cardType),
           let model = makeRecordingFolderModel(
                manager: manager,
                cardType: cardType,
                folderName: components[0],
                cluster: cachedCluster
           ) {
            JLLogManager.logLevel(.INFO, content: "[DeviceFileBrowse] 命中录音目录缓存 \(cardName(cardType)):\(targetPath) clus=\(cachedCluster)，跳过根目录浏览")
            return browseDirectory(manager: manager, model: model)
                .map { entries in
                    makeAudioFiles(from: entries, targetPath: targetPath, deviceUUID: deviceUUID, userId: userId)
                }
                .catch { error in
                    JLLogManager.logLevel(.WARN, content: "[DeviceFileBrowse] 缓存目录浏览失败，回退根目录 clus=\(cachedCluster) error=\(error.localizedDescription)")
                    clearRecordingCluster(deviceUUID: deviceUUID, cardType: cardType)
                    // 清掉该目录与根目录缓存，确保回退时能拿到最新目录结构
                    manager.mFileManager.cmdCleanCache(withModel: model)
                    if let rootModel = makeRootModel(manager: manager, cardType: cardType) {
                        manager.mFileManager.cmdCleanCache(withModel: rootModel)
                    }
                    return browseRecordingDirectoryFromRoot(
                        manager: manager,
                        cardType: cardType,
                        deviceUUID: deviceUUID,
                        userId: userId,
                        components: components,
                        targetPath: targetPath
                    )
                }
        }

        return browseRecordingDirectoryFromRoot(
            manager: manager,
            cardType: cardType,
            deviceUUID: deviceUUID,
            userId: userId,
            components: components,
            targetPath: targetPath
        )
    }

    /// 从根目录逐层下钻定位录音目录（首次运行或缓存失效时使用）
    private static func browseRecordingDirectoryFromRoot(
        manager: JL_ManagerM,
        cardType: JL_CardType,
        deviceUUID: String,
        userId: Int64,
        components: [String],
        targetPath: String
    ) -> Observable<[DeviceAudioFile]> {
        guard let rootModel = makeRootModel(manager: manager, cardType: cardType) else {
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 获取 \(cardName(cardType)) 句柄失败，无法构建根目录模型")
            return .error(DeviceFileBrowseError.invalidRootModel)
        }
        JLLogManager.logLevel(.INFO, content: "[DeviceFileBrowse] 目标录音目录 \(cardName(cardType)):\(targetPath)，开始逐层下钻 handle=\(rootModel.fileHandle)")

        var upstream = browseDirectory(manager: manager, model: rootModel)
        for (index, component) in components.enumerated() {
            let currentPath = "/" + components[0...index].joined(separator: "/")
            upstream = upstream.flatMap { entries -> Observable<[JLModel_File]> in
                guard let folder = findFolder(named: component, in: entries) else {
                    let folderNames = entries.compactMap { entry -> String? in
                        entry.fileType == .folder ? entry.fileName : nil
                    }
                    JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 未找到文件夹 name=\(component) 期望路径=\(currentPath) 当前目录可用文件夹=\(folderNames)")
                    return .error(DeviceFileBrowseError.browseFailed("未找到录音目录 \(currentPath)"))
                }
                if index == components.count - 1 {
                    saveRecordingCluster(folder.fileClus, deviceUUID: deviceUUID, cardType: cardType)
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 记录录音目录簇号 name=\(folder.fileName) clus=\(folder.fileClus)")
                }
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 已定位文件夹 name=\(folder.fileName) clus=\(folder.fileClus) 路径=\(currentPath)")
                return browseDirectory(manager: manager, model: makeFolderModel(from: folder))
            }
        }

        return upstream.map { entries in
            makeAudioFiles(from: entries, targetPath: targetPath, deviceUUID: deviceUUID, userId: userId)
        }
    }

    private static func makeAudioFiles(
        from entries: [JLModel_File],
        targetPath: String,
        deviceUUID: String,
        userId: Int64
    ) -> [DeviceAudioFile] {
        let files = filteredOpusFiles(entries)
        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 录音目录 \(targetPath) 浏览完成 条目数=\(entries.count) OPUS文件数=\(files.count)")
        return files.map { file in
            DeviceAudioFile(
                deviceUUID: deviceUUID,
                userId: userId,
                fileName: file.fileName,
                fileClus: file.fileClus,
                fileIndex: file.fileIndex,
                cardType: file.cardType,
                fileHandle: file.fileHandle,
                folderName: file.folderName,
                pathData: file.pathData
            )
        }
    }

    // MARK: - FLASH 根目录浏览

    private static func browseFlashRoot(
        manager: JL_ManagerM,
        deviceUUID: String,
        userId: Int64
    ) -> Observable<[DeviceAudioFile]> {
        guard let rootModel = makeRootModel(manager: manager, cardType: AIRecordDeviceFileConfig.fallbackBrowseCardType) else {
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 获取 FLASH 句柄失败，无法构建根目录模型")
            return .error(DeviceFileBrowseError.invalidRootModel)
        }
        JLLogManager.logLevel(.INFO, content: "[DeviceFileBrowse] 回退浏览 FLASH 根目录 handle=\(rootModel.fileHandle)")

        return browseDirectory(manager: manager, model: rootModel)
            .map { entries in
                let files = filteredOpusFiles(entries)
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] FLASH 根目录浏览完成 条目数=\(entries.count) OPUS文件数=\(files.count)")
                return files.map { file in
                    DeviceAudioFile(
                        deviceUUID: deviceUUID,
                        userId: userId,
                        fileName: file.fileName,
                        fileClus: file.fileClus,
                        fileIndex: file.fileIndex,
                        cardType: file.cardType,
                        fileHandle: file.fileHandle,
                        folderName: file.folderName,
                        pathData: file.pathData
                    )
                }
            }
    }

    // MARK: - 单个目录浏览（分页状态机）

    private static func browseDirectory(manager: JL_ManagerM, model: JLModel_File, refresh: Bool = true) -> Observable<[JLModel_File]> {
        Observable.create { observer in
            let fileManager = manager.mFileManager
            var accumulated: [JLModel_File] = []
            var retryCount = 0
            var disposed = false
            var watchdog: DispatchWorkItem?

            JLLogManager.logLevel(.INFO, content: "[DeviceFileBrowse] 开始浏览目录 name=\(model.fileName) folder=\(model.folderName) clus=\(model.fileClus) handle=\(model.fileHandle)")

            func cancelWatchdog() {
                watchdog?.cancel()
                watchdog = nil
            }

            func finish(with files: [JLModel_File]) {
                guard !disposed else { return }
                disposed = true
                cancelWatchdog()
                observer.onNext(files)
                observer.onCompleted()
            }

            func fail(reason: String) {
                guard !disposed else { return }
                disposed = true
                cancelWatchdog()
                JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 目录浏览失败 name=\(model.fileName) handle=\(model.fileHandle) reason=\(reason)")
                observer.onError(DeviceFileBrowseError.browseFailed(reason))
            }

            /// 单次请求看门狗：设备不回包/不结束时不无限等待，按重试策略收敛
            func scheduleWatchdog() {
                cancelWatchdog()
                let item = DispatchWorkItem {
                    guard !disposed else { return }
                    retryCount += 1
                    JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 浏览请求超时 retry=\(retryCount)/\(AIRecordDeviceFileConfig.browseMaxRetries) name=\(model.fileName)")
                    if retryCount >= AIRecordDeviceFileConfig.browseMaxRetries {
                        fail(reason: "浏览请求超时")
                    } else {
                        requestNextPage()
                    }
                }
                watchdog = item
                DispatchQueue.main.asyncAfter(deadline: .now() + AIRecordDeviceFileConfig.browseRequestTimeout, execute: item)
            }

            func requestNextPage() {
                guard !disposed else { return }
                scheduleWatchdog()
                fileManager.cmdBrowseModel(model, number: AIRecordDeviceFileConfig.browseBatchSize, refresh: refresh) { status, _, _ in
                    guard !disposed else { return }
                    if status != .success {
                        cancelWatchdog()
                        retryCount += 1
                        JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 浏览请求非成功 status=\(statusName(status)) retry=\(retryCount)/\(AIRecordDeviceFileConfig.browseMaxRetries) name=\(model.fileName)")
                        if retryCount >= AIRecordDeviceFileConfig.browseMaxRetries {
                            fail(reason: "浏览请求失败（\(statusName(status))）")
                        } else {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                requestNextPage()
                            }
                        }
                    }
                }
            }

            fileManager.cmdBrowseMonitorResult { array, reason in
                guard !disposed else { return }

                switch reason {
                case .reading:
                    accumulated = (array as? [JLModel_File]) ?? []
                    scheduleWatchdog()

                case .commandEnd:
                    cancelWatchdog()
                    requestNextPage()

                case .folderEnd:
                    accumulated = (array as? [JLModel_File]) ?? []
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 目录读取结束 name=\(model.fileName) 条目数=\(accumulated.count)")
                    finish(with: accumulated)

                case .busy, .dataFail, .unknown:
                    cancelWatchdog()
                    retryCount += 1
                    JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] 目录数据回调异常 reason=\(browseReasonName(reason)) retry=\(retryCount)/\(AIRecordDeviceFileConfig.browseMaxRetries) name=\(model.fileName)")
                    if retryCount >= AIRecordDeviceFileConfig.browseMaxRetries {
                        fail(reason: "目录数据读取失败（\(browseReasonName(reason))）")
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            requestNextPage()
                        }
                    }

                default:
                    break
                }
            }

            requestNextPage()

            return Disposables.create {
                cancelWatchdog()
                disposed = true
            }
        }
    }

    // MARK: - Helpers

    private static func logCardStatus(_ cardInfo: JLModelCardInfo, deviceUUID: String) {
        JLLogManager.logLevel(.INFO, content: "[DeviceFileBrowse] 开始同步设备录音 device=\(deviceUUID)")
        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileBrowse] 存储卡状态 usb=\(cardInfo.usbOnline)(\(handleText(cardInfo.usbHandle))) sd0=\(cardInfo.sd0Online)(\(handleText(cardInfo.sd0Handle))) sd1=\(cardInfo.sd1Online)(\(handleText(cardInfo.sd1Handle))) flash=\(cardInfo.flashOnline)(\(handleText(cardInfo.flashHandle)))")
    }

    private static func normalizedError(_ error: Error) -> DeviceFileBrowseError {
        error as? DeviceFileBrowseError ?? .browseFailed(error.localizedDescription)
    }

    private static func makeRootModel(manager: JL_ManagerM, cardType: JL_CardType) -> JLModel_File? {
        let cardInfo = manager.getDeviceModel().cardInfo
        guard let handleData = cardInfo.getCardHandle(cardType) else {
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] getCardHandle 返回空 handle card=\(cardName(cardType))")
            return nil
        }

        let model = JLModel_File()
        model.fileType = .folder
        model.cardType = cardType
        model.fileHandle = handleData.jlHexString
        model.fileName = AIRecordDeviceFileConfig.browseRootFolderName
        model.folderName = AIRecordDeviceFileConfig.browseRootFolderName
        model.fileClus = AIRecordDeviceFileConfig.browseRootCluster
        model.pathData = nil
        return model
    }

    /// 用缓存的簇号直接构建录音目录模型（父路径为卡根目录 00000000）
    private static func makeRecordingFolderModel(
        manager: JL_ManagerM,
        cardType: JL_CardType,
        folderName: String,
        cluster: UInt32
    ) -> JLModel_File? {
        let cardInfo = manager.getDeviceModel().cardInfo
        guard let handleData = cardInfo.getCardHandle(cardType) else {
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileBrowse] getCardHandle 返回空 handle card=\(cardName(cardType))")
            return nil
        }
        let model = JLModel_File()
        model.fileType = .folder
        model.cardType = cardType
        model.fileHandle = handleData.jlHexString
        model.fileName = folderName
        model.folderName = AIRecordDeviceFileConfig.browseRootFolderName
        model.fileClus = cluster
        model.pathData = Data(count: 4)
        return model
    }

    private static func recordingClusterKey(deviceUUID: String, cardType: JL_CardType) -> String {
        "AIRecordRecordingFolderCluster_\(deviceUUID)_\(cardType.rawValue)"
    }

    private static func cachedRecordingCluster(deviceUUID: String, cardType: JL_CardType) -> UInt32? {
        guard let number = UserDefaults.standard.object(forKey: recordingClusterKey(deviceUUID: deviceUUID, cardType: cardType)) as? NSNumber else {
            return nil
        }
        return UInt32(truncating: number)
    }

    private static func saveRecordingCluster(_ cluster: UInt32, deviceUUID: String, cardType: JL_CardType) {
        UserDefaults.standard.set(NSNumber(value: cluster), forKey: recordingClusterKey(deviceUUID: deviceUUID, cardType: cardType))
    }

    private static func clearRecordingCluster(deviceUUID: String, cardType: JL_CardType) {
        UserDefaults.standard.removeObject(forKey: recordingClusterKey(deviceUUID: deviceUUID, cardType: cardType))
    }

    private static func makeFolderModel(from entry: JLModel_File) -> JLModel_File {
        let model = JLModel_File()
        model.fileType = .folder
        model.cardType = entry.cardType
        model.fileHandle = entry.fileHandle
        model.fileName = entry.fileName
        model.folderName = entry.folderName
        model.fileClus = entry.fileClus
        model.pathData = entry.pathData
        return model
    }

    private static func findFolder(named name: String, in entries: [JLModel_File]) -> JLModel_File? {
        entries.first { entry in
            entry.fileType == .folder && entry.fileName.uppercased() == name.uppercased()
        }
    }

    private static func filteredOpusFiles(_ files: [JLModel_File]) -> [JLModel_File] {
        files.filter { file in
            guard file.fileType == .file else { return false }
            let ext = (file.fileName as NSString).pathExtension.uppercased()
            return AIRecordDeviceFileConfig.allowedExtensions.contains(ext)
        }
    }

    private static func isCardOnline(_ cardType: JL_CardType, cardInfo: JLModelCardInfo) -> Bool {
        switch cardType {
        case .USB:
            return cardInfo.usbOnline
        case .SD_0:
            return cardInfo.sd0Online
        case .SD_1:
            return cardInfo.sd1Online
        case .FLASH:
            return cardInfo.flashOnline
        case .FLASH2:
            return cardInfo.flash2Online
        case .FLASH3:
            return cardInfo.flash3Online
        default:
            return false
        }
    }

    private static func cardName(_ cardType: JL_CardType) -> String {
        switch cardType {
        case .USB:
            return "USB"
        case .SD_0:
            return "SD0"
        case .SD_1:
            return "SD1"
        case .FLASH:
            return "FLASH"
        case .FLASH2:
            return "FLASH2"
        case .FLASH3:
            return "FLASH3"
        default:
            return "未知(\(cardType.rawValue))"
        }
    }

    private static func handleText(_ handle: Data?) -> String {
        handle?.jlHexString ?? "nil"
    }

    private static func statusName(_ status: JL_CMDStatus) -> String {
        switch status {
        case .success:
            return "success(0x00)"
        case .fail:
            return "fail(0x01)"
        case .unknownCmd:
            return "unknownCmd(0x02)"
        case .busy:
            return "busy(0x03)"
        case .noResponse:
            return "noResponse(0x04)"
        case .crcErr:
            return "crcErr(0x05)"
        case .dataCrcErr:
            return "dataCrcErr(0x06)"
        case .paramErr:
            return "paramErr(0x07)"
        case .overLimit:
            return "overLimit(0x08)"
        case .lrcError:
            return "lrcError(0x09)"
        default:
            return "unknown(0x\(String(status.rawValue, radix: 16)))"
        }
    }

    private static func browseReasonName(_ reason: JL_BrowseReason) -> String {
        switch reason {
        case .commandEnd:
            return "commandEnd"
        case .folderEnd:
            return "folderEnd"
        case .playSuccess:
            return "playSuccess"
        case .busy:
            return "busy"
        case .dataFail:
            return "dataFail"
        case .reading:
            return "reading"
        case .unknown:
            return "unknown"
        default:
            return "raw(\(reason.rawValue))"
        }
    }
}

extension Data {
    var jlHexString: String {
        map { String(format: "%02X", $0) }.joined()
    }
}
