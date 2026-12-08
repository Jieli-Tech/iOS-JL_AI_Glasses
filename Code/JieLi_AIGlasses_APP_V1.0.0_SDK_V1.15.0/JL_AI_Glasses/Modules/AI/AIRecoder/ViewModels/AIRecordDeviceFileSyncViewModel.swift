//
//  AIRecordDeviceFileSyncViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RxCocoa
import RxSwift

/// 设备端录音同步编排：浏览 -> 簇号比对 -> 串行下载 -> 解码 PCM -> 落库
///
/// **单例**：录音结束后由 `DeviceAudioRecordService` 自动触发同步，与「录音记录」页
/// 手动触发共用同一实例，保证 `transferState` / `didChange` 全局一致，
/// 页面能实时看到自动同步的进度与结果。
/// 转写不再自动执行，由用户在录音记录页手动发起。
final class AIRecordDeviceFileSyncViewModel {

    static let shared = AIRecordDeviceFileSyncViewModel()

    let transferState = BehaviorRelay<AIRecordTransferState>(value: .none)
    let isBrowsingFiles = BehaviorRelay<Bool>(value: false)
    let isDownloading = BehaviorRelay<Bool>(value: false)
    let didChange = PublishRelay<Void>()

    private let disposeBag = DisposeBag()
    private let browser = DeviceFileBrowser()
    private let downloader = DeviceFileDownloader()

    private var pendingFiles: [DeviceAudioFile] = []

    /// 当前下载批次状态：支持下载过程中追加新录音
    private var downloadCompletedCount = 0
    private var downloadRunClusters = Set<UInt32>()
    private var downloadManager: JL_ManagerM?
    private var downloadDeviceUUID: String?
    private var downloadUserId: Int64 = 0
    private var currentDownloadFile: DeviceAudioFile?
    private var downloadDisposable: Disposable?

    /// 本次浏览结束后是否自动接下载（仅自动触发路径置 true）
    private var autoDownloadAfterBrowse = false

    /// 转写期间被延后的浏览请求
    private var deferredSyncRequested = false
    private var syncDeferGate: Disposable?
    /// 下载完成提示自动隐藏任务
    private var successHideWorkItem: DispatchWorkItem?

    private init() { }

    // MARK: - Public

    func startSync() {
        // 仅浏览不可并发；下载中可以再次浏览，用于发现新录音并追加到下载队列
        guard !isBrowsingFiles.value else {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 已有浏览任务进行中，忽略本次触发")
            return
        }
        // 转写期间不碰设备文件通道，浏览请求延后到转写结束，避免打断当前转写
        guard !RecognitionEngine.shared.isRecognizing else {
            deferredSyncRequested = true
            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 转写进行中，浏览请求延后到转写结束")
            waitForRecognitionToFinishThenSync()
            return
        }
        guard let (manager, uuid) = currentManagerAndDeviceUUID() else {
            autoDownloadAfterBrowse = false
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileSync] 未连接设备，无法同步录音")
            transferState.accept(.failed(message: "未连接设备"))
            return
        }

        let userId = DeviceDatabaseManager.shared.currentUserId ?? 0
        JLLogManager.logLevel(.INFO, content: "[DeviceFileSync] 开始浏览设备录音 device=\(uuid) userId=\(userId)")
        isBrowsingFiles.accept(true)

        browser.browse(manager: manager, deviceUUID: uuid, userId: userId)
            .subscribe(onNext: { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .finished(let files):
                    JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 设备录音浏览成功 device=\(uuid) 文件数=\(files.count)")
                    self.reconcile(files: files, deviceUUID: uuid, userId: userId)
                case .failed(let error):
                    JLLogManager.logLevel(.ERROR, content: "[DeviceFileSync] 设备录音浏览失败 device=\(uuid) error=\(error.localizedDescription)")
                    self.isBrowsingFiles.accept(false)
                    self.autoDownloadAfterBrowse = false
                    self.transferState.accept(.failed(message: error.localizedDescription))
                default:
                    break
                }
            }, onError: { [weak self] error in
                JLLogManager.logLevel(.ERROR, content: "[DeviceFileSync] 设备录音浏览异常 device=\(uuid) error=\(error.localizedDescription)")
                self?.isBrowsingFiles.accept(false)
                self?.autoDownloadAfterBrowse = false
                self?.transferState.accept(.failed(message: error.localizedDescription))
            }, onCompleted: { [weak self] in
                self?.isBrowsingFiles.accept(false)
            })
            .disposed(by: disposeBag)
    }

    /// 自动同步闭环：浏览 → 有新文件则自动下载 → 落库
    ///
    /// 供录音结束后自动触发使用；「录音记录」页的手动入口保持原有
    /// 「先提示、用户点下载」行为，不走此路径。
    func autoSyncAndDownload() {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 开始自动同步（浏览 + 下载）")
        autoDownloadAfterBrowse = true
        startSync()
    }

    func downloadPendingFiles() {
        guard !isDownloading.value else {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 正在下载中，新文件已留在队列等待续传")
            return
        }
        guard !pendingFiles.isEmpty else { return }
        guard let (manager, uuid) = currentManagerAndDeviceUUID() else {
            transferState.accept(.failed(message: "未连接设备"))
            return
        }

        downloadCompletedCount = 0
        downloadRunClusters = Set(pendingFiles.map { $0.fileClus })
        downloadManager = manager
        downloadDeviceUUID = uuid
        downloadUserId = DeviceDatabaseManager.shared.currentUserId ?? 0
        currentDownloadFile = nil
        isDownloading.accept(true)

        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 开始下载批次 count=\(pendingFiles.count)")
        drainDownloadQueue()
    }

    /// 串行消费待下载队列；下载中追加的新文件会被同一循环继续消费
    private func drainDownloadQueue() {
        guard let manager = downloadManager, let uuid = downloadDeviceUUID else {
            finishDownloadRun()
            return
        }
        guard !pendingFiles.isEmpty else {
            finishDownloadRun()
            return
        }

        let file = pendingFiles.removeFirst()
        currentDownloadFile = file
        let index = downloadCompletedCount
        let total = downloadCompletedCount + pendingFiles.count + 1
        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 继续下载 index=\(index + 1)/\(total) file=\(file.fileName) 队列剩余=\(pendingFiles.count)")
        transferState.accept(.transferring(completed: index + 1, total: total, fileName: file.fileName, progress: 0))

        downloadDisposable = downloadAndStore(
            file: file,
            index: index,
            total: total,
            manager: manager,
            deviceUUID: uuid,
            userId: downloadUserId
        )
        .subscribe(onNext: { _ in
        }, onError: { [weak self] error in
            guard let self = self else { return }
            // 失败文件放回队首，下次重试；剩余队列保留
            if let failedFile = self.currentDownloadFile,
               !self.pendingFiles.contains(where: { $0.fileClus == failedFile.fileClus }) {
                self.pendingFiles.insert(failedFile, at: 0)
            }
            self.currentDownloadFile = nil
            self.downloadDisposable = nil
            self.isDownloading.accept(false)
            self.downloadManager = nil
            self.downloadDeviceUUID = nil
            self.downloadRunClusters.removeAll()
            self.transferState.accept(.failed(message: error.localizedDescription))
            JLLogManager.logLevel(.ERROR, content: "[DeviceFileSync] 下载失败，剩余 \(self.pendingFiles.count) 个文件待重试")
        }, onCompleted: { [weak self] in
            guard let self = self else { return }
            self.currentDownloadFile = nil
            self.downloadDisposable = nil
            self.downloadCompletedCount += 1
            self.drainDownloadQueue()
        })
    }

    private func finishDownloadRun() {
        let completed = downloadCompletedCount
        isDownloading.accept(false)
        pendingFiles.removeAll()
        downloadRunClusters.removeAll()
        downloadManager = nil
        downloadDeviceUUID = nil
        currentDownloadFile = nil
        downloadDisposable = nil

        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 下载批次结束 count=\(completed)")
        showSuccessThenAutoHide(count: completed)
        didChange.accept(())
    }

    /// 下载完成提示展示 4 秒后自动隐藏
    private func showSuccessThenAutoHide(count: Int) {
        successHideWorkItem?.cancel()
        transferState.accept(.success(count: count))
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if case .success = self.transferState.value {
                self.transferState.accept(.none)
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 下载完成提示自动隐藏")
            }
            self.successHideWorkItem = nil
        }
        successHideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
    }

    // MARK: - Reconcile（只按簇号比对）

    private func reconcile(files: [DeviceAudioFile], deviceUUID: String, userId: Int64) {
        isBrowsingFiles.accept(false)
        guard !files.isEmpty else {
            if !isDownloading.value {
                transferState.accept(.none)
            }
            handleAutoDownloadIfNeeded()
            return
        }

        let localRecords = DeviceAudioFileDataManager.shared.fetchAll(userId: userId, deviceUUID: deviceUUID)
        let localByCluster = Dictionary(uniqueKeysWithValues: localRecords.map { ($0.fileCluster, $0) })
        let directory = Self.deviceAudioDirectory(userId: userId, deviceUUID: deviceUUID)

        var pending: [DeviceAudioFile] = []
        for file in files {
            guard let record = localByCluster[file.fileClus] else {
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 需要下载（本地无缓存记录） file=\(file.fileName) cluster=\(file.fileClus)")
                pending.append(file)
                continue
            }

            let localOpus = directory.appendingPathComponent(record.localOpusPath)
            let localPcm = directory.appendingPathComponent(record.localPcmPath)
            let opusSize = record.localOpusPath.isEmpty ? 0 : Self.fileSize(localOpus)
            let pcmSize = record.localPcmPath.isEmpty ? 0 : Self.fileSize(localPcm)
            let localExists = opusSize > 0 && pcmSize > 0
            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 簇号比对 file=\(file.fileName) cluster=\(file.fileClus) opusSize=\(opusSize) pcmSize=\(pcmSize) localOpus=\(localOpus.path)")

            if localExists {
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 跳过下载（簇号一致且文件存在） file=\(file.fileName)")
                continue
            }

            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 需要下载（本地文件缺失或不完整） file=\(file.fileName)")
            pending.append(file)
        }

        if isDownloading.value {
            // 下载中：只追加队列里没有的新文件，不覆盖正在消费的队列
            let queued = Set(self.pendingFiles.map { $0.fileClus })
            let additions = pending.filter {
                !queued.contains($0.fileClus) && !self.downloadRunClusters.contains($0.fileClus)
            }
            if !additions.isEmpty {
                self.pendingFiles.append(contentsOf: additions)
                self.downloadRunClusters.formUnion(additions.map { $0.fileClus })
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 下载中追加新文件 \(additions.count) 个，队列剩余 \(self.pendingFiles.count)")
            } else {
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 下载中浏览完成，无新增文件")
            }
        } else {
            self.pendingFiles = pending
            if pending.isEmpty {
                transferState.accept(.none)
            } else {
                transferState.accept(.hasNews(count: pending.count))
            }
        }
        handleAutoDownloadIfNeeded()
    }

    /// 自动触发路径：浏览完成后立即接下载
    ///
    /// 手动路径不置位 `autoDownloadAfterBrowse`，保持「先提示、用户点下载」的原有交互。
    private func handleAutoDownloadIfNeeded() {
        guard autoDownloadAfterBrowse else { return }
        autoDownloadAfterBrowse = false
        guard !pendingFiles.isEmpty else {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 自动同步：无新增录音，结束")
            return
        }
        downloadPendingFiles()
    }

    // MARK: - Download

    private func downloadAndStore(
        file: DeviceAudioFile,
        index: Int,
        total: Int,
        manager: JL_ManagerM,
        deviceUUID: String,
        userId: Int64
    ) -> Observable<Void> {
        Observable.create { observer in
            let directory = Self.deviceAudioDirectory(userId: userId, deviceUUID: deviceUUID)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
            } catch {
                observer.onError(error)
                return Disposables.create()
            }

            let fileName = (file.fileName as NSString).lastPathComponent
            let baseName = (fileName as NSString).deletingPathExtension
            let opusURL = directory.appendingPathComponent(fileName)
            let pcmURL = directory.appendingPathComponent("\(baseName).pcm")

            let sub = self.downloader.download(file: file, manager: manager, opusURL: opusURL, pcmURL: pcmURL)
                .subscribe(onNext: { [weak self] progress in
                    self?.transferState.accept(.transferring(
                        completed: index + 1,
                        total: total,
                        fileName: fileName,
                        progress: progress.currentFileProgress
                    ))
                }, onError: { [weak self] error in
                    self?.transferState.accept(.failed(message: error.localizedDescription))
                    observer.onError(error)
                }, onCompleted: { [weak self] in
                    guard let self = self else { return }

                    let attributes = try? FileManager.default.attributesOfItem(atPath: opusURL.path)
                    let fileSizeNumber = attributes?[.size] as? NSNumber
                    let fileSize = fileSizeNumber?.uint32Value ?? 0

                    DeviceAudioFileDataManager.shared.saveOrUpdate(
                        userId: userId,
                        deviceUUID: deviceUUID,
                        fileCluster: file.fileClus,
                        fileIndex: file.fileIndex,
                        fileName: fileName,
                        fileSize: fileSize,
                        localOpusPath: fileName,
                        localPcmPath: "\(baseName).pcm",
                        status: 2
                    )

                    let recordTitle = baseName.isEmpty ? fileName : baseName
                    // 按 8.3 短文件名规范解析类型与创建时间，解析失败回退默认值
                    let parsed = RecordFileName8dot3.parse(fileName)
                    if parsed == nil {
                        JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 文件名不符合 8.3 规范，使用默认类型/时间 file=\(fileName)")
                    }
                    _ = AIRecordDataManager.shared.insertDeviceRecording(
                        deviceFile: file,
                        title: recordTitle,
                        audioRelativePath: "DeviceAudio/\(deviceUUID)/\(baseName).pcm",
                        recordType: parsed?.kind.recordType ?? .onSite,
                        creationDate: parsed?.creationDate
                    )

                    self.transferState.accept(.transferring(
                        completed: index + 1,
                        total: total,
                        fileName: fileName,
                        progress: 1
                    ))
                    // 单个文件落库后立即刷新列表，下载一个显示一个
                    self.didChange.accept(())
                    observer.onCompleted()
                })

            return Disposables.create {
                sub.dispose()
            }
        }
    }

    /// 转写期间收到的浏览请求：等识别会话结束后再执行
    private func waitForRecognitionToFinishThenSync() {
        guard syncDeferGate == nil else { return }
        syncDeferGate = RecognitionEngine.shared.events
            .observe(on: MainScheduler.asyncInstance)
            .filter { event in
                switch event.state {
                case .idle, .persisted, .noSpeech, .failed:
                    return true
                default:
                    return false
                }
            }
            .take(1)
            .subscribe(onNext: { [weak self] event in
                guard let self = self else { return }
                self.syncDeferGate = nil
                guard self.deferredSyncRequested else { return }
                self.deferredSyncRequested = false
                JLLogManager.logLevel(.DEBUG, content: "[DeviceFileSync] 转写结束 state=\(event.state)，恢复设备录音浏览")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.startSync()
                }
            })
    }

    // MARK: - Helpers

    private func currentManagerAndDeviceUUID() -> (JL_ManagerM, String)? {
        guard let uuid = BleManager.shared.activeDeviceUUID,
              let node = BleManager.shared.node(for: uuid) else {
            return nil
        }
        return (node.assistManager.mCmdManager, uuid)
    }

    private static func deviceAudioDirectory(userId: Int64, deviceUUID: String) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return documents.appendingPathComponent("RecordingAudio/\(userId)/DeviceAudio/\(deviceUUID)", isDirectory: true)
    }

    private static func fileSize(_ url: URL) -> Int {
        guard !url.path.isEmpty,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return 0
        }
        return size.intValue
    }
}
