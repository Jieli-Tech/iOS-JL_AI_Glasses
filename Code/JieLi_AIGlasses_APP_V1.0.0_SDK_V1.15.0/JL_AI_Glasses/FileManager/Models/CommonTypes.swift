//
//  CommonTypes.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - Sort types

enum FileSortOption {
    case creationDate
    case modificationDate
    case fileName
    case fileSize
}

enum FileSortOrder {
    case ascending
    case descending
}

// MARK: - Operation results

enum FileOperationResult<T> {
    case success(data: T)
    case failure(error: FileManagerError)
}

struct BatchOperationResult<T> {
    let successItems: [T]
    let failedItems: [(item: T, error: FileManagerError)]
    let successCount: Int
    let failedCount: Int

    var isAllSuccess: Bool { failedCount == 0 }
    var isAllFailed: Bool { successCount == 0 }
}

// MARK: - Query & pagination

struct FileQueryPredicate {
    var fileName: String?
    var fileExtension: String?
    var dateRange: (start: Date, end: Date)?
    var sizeRange: (min: Int64, max: Int64)?
    var sortBy: FileSortOption
    var sortOrder: FileSortOrder

    init(
        fileName: String? = nil,
        fileExtension: String? = nil,
        dateRange: (start: Date, end: Date)? = nil,
        sizeRange: (min: Int64, max: Int64)? = nil,
        sortBy: FileSortOption = .creationDate,
        sortOrder: FileSortOrder = .descending
    ) {
        self.fileName = fileName
        self.fileExtension = fileExtension
        self.dateRange = dateRange
        self.sizeRange = sizeRange
        self.sortBy = sortBy
        self.sortOrder = sortOrder
    }
}

struct PaginatedResult<T> {
    let items: [T]
    let totalCount: Int
    let page: Int
    let pageSize: Int
    let hasMore: Bool

    var totalPages: Int { (totalCount + pageSize - 1) / pageSize }
}

// MARK: - Copy progress

enum FileCopyProgress {
    case started(totalFiles: Int)
    case progress(currentFile: Int, totalFiles: Int, fileName: String, percentage: Double)
    case completed(successCount: Int, failedCount: Int)
    case failed(error: FileManagerError)
}

// MARK: - Reactive states

enum FileListState {
    case idle
    case loading
    case loaded(files: [FileResourceModel])
    case empty
    case error(FileManagerError)
}

enum CopyOperationState {
    case idle
    case selectingFiles
    case copying(progress: FileCopyProgress)
    case completed(successCount: Int, failedCount: Int)
    case cancelled
    case failed(FileManagerError)
}

enum DiffComparisonState {
    case idle
    case comparing
    case completed(result: FileDiffResult)
    case failed(FileManagerError)
}
