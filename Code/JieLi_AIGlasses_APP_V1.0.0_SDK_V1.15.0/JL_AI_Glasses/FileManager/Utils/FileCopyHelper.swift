//
//  FileCopyHelper.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

final class FileCopyHelper {

    let sandboxDirectory: URL

    init(sandboxDirectory: URL) {
        self.sandboxDirectory = sandboxDirectory
        try? FileManager.default.createDirectory(at: sandboxDirectory, withIntermediateDirectories: true)
    }

    func copyFile(from sourceURL: URL) -> Observable<FileResourceModel> {
        Observable.create { observer in
            let isSecurityScoped = sourceURL.startAccessingSecurityScopedResource()
            let disposable = Disposables.create {
                if isSecurityScoped {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            guard isSecurityScoped else {
                observer.onError(FileManagerError.securityScopeError)
                return disposable
            }

            DispatchQueue.global(qos: .background).async {
                let fileManager = FileManager.default
                let fileName = sourceURL.lastPathComponent
                let destinationURL = self.sandboxDirectory.appendingPathComponent(fileName)

                if fileManager.fileExists(atPath: destinationURL.path) {
                    try? fileManager.removeItem(at: destinationURL)
                }

                var coordinationError: NSError?
                NSFileCoordinator().coordinate(
                    readingItemAt: sourceURL,
                    writingItemAt: destinationURL,
                    error: &coordinationError
                ) { source, destination in
                    do {
                        try fileManager.copyItem(at: source, to: destination)
                    } catch {
                        DispatchQueue.main.async {
                            observer.onError(FileManagerError.fileCopyFailed(underlying: error))
                        }
                        return
                    }
                }

                if let error = coordinationError {
                    DispatchQueue.main.async {
                        observer.onError(FileManagerError.fileCopyFailed(underlying: error))
                    }
                    return
                }

                let attributes = (try? fileManager.attributesOfItem(atPath: destinationURL.path)) ?? [:]
                let fileSize = (attributes[.size] as? Int64) ?? 0
                let creationDate = (attributes[.creationDate] as? Date) ?? Date()
                let modificationDate = (attributes[.modificationDate] as? Date) ?? Date()
                let ext = (fileName as NSString).pathExtension.lowercased()
                let hash = FileHashCalculator.sha256(at: destinationURL)

                let model = FileResourceModel(
                    id: UUID().uuidString,
                    fileName: fileName,
                    fileExtension: ext,
                    fileSize: fileSize,
                    creationDate: creationDate,
                    modificationDate: modificationDate,
                    sourceURL: sourceURL.absoluteString,
                    sandboxPath: self.sandboxDirectory.path,
                    fileHash: hash,
                    metadata: nil
                )

                DispatchQueue.main.async {
                    observer.onNext(model)
                    observer.onCompleted()
                }
            }

            return disposable
        }
    }

    func deleteFile(at url: URL) -> Observable<Void> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                do {
                    var coordinationError: NSError?
                    NSFileCoordinator().coordinate(
                        writingItemAt: url,
                        options: .forDeleting,
                        error: &coordinationError
                    ) { urlForDeleting in
                        try? FileManager.default.removeItem(at: urlForDeleting)
                    }
                    if let error = coordinationError {
                        DispatchQueue.main.async {
                            observer.onError(FileManagerError.fileDeleteFailed(underlying: error))
                        }
                    } else {
                        DispatchQueue.main.async {
                            observer.onNext(())
                            observer.onCompleted()
                        }
                    }
                }
            }
            return Disposables.create()
        }
    }

    func getSandboxURL(for fileName: String) -> URL {
        sandboxDirectory.appendingPathComponent(fileName)
    }
}
