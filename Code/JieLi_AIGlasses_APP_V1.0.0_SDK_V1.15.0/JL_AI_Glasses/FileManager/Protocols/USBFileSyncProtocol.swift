//
//  USBFileSyncProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol USBFileSyncProtocol {
    var connectedUSBDevice: USBDevice? { get }
    var usbDeviceChanged: Observable<USBDevice?> { get }
    var usbFilesChanged: Observable<[USBFileInfo]> { get }

    func scanUSBFiles() -> Observable<FileOperationResult<[USBFileInfo]>>
    func importFromUSB(_ usbFile: USBFileInfo, progressHandler: ((Double) -> Void)?) -> Observable<FileOperationResult<FileResourceModel>>
    func batchImportFromUSB(_ usbFiles: [USBFileInfo], progressHandler: ((Int, Int, Double) -> Void)?) -> Observable<FileOperationResult<BatchOperationResult<USBFileInfo>>>
    func exportToUSB(fileId: String, usbPath: String) -> Observable<FileOperationResult<USBFileInfo>>
    func batchExportToUSB(fileIds: [String], usbPath: String) -> Observable<FileOperationResult<BatchOperationResult<String>>>
    func createDirectoryOnUSB(path: String) -> Observable<FileOperationResult<Void>>
    func deleteUSBFile(_ usbFile: USBFileInfo) -> Observable<FileOperationResult<Void>>
    func batchDeleteUSBFiles(_ usbFiles: [USBFileInfo]) -> Observable<FileOperationResult<BatchOperationResult<USBFileInfo>>>
    func renameUSBFile(_ usbFile: USBFileInfo, newName: String) -> Observable<FileOperationResult<USBFileInfo>>
    func moveUSBFile(_ usbFile: USBFileInfo, to destinationPath: String) -> Observable<FileOperationResult<USBFileInfo>>

    func performTwoWaySync(strategy: SyncStrategy, conflictHandler: ((FileConflict) -> ConflictResolution)?) -> Observable<FileOperationResult<SyncReport>>
    func previewSync() -> Observable<FileOperationResult<SyncPreview>>
    func setAutoSync(enabled: Bool, strategy: SyncStrategy)
}

protocol USBOperationSecurityProtocol {
    func requestUSBAccess() -> Observable<Bool>
    func verifyUSBWritable() -> Observable<Bool>
    func checkUSBSpace(required: Int64) -> Observable<Bool>
    func safelyEjectUSB() -> Observable<Bool>
    func handleUSBDisconnect() -> Observable<Void>
}

protocol DataConsistencyProtocol {
    func validateConsistency() -> Observable<[(record: FileResourceModel, issue: ConsistencyIssue)]>
    func repairInconsistencies() -> Observable<RepairResult>
    func syncWithSandbox() -> Observable<SyncResult>
}
