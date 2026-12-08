//
//  FileDataInterfaceProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol FileDataInterfaceProtocol {

    // MARK: - Create

    func createFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<FileResourceModel>>
    func createFileRecords(_ models: [FileResourceModel]) -> Observable<FileOperationResult<[FileResourceModel]>>
    func createOrUpdateFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<(model: FileResourceModel, isNew: Bool)>>
    func importAndCreateRecord(sourceURL: URL, metadata: [String: Any]?) -> Observable<FileOperationResult<FileResourceModel>>

    // MARK: - Read

    func readFile(fileId: String) -> Observable<FileOperationResult<FileResourceModel>>
    func readFileByName(fileName: String) -> Observable<FileOperationResult<FileResourceModel>>
    func readAllFiles() -> Observable<FileOperationResult<[FileResourceModel]>>
    func readFiles(with predicate: FileQueryPredicate) -> Observable<FileOperationResult<[FileResourceModel]>>
    func readFilesPaginated(with predicate: FileQueryPredicate, page: Int, pageSize: Int) -> Observable<FileOperationResult<PaginatedResult<FileResourceModel>>>
    func fileExists(fileId: String) -> Observable<Bool>
    func fileNameExists(fileName: String) -> Observable<Bool>
    func getTotalFileCount() -> Observable<Int>
    func getFileCount(with predicate: FileQueryPredicate) -> Observable<Int>

    // MARK: - Update

    func updateFileRecord(_ model: FileResourceModel) -> Observable<FileOperationResult<FileResourceModel>>
    func updateFileRecords(_ models: [FileResourceModel]) -> Observable<FileOperationResult<BatchOperationResult<FileResourceModel>>>
    func updateFileMetadata(fileId: String, metadata: [String: Any]) -> Observable<FileOperationResult<Void>>
    func updateModificationDate(fileId: String, modificationDate: Date) -> Observable<FileOperationResult<Void>>
    func renameFile(fileId: String, newFileName: String) -> Observable<FileOperationResult<FileResourceModel>>
    func moveFile(fileId: String, destinationPath: String) -> Observable<FileOperationResult<FileResourceModel>>
    func copyFile(fileId: String, newFileName: String?) -> Observable<FileOperationResult<FileResourceModel>>

    // MARK: - Delete

    func deleteFileRecord(fileId: String) -> Observable<FileOperationResult<Void>>
    func deleteFileRecords(fileIds: [String]) -> Observable<FileOperationResult<BatchOperationResult<String>>>
    func deleteFiles(with predicate: FileQueryPredicate) -> Observable<FileOperationResult<Int>>
    func deleteRecordOnly(fileId: String) -> Observable<FileOperationResult<Void>>
    func deleteAllRecords(deleteFiles: Bool) -> Observable<FileOperationResult<Int>>
    func cleanupInvalidRecords() -> Observable<FileOperationResult<Int>>
}
