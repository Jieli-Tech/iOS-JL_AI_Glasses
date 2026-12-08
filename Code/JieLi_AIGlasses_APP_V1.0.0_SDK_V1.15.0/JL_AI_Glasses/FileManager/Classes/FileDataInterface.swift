//
//  FileDataInterface.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

final class FileDataInterface: FileDataInterfaceProtocol {

    private let repository: FileRepositoryProtocol

    init(repository: FileRepositoryProtocol) {
        self.repository = repository
    }

    // MARK: - Create

    func createFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                if records.contains(where: { $0.id == model.id || $0.fileName == model.fileName }) {
                    return Observable.just(.failure(error: .fileAlreadyExists))
                }

                return self.repository.saveFileRecord(model)
                    .map { .success(data: model) }
            }
    }

    func createFileRecords(_ models: [FileResourceModel]) -> Observable<FileOperationResult<[FileResourceModel]>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<[FileResourceModel]>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                let existingNames = Set(records.map { $0.fileName })
                let existingIds = Set(records.map { $0.id })
                let hasConflict = models.contains { existingNames.contains($0.fileName) || existingIds.contains($0.id) }

                if hasConflict {
                    return Observable.just(.failure(error: .fileAlreadyExists))
                }

                return self.repository.saveFileRecords(models)
                    .map { .success(data: models) }
            }
    }

    func createOrUpdateFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<(model: FileResourceModel, isNew: Bool)>> {
        return repository.fetchFileRecord(fileId: model.id)
            .flatMap { [weak self] existing -> Observable<FileOperationResult<(model: FileResourceModel, isNew: Bool)>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                return self.repository.saveFileRecord(model)
                    .map { .success(data: (model, existing == nil)) }
            }
    }

    func importAndCreateRecord(sourceURL: URL, metadata: [String: Any]?) -> Observable<FileOperationResult<FileResourceModel>> {
        let fileCopier = FileCopyHelper(sandboxDirectory: (repository as? FileRepository)?.sandboxDirectory ?? URL(fileURLWithPath: ""))
        return fileCopier.copyFile(from: sourceURL)
            .flatMap { [weak self] model -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self else { return Observable.empty() }
                var updatedModel = model
                if let meta = metadata {
                    updatedModel = FileResourceModel(
                        id: model.id,
                        fileName: model.fileName,
                        fileExtension: model.fileExtension,
                        fileSize: model.fileSize,
                        creationDate: model.creationDate,
                        modificationDate: model.modificationDate,
                        sourceURL: model.sourceURL,
                        sandboxPath: model.sandboxPath,
                        fileHash: model.fileHash,
                        metadata: meta.compactMapValues { $0 as? AnyCodable ?? AnyCodable($0) }
                    )
                }
                return self.repository.saveFileRecord(updatedModel)
                    .map { .success(data: updatedModel) }
            }
            .catchError { error in
                Observable.just(.failure(error: error is FileManagerError ? (error as! FileManagerError) : .unknown(underlying: error)))
            }
    }

    // MARK: - Read

    func readFile(fileId: String) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchFileRecord(fileId: fileId)
            .map { record in
                if let record = record {
                    return .success(data: record)
                }
                return .failure(error: .fileNotFound)
            }
    }

    func readFileByName(fileName: String) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchAllFileRecords()
            .map { records in
                if let record = records.first(where: { $0.fileName == fileName }) {
                    return .success(data: record)
                }
                return .failure(error: .fileNotFound)
            }
    }

    func readAllFiles() -> Observable<FileOperationResult<[FileResourceModel]>> {
        return repository.fetchAllFileRecords()
            .map { .success(data: $0) }
    }

    func readFiles(with predicate: FileQueryPredicate) -> Observable<FileOperationResult<[FileResourceModel]>> {
        return repository.fetchAllFileRecords()
            .map { records in
                var filtered = records

                if let name = predicate.fileName {
                    filtered = filtered.filter { $0.fileName.localizedCaseInsensitiveContains(name) }
                }
                if let ext = predicate.fileExtension {
                    filtered = filtered.filter { $0.fileExtension == ext.lowercased() }
                }
                if let dateRange = predicate.dateRange {
                    filtered = filtered.filter { $0.creationDate >= dateRange.start && $0.creationDate <= dateRange.end }
                }
                if let sizeRange = predicate.sizeRange {
                    filtered = filtered.filter { $0.fileSize >= sizeRange.min && $0.fileSize <= sizeRange.max }
                }

                let sorted = self.sortFiles(filtered, by: predicate.sortBy, order: predicate.sortOrder)
                return .success(data: sorted)
            }
    }

    func readFilesPaginated(
        with predicate: FileQueryPredicate,
        page: Int,
        pageSize: Int
    ) -> Observable<FileOperationResult<PaginatedResult<FileResourceModel>>> {
        return readFiles(with: predicate)
            .map { result -> FileOperationResult<PaginatedResult<FileResourceModel>> in
                guard case .success(let files) = result else {
                    if case .failure(let error) = result {
                        return .failure(error: error)
                    }
                    return .failure(error: .fileNotFound)
                }

                let totalCount = files.count
                let startIndex = (page - 1) * pageSize
                let endIndex = min(startIndex + pageSize, totalCount)
                let hasMore = endIndex < totalCount

                if startIndex >= totalCount {
                    return .success(data: PaginatedResult(items: [], totalCount: totalCount, page: page, pageSize: pageSize, hasMore: false))
                }

                let items = Array(files[startIndex..<endIndex])
                return .success(data: PaginatedResult(items: items, totalCount: totalCount, page: page, pageSize: pageSize, hasMore: hasMore))
            }
    }

    func fileExists(fileId: String) -> Observable<Bool> {
        return repository.fetchFileRecord(fileId: fileId)
            .map { $0 != nil }
    }

    func fileNameExists(fileName: String) -> Observable<Bool> {
        return repository.fetchAllFileRecords()
            .map { $0.contains(where: { $0.fileName == fileName }) }
    }

    func getTotalFileCount() -> Observable<Int> {
        return repository.fetchAllFileRecords().map { $0.count }
    }

    func getFileCount(with predicate: FileQueryPredicate) -> Observable<Int> {
        return readFiles(with: predicate)
            .map { result in
                if case .success(let files) = result { return files.count }
                return 0
            }
    }

    // MARK: - Update

    func updateFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchFileRecord(fileId: model.id)
            .flatMap { [weak self] existing -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }
                guard existing != nil else {
                    return Observable.just(.failure(error: .fileNotFound))
                }
                return self.repository.saveFileRecord(model)
                    .map { .success(data: model) }
            }
    }

    func updateFileRecords(_ models: [FileResourceModel]) -> Observable<FileOperationResult<BatchOperationResult<FileResourceModel>>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<BatchOperationResult<FileResourceModel>>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                let recordIds = Set(records.map { $0.id })
                var successItems: [FileResourceModel] = []
                var failedItems: [(item: FileResourceModel, error: FileManagerError)] = []

                for model in models {
                    if recordIds.contains(model.id) {
                        successItems.append(model)
                    } else {
                        failedItems.append((item: model, error: .fileNotFound))
                    }
                }

                if !failedItems.isEmpty {
                    return Observable.just(.success(data: BatchOperationResult(
                        successItems: [],
                        failedItems: failedItems,
                        successCount: 0,
                        failedCount: failedItems.count
                    )))
                }

                return self.repository.saveFileRecords(successItems)
                    .map {
                        .success(data: BatchOperationResult(
                            successItems: successItems,
                            failedItems: failedItems,
                            successCount: successItems.count,
                            failedCount: failedItems.count
                        ))
                    }
            }
    }

    func updateFileMetadata(fileId: String, metadata: [String: Any]) -> Observable<FileOperationResult<Void>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<Void>> in
                guard let self = self, var record = record else {
                    return Observable.just(.failure(error: .fileNotFound))
                }
                record = FileResourceModel(
                    id: record.id,
                    fileName: record.fileName,
                    fileExtension: record.fileExtension,
                    fileSize: record.fileSize,
                    creationDate: record.creationDate,
                    modificationDate: record.modificationDate,
                    sourceURL: record.sourceURL,
                    sandboxPath: record.sandboxPath,
                    fileHash: record.fileHash,
                    metadata: metadata.compactMapValues { $0 as? AnyCodable ?? AnyCodable($0) }
                )
                return self.repository.saveFileRecord(record)
                    .map { .success(data: ()) }
            }
    }

    func updateModificationDate(fileId: String, modificationDate: Date) -> Observable<FileOperationResult<Void>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<Void>> in
                guard let self = self, var record = record else {
                    return Observable.just(.failure(error: .fileNotFound))
                }
                record = FileResourceModel(
                    id: record.id,
                    fileName: record.fileName,
                    fileExtension: record.fileExtension,
                    fileSize: record.fileSize,
                    creationDate: record.creationDate,
                    modificationDate: modificationDate,
                    sourceURL: record.sourceURL,
                    sandboxPath: record.sandboxPath,
                    fileHash: record.fileHash,
                    metadata: record.metadata
                )
                return self.repository.saveFileRecord(record)
                    .map { .success(data: ()) }
            }
    }

    func renameFile(fileId: String, newFileName: String) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                if records.contains(where: { $0.fileName == newFileName && $0.id != fileId }) {
                    return Observable.just(.failure(error: .fileAlreadyExists))
                }

                guard let record = records.first(where: { $0.id == fileId }) else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let fm = FileManager.default
                let oldURL = URL(fileURLWithPath: record.fullSandboxPath)
                let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(newFileName)

                do {
                    try fm.moveItem(at: oldURL, to: newURL)
                } catch {
                    return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
                }

                let ext = (newFileName as NSString).pathExtension.lowercased()
                let updated = FileResourceModel(
                    id: record.id,
                    fileName: newFileName,
                    fileExtension: ext,
                    fileSize: record.fileSize,
                    creationDate: record.creationDate,
                    modificationDate: Date(),
                    sourceURL: record.sourceURL,
                    sandboxPath: record.sandboxPath,
                    fileHash: nil,
                    metadata: record.metadata
                )

                return self.repository.saveFileRecord(updated)
                    .map { .success(data: updated) }
            }
    }

    func moveFile(fileId: String, destinationPath: String) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self, var record = record else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let fm = FileManager.default
                let oldURL = URL(fileURLWithPath: record.fullSandboxPath)
                let destDir = URL(fileURLWithPath: destinationPath)
                let newURL = destDir.appendingPathComponent(record.fileName)

                do {
                    try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                    try fm.moveItem(at: oldURL, to: newURL)
                } catch {
                    return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
                }

                record = FileResourceModel(
                    id: record.id,
                    fileName: record.fileName,
                    fileExtension: record.fileExtension,
                    fileSize: record.fileSize,
                    creationDate: record.creationDate,
                    modificationDate: Date(),
                    sourceURL: record.sourceURL,
                    sandboxPath: destinationPath,
                    fileHash: nil,
                    metadata: record.metadata
                )

                return self.repository.saveFileRecord(record)
                    .map { .success(data: record) }
            }
    }

    func copyFile(fileId: String, newFileName: String?) -> Observable<FileOperationResult<FileResourceModel>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<FileResourceModel>> in
                guard let self = self, let record = record else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let fm = FileManager.default
                let oldURL = URL(fileURLWithPath: record.fullSandboxPath)
                let copyName = newFileName ?? record.fileName
                let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(copyName)

                if fm.fileExists(atPath: newURL.path) {
                    return Observable.just(.failure(error: .fileAlreadyExists))
                }

                do {
                    try fm.copyItem(at: oldURL, to: newURL)
                } catch {
                    return Observable.just(.failure(error: .fileCopyFailed(underlying: error)))
                }

                let ext = (copyName as NSString).pathExtension.lowercased()
                let attributes = (try? fm.attributesOfItem(atPath: newURL.path)) ?? [:]
                let newModel = FileResourceModel(
                    id: UUID().uuidString,
                    fileName: copyName,
                    fileExtension: ext,
                    fileSize: (attributes[.size] as? Int64) ?? record.fileSize,
                    creationDate: Date(),
                    modificationDate: Date(),
                    sourceURL: record.sourceURL,
                    sandboxPath: record.sandboxPath,
                    fileHash: nil,
                    metadata: record.metadata
                )

                return self.repository.saveFileRecord(newModel)
                    .map { .success(data: newModel) }
            }
    }

    // MARK: - Delete

    func deleteFileRecord(fileId: String) -> Observable<FileOperationResult<Void>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<Void>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }
                guard let record = record else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let fileURL = URL(fileURLWithPath: record.fullSandboxPath)
                let fm = FileManager.default
                if fm.fileExists(atPath: fileURL.path) {
                    try? fm.removeItem(at: fileURL)
                }

                return self.repository.removeFileRecord(fileId: fileId)
                    .map { .success(data: ()) }
            }
    }

    func deleteFileRecords(fileIds: [String]) -> Observable<FileOperationResult<BatchOperationResult<String>>> {
        guard !fileIds.isEmpty else {
            return Observable.just(.success(data: BatchOperationResult(successItems: [], failedItems: [], successCount: 0, failedCount: 0)))
        }

        var successIds: [String] = []
        var failedItems: [(item: String, error: FileManagerError)] = []

        let observables = fileIds.map { id in
            deleteFileRecord(fileId: id).map { result in
                switch result {
                case .success: successIds.append(id)
                case .failure(let error): failedItems.append((item: id, error: error))
                }
            }
        }

        return Observable.concat(observables)
            .toArray()
            .asObservable()
            .map { _ -> FileOperationResult<BatchOperationResult<String>> in
                .success(data: BatchOperationResult(
                    successItems: successIds,
                    failedItems: failedItems,
                    successCount: successIds.count,
                    failedCount: failedItems.count
                ))
            }
    }

    func deleteFiles(with predicate: FileQueryPredicate) -> Observable<FileOperationResult<Int>> {
        return readFiles(with: predicate)
            .flatMap { [weak self] result -> Observable<FileOperationResult<Int>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }
                guard case .success(let files) = result else {
                    return Observable.just(.failure(error: .fileNotFound))
                }

                let ids = files.map { $0.id }
                return self.deleteFileRecords(fileIds: ids)
                    .map { batchResult in
                        if case .success = batchResult {
                            return .success(data: ids.count)
                        }
                        return .failure(error: .fileDeleteFailed(underlying: NSError(domain: "", code: -1)))
                    }
            }
    }

    func deleteRecordOnly(fileId: String) -> Observable<FileOperationResult<Void>> {
        return repository.fetchFileRecord(fileId: fileId)
            .flatMap { [weak self] record -> Observable<FileOperationResult<Void>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }
                guard record != nil else {
                    return Observable.just(.failure(error: .fileNotFound))
                }
                return self.repository.removeFileRecord(fileId: fileId)
                    .map { .success(data: ()) }
            }
    }

    func deleteAllRecords(deleteFiles: Bool) -> Observable<FileOperationResult<Int>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<Int>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                if deleteFiles {
                    let fm = FileManager.default
                    for record in records {
                        let url = URL(fileURLWithPath: record.fullSandboxPath)
                        try? fm.removeItem(at: url)
                    }
                }

                let ids = records.map { $0.id }
                let observables = ids.map { self.repository.removeFileRecord(fileId: $0) }
                return Observable.concat(observables)
                    .toArray()
                    .asObservable()
                    .map { _ -> FileOperationResult<Int> in .success(data: records.count) }
            }
    }

    func cleanupInvalidRecords() -> Observable<FileOperationResult<Int>> {
        return repository.fetchAllFileRecords()
            .flatMap { [weak self] records -> Observable<FileOperationResult<Int>> in
                guard let self = self else {
                    return Observable.just(.failure(error: .unknown(underlying: NSError(domain: "", code: -1))))
                }

                let fm = FileManager.default
                let invalidIds = records.filter { !fm.fileExists(atPath: $0.fullSandboxPath) }.map { $0.id }
                guard !invalidIds.isEmpty else { return Observable.just(.success(data: 0)) }

                let observables = invalidIds.map { self.repository.removeFileRecord(fileId: $0) }
                return Observable.concat(observables)
                    .toArray()
                    .asObservable()
                    .map { _ -> FileOperationResult<Int> in .success(data: invalidIds.count) }
            }
    }

    // MARK: - Private helpers

    private func sortFiles(_ files: [FileResourceModel], by option: FileSortOption, order: FileSortOrder) -> [FileResourceModel] {
        files.sorted { file1, file2 in
            let result: Bool
            switch option {
            case .creationDate:
                result = file1.creationDate < file2.creationDate
            case .modificationDate:
                result = file1.modificationDate < file2.modificationDate
            case .fileName:
                result = file1.fileName.localizedCompare(file2.fileName) == .orderedAscending
            case .fileSize:
                result = file1.fileSize < file2.fileSize
            }
            return order == .ascending ? result : !result
        }
    }
}
