//
//  USBModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - USBDevice

struct USBDevice: Equatable {
    let identifier: String
    let name: String
    let totalSpace: Int64
    let freeSpace: Int64
    let mountPath: String
    let isWritable: Bool

    var usedSpace: Int64 { totalSpace - freeSpace }

    var usagePercentage: Double {
        guard totalSpace > 0 else { return 0 }
        return Double(usedSpace) / Double(totalSpace) * 100
    }
}

// MARK: - USBFileInfo

struct USBFileInfo {
    let path: String
    let name: String
    let size: Int64
    let creationDate: Date
    let modificationDate: Date
    let isDirectory: Bool
    let parentPath: String

    var fullPath: String { parentPath + "/" + name }
    var fileExtension: String { (name as NSString).pathExtension }
}

// MARK: - Sync types

enum SyncStrategy {
    case usbToLocal
    case localToUSB
    case twoWayMerge
    case twoWayNewest
    case twoWayLocalWin
    case twoWayUSBWin
}

struct FileConflict {
    let fileName: String
    let localFile: FileResourceModel?
    let usbFile: USBFileInfo?
    let conflictType: ConflictType
}

enum ConflictType {
    case bothModified
    case bothNew
    case localDeleted
    case usbDeleted
}

enum ConflictResolution {
    case keepLocal
    case keepUSB
    case keepBoth
    case skip
}

struct SyncReport {
    let strategy: SyncStrategy
    let startTime: Date
    let endTime: Date
    let importedCount: Int
    let exportedCount: Int
    let deletedLocalCount: Int
    let deletedUSBCount: Int
    let conflictCount: Int
    let failedCount: Int
    let details: [SyncDetail]

    var duration: TimeInterval { endTime.timeIntervalSince(startTime) }
}

struct SyncDetail {
    let fileName: String
    let action: SyncAction
    let status: SyncStatus
    let error: FileManagerError?
}

enum SyncAction {
    case importFromUSB
    case exportToUSB
    case deleteLocal
    case deleteUSB
    case skip
}

enum SyncStatus {
    case success
    case failed
    case skipped
}

struct SyncPreview {
    let toImport: [USBFileInfo]
    let toExport: [FileResourceModel]
    let toDeleteLocal: [FileResourceModel]
    let toDeleteUSB: [USBFileInfo]
    let conflicts: [FileConflict]
}

struct AutoSyncConfig {
    var isEnabled: Bool
    var strategy: SyncStrategy
    var syncOnConnect: Bool
    var syncInterval: TimeInterval?
    var excludePatterns: [String]
    var includePatterns: [String]?
}

// MARK: - USB transfer monitoring

struct USBTransferMonitor {
    let transferId: String
    let fileName: String
    let totalBytes: Int64
    let transferredBytes: Int64
    let startTime: Date
    let status: TransferStatus

    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(transferredBytes) / Double(totalBytes)
    }

    var speed: Double {
        let elapsed = Date().timeIntervalSince(startTime)
        guard elapsed > 0 else { return 0 }
        return Double(transferredBytes) / elapsed
    }

    var estimatedTimeRemaining: TimeInterval {
        let remainingBytes = totalBytes - transferredBytes
        guard speed > 0 else { return 0 }
        return Double(remainingBytes) / speed
    }
}

enum TransferStatus {
    case pending
    case transferring
    case paused
    case completed
    case failed
    case cancelled
}

// MARK: - USB operation errors

enum USBOperationError: Error {
    case deviceNotConnected
    case permissionDenied
    case readOnlyDevice
    case insufficientSpace
    case fileInUse
    case deviceDisconnected
    case transferInterrupted
    case invalidPath
    case fileNotFoundOnUSB
    case duplicateFileName
}

// MARK: - Consistency

enum ConsistencyIssue {
    case recordMissing
    case fileMissing
    case sizeMismatch
    case dateMismatch
    case hashMismatch
}

struct RepairResult {
    let fixedCount: Int
    let removedCount: Int
    let addedCount: Int
    let failedRepairs: [(id: String, error: FileManagerError)]
}
