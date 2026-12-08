//
//  FileDiffComparator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RswiftResources

final class FileDiffComparator: FileDiffComparatorProtocol {

    private let repository: FileRepositoryProtocol

    init(repository: FileRepositoryProtocol) {
        self.repository = repository
    }

    func compare(
        externalFiles: [FileResourceModel],
        sandboxFiles: [FileResourceModel]
    ) -> FileDiffResult {
        let externalDict = Dictionary(uniqueKeysWithValues: externalFiles.map { ($0.fileName, $0) })
        let sandboxDict = Dictionary(uniqueKeysWithValues: sandboxFiles.map { ($0.fileName, $0) })

        var added: [FileDiffItem] = []
        var modified: [FileDiffItem] = []
        var deleted: [FileDiffItem] = []
        var unchanged: [FileDiffItem] = []

        for (name, extFile) in externalDict {
            if let sandboxFile = sandboxDict[name] {
                if extFile.modificationDate != sandboxFile.modificationDate ||
                   extFile.fileSize != sandboxFile.fileSize {
                    modified.append(FileDiffItem(
                        fileName: name,
                        diffType: .modified,
                        externalFile: extFile,
                        sandboxFile: sandboxFile,
                        changeDescription: R.string.localizable.modifiedTimeOrSizeDiffers()
                    ))
                } else {
                    unchanged.append(FileDiffItem(
                        fileName: name,
                        diffType: .unchanged,
                        externalFile: extFile,
                        sandboxFile: sandboxFile,
                        changeDescription: R.string.localizable.noChange()
                    ))
                }
            } else {
                added.append(FileDiffItem(
                    fileName: name,
                    diffType: .added,
                    externalFile: extFile,
                    sandboxFile: nil,
                    changeDescription: R.string.localizable.newFile()
                ))
            }
        }

        for (name, sandboxFile) in sandboxDict where externalDict[name] == nil {
            deleted.append(FileDiffItem(
                fileName: name,
                diffType: .deleted,
                externalFile: nil,
                sandboxFile: sandboxFile,
                changeDescription: R.string.localizable.fileDeleted()
            ))
        }

        return FileDiffResult(
            addedFiles: added,
            modifiedFiles: modified,
            deletedFiles: deleted,
            unchangedFiles: unchanged,
            summary: R.string.localizable.addedModifiedDeleted("\(added.count)", "\(modified.count)", "\(deleted.count)")
        )
    }

    func compareWithExternalFolder(folderURL: URL) -> Observable<FileDiffResult> {
        Observable.create { observer in
            let isSecurityScoped = folderURL.startAccessingSecurityScopedResource()
            let disposable = Disposables.create {
                if isSecurityScoped {
                    folderURL.stopAccessingSecurityScopedResource()
                }
            }

            guard isSecurityScoped else {
                observer.onError(FileManagerError.securityScopeError)
                return disposable
            }

            DispatchQueue.global(qos: .background).async {
                let fileManager = FileManager.default
                guard let contents = try? fileManager.contentsOfDirectory(
                    at: folderURL,
                    includingPropertiesForKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey],
                    options: []
                ) else {
                    DispatchQueue.main.async {
                        observer.onError(FileManagerError.fileReadFailed(underlying: NSError(domain: "FileDiffComparator", code: -1)))
                    }
                    return
                }

                let externalFiles = contents.compactMap { url -> FileResourceModel? in
                    let attributes = try? fileManager.attributesOfItem(atPath: url.path)
                    let fileName = url.lastPathComponent
                    let ext = (fileName as NSString).pathExtension.lowercased()
                    return FileResourceModel(
                        id: UUID().uuidString,
                        fileName: fileName,
                        fileExtension: ext,
                        fileSize: (attributes?[.size] as? Int64) ?? 0,
                        creationDate: (attributes?[.creationDate] as? Date) ?? Date(),
                        modificationDate: (attributes?[.modificationDate] as? Date) ?? Date(),
                        sourceURL: url.absoluteString,
                        sandboxPath: "",
                        fileHash: nil,
                        metadata: nil
                    )
                }

                let sandboxData = UserDefaults.standard.data(forKey: "com.jieli.filemanager.records")
                let sandboxFiles = (try? JSONDecoder().decode([FileResourceModel].self, from: sandboxData ?? Data())) ?? []
                let diff = self.compare(externalFiles: externalFiles, sandboxFiles: sandboxFiles)

                DispatchQueue.main.async { observer.onNext(diff); observer.onCompleted() }
            }

            return disposable
        }
    }

    func performIncrementalCopy(
        diffResult: FileDiffResult,
        diffTypes: [FileDiffType]
    ) -> Observable<FileCopyProgress> {
        var itemsToCopy: [FileDiffItem] = []
        for type in diffTypes {
            switch type {
            case .added: itemsToCopy.append(contentsOf: diffResult.addedFiles)
            case .modified: itemsToCopy.append(contentsOf: diffResult.modifiedFiles)
            case .deleted: itemsToCopy.append(contentsOf: diffResult.deletedFiles)
            case .unchanged: break
            }
        }

        guard !itemsToCopy.isEmpty else {
            return Observable.just(.completed(successCount: 0, failedCount: 0))
        }

        let sandboxDir = (repository as? FileRepository)?.sandboxDirectory ?? URL(fileURLWithPath: "")
        let helper = FileCopyHelper(sandboxDirectory: sandboxDir)

        return Observable.create { observer in
            observer.onNext(.started(totalFiles: itemsToCopy.count))

            let queue = DispatchQueue(label: "com.jieli.incrementcopy")
            var successCount = 0
            var failedCount = 0
            var completedCount = 0
            let bag = DisposeBag()

            for (index, item) in itemsToCopy.enumerated() {
                guard let extFile = item.externalFile,
                      let sourceURL = URL(string: extFile.sourceURL) else {
                    queue.sync { failedCount += 1; completedCount += 1 }
                    continue
                }

                let percentage = Double(index) / Double(itemsToCopy.count) * 100.0
                observer.onNext(.progress(currentFile: index + 1, totalFiles: itemsToCopy.count, fileName: item.fileName, percentage: percentage))

                helper.copyFile(from: sourceURL)
                    .subscribe(onNext: { _ in
                        queue.sync { successCount += 1; completedCount += 1 }
                    }, onError: { _ in
                        queue.sync { failedCount += 1; completedCount += 1 }
                    }, onCompleted: {
                        queue.sync {
                            if completedCount >= itemsToCopy.count {
                                observer.onNext(.completed(successCount: successCount, failedCount: failedCount))
                                observer.onCompleted()
                            }
                        }
                    })
                    .disposed(by: bag)
            }

            return Disposables.create { bag }
        }
    }

    func saveSnapshot(files: [FileResourceModel]) {
        repository.saveSnapshot(files)
    }

    func loadLastSnapshot() -> [FileResourceModel]? {
        repository.loadSnapshot()
    }

    func generateDiffReport(diffResult: FileDiffResult) -> String {
        var report = R.string.localizable.fileDiffReport() + "\n"
        report += R.string.localizable.generated("\(Date())") + "\n"
        report += diffResult.summary + "\n\n"

        if !diffResult.addedFiles.isEmpty {
            report += R.string.localizable.newFile() + "\n"
            for item in diffResult.addedFiles {
                report += "  + \(item.fileName)\n"
            }
            report += "\n"
        }
        if !diffResult.modifiedFiles.isEmpty {
            report += R.string.localizable.modifiedFiles() + "\n"
            for item in diffResult.modifiedFiles {
                report += "  ~ \(item.fileName)\n"
            }
            report += "\n"
        }
        if !diffResult.deletedFiles.isEmpty {
            report += R.string.localizable.deletedFiles() + "\n"
            for item in diffResult.deletedFiles {
                report += "  - \(item.fileName)\n"
            }
            report += "\n"
        }

        return report
    }
}
