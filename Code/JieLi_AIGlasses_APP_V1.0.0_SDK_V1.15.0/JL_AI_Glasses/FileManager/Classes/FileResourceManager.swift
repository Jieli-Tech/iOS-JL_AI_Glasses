//
//  FileResourceManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import UniformTypeIdentifiers
import RxSwift
import RswiftResources

final class FileResourceManager: FileResourceManagerProtocol {

    private let filePicker: SystemFilePickerProtocol
    private let fileCopier: FileCopyHelper
    private let dataInterface: FileDataInterfaceProtocol
    private let progressReporter = ProgressReporter()

    init(
        filePicker: SystemFilePickerProtocol,
        fileCopier: FileCopyHelper,
        dataInterface: FileDataInterfaceProtocol
    ) {
        self.filePicker = filePicker
        self.fileCopier = fileCopier
        self.dataInterface = dataInterface
    }

    func importFiles(
        from viewController: UIViewController,
        allowsMultipleSelection: Bool
    ) -> Observable<FileCopyProgress> {
        let config = FilePickerConfiguration(
            allowedContentTypes: [.item],
            allowsMultipleSelection: allowsMultipleSelection,
            title: R.string.localizable.selectFile()
        )

        return filePicker.presentFilePicker(from: viewController, configuration: config)
            .flatMap { [weak self] result -> Observable<FileCopyProgress> in
                guard let self = self else { return Observable.empty() }

                switch result {
                case .success(let files):
                    let urls = files.map { $0.url }
                    return self.copyFiles(urls: urls)
                case .cancelled:
                    return Observable.just(.completed(successCount: 0, failedCount: 0))
                case .failed(let error):
                    return Observable.just(.failed(error: .accessDenied))
                }
            }
    }

    func importFromFolder(
        from viewController: UIViewController,
        incremental: Bool
    ) -> Observable<FileCopyProgress> {
        filePicker.pickDirectory(from: viewController, initialDirectory: nil)
            .flatMap { [weak self] result -> Observable<FileCopyProgress> in
                guard let self = self else { return Observable.empty() }

                switch result {
                case .success(let folderURL):
                    return self.enumerateAndCopy(folderURL: folderURL, incremental: incremental)
                case .failure:
                    return Observable.just(.failed(error: .accessDenied))
                }
            }
    }

    func deleteFile(fileId: String) -> Observable<Void> {
        dataInterface.deleteFileRecord(fileId: fileId).map { _ in () }
    }

    func getStorageUsage() -> Observable<(used: Int64, total: Int64)> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                let fileManager = FileManager.default
                let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
                let attributes = try? fileManager.attributesOfFileSystem(forPath: documents.path)
                let total = (attributes?[.systemSize] as? Int64) ?? 0
                let free = (attributes?[.systemFreeSize] as? Int64) ?? 0
                let used = total - free
                DispatchQueue.main.async { observer.onNext((used, total)); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    // MARK: - Private

    private func copyFiles(urls: [URL]) -> Observable<FileCopyProgress> {
        progressReporter.reportCopyProgress(files: urls) { [weak self] url in
            guard let self = self else { return Observable.empty() }
            return self.fileCopier.copyFile(from: url).map { $0 }
        }
    }

    private func enumerateAndCopy(folderURL: URL, incremental: Bool) -> Observable<FileCopyProgress> {
        Observable.create { observer in
            let isSecurityScoped = folderURL.startAccessingSecurityScopedResource()
            var bag = DisposeBag()

            guard isSecurityScoped else {
                observer.onNext(.failed(error: .securityScopeError))
                observer.onCompleted()
                return Disposables.create()
            }

            DispatchQueue.global(qos: .background).async {
                let fm = FileManager.default
                guard let contents = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil, options: []) else {
                    DispatchQueue.main.async { observer.onNext(.failed(error: .fileReadFailed(underlying: NSError(domain: "enumerate", code: -1)))); observer.onCompleted() }
                    return
                }

                let urls = contents.filter { !$0.hasDirectoryPath }
                if urls.isEmpty {
                    DispatchQueue.main.async { observer.onNext(.completed(successCount: 0, failedCount: 0)); observer.onCompleted() }
                    return
                }

                observer.onNext(.started(totalFiles: urls.count))

                let queue = DispatchQueue(label: "com.jieli.folderCopy")
                var successCount = 0
                var completedCount = 0
                let total = urls.count

                for (index, url) in urls.enumerated() {
                    let percentage = Double(index) / Double(total) * 100.0
                    observer.onNext(.progress(currentFile: index + 1, totalFiles: total, fileName: url.lastPathComponent, percentage: percentage))

                    self.fileCopier.copyFile(from: url)
                        .subscribe(onNext: { _ in
                            queue.sync { successCount += 1; completedCount += 1 }
                        }, onError: { _ in
                            queue.sync { completedCount += 1 }
                        }, onCompleted: {
                            queue.sync {
                                if completedCount >= total {
                                    observer.onNext(.completed(successCount: successCount, failedCount: total - successCount))
                                    observer.onCompleted()
                                }
                            }
                        })
                        .disposed(by: bag)
                }
            }

            return Disposables.create {
                bag = DisposeBag()
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
    }

}
