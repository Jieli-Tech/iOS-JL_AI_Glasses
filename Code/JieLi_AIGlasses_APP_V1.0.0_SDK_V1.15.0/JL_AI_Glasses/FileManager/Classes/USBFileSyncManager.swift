//
//  USBFileSyncManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxRelay

final class USBFileSyncManager: USBFileSyncProtocol, USBOperationSecurityProtocol {

    private let deviceRelay = BehaviorRelay<USBDevice?>(value: nil)
    private let filesRelay = BehaviorRelay<[USBFileInfo]>(value: [])
    private let dataInterface: FileDataInterfaceProtocol
    private let repository: FileRepositoryProtocol

    var connectedUSBDevice: USBDevice? { deviceRelay.value }
    var usbDeviceChanged: Observable<USBDevice?> { deviceRelay.asObservable().distinctUntilChanged() }
    var usbFilesChanged: Observable<[USBFileInfo]> { filesRelay.asObservable() }

    init(dataInterface: FileDataInterfaceProtocol, repository: FileRepositoryProtocol) {
        self.dataInterface = dataInterface
        self.repository = repository
    }

    // MARK: - USB file operations

    func scanUSBFiles() -> Observable<FileOperationResult<[USBFileInfo]>> {
        Observable.create { observer in
            guard let device = self.deviceRelay.value else {
                observer.onNext(.failure(error: .deviceDisconnected))
                observer.onCompleted()
                return Disposables.create()
            }

            DispatchQueue.global(qos: .background).async {
                let mountURL = URL(fileURLWithPath: device.mountPath)
                let isSecurityScoped = mountURL.startAccessingSecurityScopedResource()
                defer { if isSecurityScoped { mountURL.stopAccessingSecurityScopedResource() } }

                guard let contents = try? FileManager.default.contentsOfDirectory(
                    at: mountURL, includingPropertiesForKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey], options: []
                ) else {
                    DispatchQueue.main.async { observer.onNext(.failure(error: .fileNotFound)); observer.onCompleted() }
                    return
                }

                let files = contents.map { url -> USBFileInfo in
                    let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
                    var isDir: ObjCBool = false
                    FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                    return USBFileInfo(
                        path: url.path,
                        name: url.lastPathComponent,
                        size: (attributes?[.size] as? Int64) ?? 0,
                        creationDate: (attributes?[.creationDate] as? Date) ?? Date(),
                        modificationDate: (attributes?[.modificationDate] as? Date) ?? Date(),
                        isDirectory: isDir.boolValue,
                        parentPath: url.deletingLastPathComponent().path
                    )
                }

                DispatchQueue.main.async {
                    self.filesRelay.accept(files)
                    observer.onNext(.success(data: files))
                    observer.onCompleted()
                }
            }

            return Disposables.create()
        }
    }

    func importFromUSB(_ usbFile: USBFileInfo, progressHandler: ((Double) -> Void)?) -> Observable<FileOperationResult<FileResourceModel>> {
        let sourceURL = URL(fileURLWithPath: usbFile.fullPath)
        let meta: [String: Any] = ["usbSource": usbFile.path]
        return dataInterface.importAndCreateRecord(sourceURL: sourceURL, metadata: meta)
    }

    func batchImportFromUSB(_ usbFiles: [USBFileInfo], progressHandler: ((Int, Int, Double) -> Void)?) -> Observable<FileOperationResult<BatchOperationResult<USBFileInfo>>> {
        Observable.create { observer in
            var successItems: [USBFileInfo] = []
            var failedItems: [(item: USBFileInfo, error: FileManagerError)] = []
            let bag = DisposeBag()
            let total = usbFiles.count
            var completed = 0

            for (index, file) in usbFiles.enumerated() {
                progressHandler?(index + 1, total, Double(index) / Double(total))
                self.importFromUSB(file) { _ in }
                    .subscribe(onNext: { result in
                        switch result {
                        case .success: successItems.append(file)
                        case .failure(let error): failedItems.append((item: file, error: error))
                        }
                    }, onCompleted: {
                        completed += 1
                        if completed >= total {
                            observer.onNext(.success(data: BatchOperationResult(
                                successItems: successItems,
                                failedItems: failedItems,
                                successCount: successItems.count,
                                failedCount: failedItems.count
                            )))
                            observer.onCompleted()
                        }
                    })
                    .disposed(by: bag)
            }

            return Disposables.create { bag }
        }
    }

    func exportToUSB(fileId: String, usbPath: String) -> Observable<FileOperationResult<USBFileInfo>> {
        return dataInterface.readFile(fileId: fileId)
            .flatMap { result -> Observable<FileOperationResult<USBFileInfo>> in
                guard case .success(let model) = result else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let sourceURL = URL(fileURLWithPath: model.fullSandboxPath)
                let destURL = URL(fileURLWithPath: usbPath).appendingPathComponent(model.fileName)

                do {
                    try FileManager.default.copyItem(at: sourceURL, to: destURL)
                    let usbFile = USBFileInfo(
                        path: destURL.path,
                        name: model.fileName,
                        size: model.fileSize,
                        creationDate: model.creationDate,
                        modificationDate: model.modificationDate,
                        isDirectory: false,
                        parentPath: usbPath
                    )
                    return Observable.just(.success(data: usbFile))
                } catch {
                    return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
                }
            }
    }

    func batchExportToUSB(fileIds: [String], usbPath: String) -> Observable<FileOperationResult<BatchOperationResult<String>>> {
        Observable.create { observer in
            var successItems: [String] = []
            var failedItems: [(item: String, error: FileManagerError)] = []
            let bag = DisposeBag()
            let total = fileIds.count
            var completed = 0

            for id in fileIds {
                self.exportToUSB(fileId: id, usbPath: usbPath)
                    .subscribe(onNext: { result in
                        switch result {
                        case .success: successItems.append(id)
                        case .failure(let error): failedItems.append((item: id, error: error))
                        }
                    }, onCompleted: {
                        completed += 1
                        if completed >= total {
                            observer.onNext(.success(data: BatchOperationResult(
                                successItems: successItems,
                                failedItems: failedItems,
                                successCount: successItems.count,
                                failedCount: failedItems.count
                            )))
                            observer.onCompleted()
                        }
                    })
                    .disposed(by: bag)
            }

            return Disposables.create { bag }
        }
    }

    func createDirectoryOnUSB(path: String) -> Observable<FileOperationResult<Void>> {
        do {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            return Observable.just(.success(data: ()))
        } catch {
            return Observable.just(.failure(error: .fileWriteFailed(underlying: error)))
        }
    }

    func deleteUSBFile(_ usbFile: USBFileInfo) -> Observable<FileOperationResult<Void>> {
        do {
            try FileManager.default.removeItem(atPath: usbFile.fullPath)
            return Observable.just(.success(data: ()))
        } catch {
            return Observable.just(.failure(error: .fileDeleteFailed(underlying: error)))
        }
    }

    func batchDeleteUSBFiles(_ usbFiles: [USBFileInfo]) -> Observable<FileOperationResult<BatchOperationResult<USBFileInfo>>> {
        var successItems: [USBFileInfo] = []
        var failedItems: [(item: USBFileInfo, error: FileManagerError)] = []

        for file in usbFiles {
            do {
                try FileManager.default.removeItem(atPath: file.fullPath)
                successItems.append(file)
            } catch {
                failedItems.append((item: file, error: .fileDeleteFailed(underlying: error)))
            }
        }

        return Observable.just(.success(data: BatchOperationResult(
            successItems: successItems,
            failedItems: failedItems,
            successCount: successItems.count,
            failedCount: failedItems.count
        )))
    }

    func renameUSBFile(_ usbFile: USBFileInfo, newName: String) -> Observable<FileOperationResult<USBFileInfo>> {
        let newPath = usbFile.parentPath + "/" + newName
        do {
            try FileManager.default.moveItem(atPath: usbFile.fullPath, toPath: newPath)
            let renamed = USBFileInfo(
                path: newPath,
                name: newName,
                size: usbFile.size,
                creationDate: usbFile.creationDate,
                modificationDate: Date(),
                isDirectory: usbFile.isDirectory,
                parentPath: usbFile.parentPath
            )
            return Observable.just(.success(data: renamed))
        } catch {
            return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
        }
    }

    func moveUSBFile(_ usbFile: USBFileInfo, to destinationPath: String) -> Observable<FileOperationResult<USBFileInfo>> {
        let newFullPath = destinationPath + "/" + usbFile.name
        do {
            try FileManager.default.createDirectory(atPath: destinationPath, withIntermediateDirectories: true)
            try FileManager.default.moveItem(atPath: usbFile.fullPath, toPath: newFullPath)
            let moved = USBFileInfo(
                path: newFullPath,
                name: usbFile.name,
                size: usbFile.size,
                creationDate: usbFile.creationDate,
                modificationDate: Date(),
                isDirectory: usbFile.isDirectory,
                parentPath: destinationPath
            )
            return Observable.just(.success(data: moved))
        } catch {
            return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
        }
    }

    // MARK: - Two-way sync

    func performTwoWaySync(
        strategy: SyncStrategy,
        conflictHandler: ((FileConflict) -> ConflictResolution)?
    ) -> Observable<FileOperationResult<SyncReport>> {
        previewSync()
            .flatMap { result -> Observable<FileOperationResult<SyncReport>> in
                guard case .success(let preview) = result else {
                    return Observable.just(.failure(error: .deviceDisconnected))
                }

                let startTime = Date()
                let importedCount = 0
                let exportedCount = 0

                let report = SyncReport(
                    strategy: strategy,
                    startTime: startTime,
                    endTime: Date(),
                    importedCount: importedCount,
                    exportedCount: exportedCount,
                    deletedLocalCount: 0,
                    deletedUSBCount: 0,
                    conflictCount: preview.conflicts.count,
                    failedCount: 0,
                    details: []
                )

                return Observable.just(.success(data: report))
            }
    }

    func previewSync() -> Observable<FileOperationResult<SyncPreview>> {
        return dataInterface.readAllFiles()
            .flatMap { [weak self] result -> Observable<FileOperationResult<SyncPreview>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                guard case .success(let localFiles) = result else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                return self.scanUSBFiles()
                    .map { scanResult in
                        guard case .success(let usbFiles) = scanResult else {
                            return .failure(error: .deviceDisconnected)
                        }

                        let localNames = Set(localFiles.map { $0.fileName })
                        let usbNames = Set(usbFiles.map { $0.name })

                        let toImport = usbFiles.filter { !localNames.contains($0.name) }
                        let toExport = localFiles.filter { !usbNames.contains($0.fileName) }
                        let common = localNames.intersection(usbNames)
                        var conflicts: [FileConflict] = []

                        for name in common {
                            if let local = localFiles.first(where: { $0.fileName == name }),
                               let usb = usbFiles.first(where: { $0.name == name }) {
                                if local.modificationDate > usb.modificationDate {
                                    conflicts.append(FileConflict(fileName: name, localFile: local, usbFile: usb, conflictType: .bothModified))
                                }
                            }
                        }

                        return .success(data: SyncPreview(
                            toImport: toImport,
                            toExport: toExport,
                            toDeleteLocal: [],
                            toDeleteUSB: [],
                            conflicts: conflicts
                        ))
                    }
            }
    }

    func setAutoSync(enabled: Bool, strategy: SyncStrategy) {
        // Auto sync configuration stored in UserDefaults
        UserDefaults.standard.set(enabled, forKey: "com.jieli.usb.autosync.enabled")
        UserDefaults.standard.synchronize()
    }

    // MARK: - Security

    func requestUSBAccess() -> Observable<Bool> {
        Observable.just(deviceRelay.value != nil)
    }

    func verifyUSBWritable() -> Observable<Bool> {
        Observable.just(deviceRelay.value?.isWritable ?? false)
    }

    func checkUSBSpace(required: Int64) -> Observable<Bool> {
        Observable.just((deviceRelay.value?.freeSpace ?? 0) >= required)
    }

    func safelyEjectUSB() -> Observable<Bool> {
        deviceRelay.accept(nil)
        filesRelay.accept([])
        return Observable.just(true)
    }

    func handleUSBDisconnect() -> Observable<Void> {
        deviceRelay.accept(nil)
        filesRelay.accept([])
        return Observable.just(())
    }
}
