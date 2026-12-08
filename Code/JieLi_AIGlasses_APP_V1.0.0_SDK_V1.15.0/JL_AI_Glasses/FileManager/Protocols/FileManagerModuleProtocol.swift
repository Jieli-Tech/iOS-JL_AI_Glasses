//
//  FileManagerModuleProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift

protocol FileManagerModuleProtocol {
    static var shared: FileManagerModuleProtocol { get }

    var filePicker: SystemFilePickerProtocol { get }
    var resourceManager: FileResourceManagerProtocol { get }
    var dataInterface: FileDataInterfaceProtocol { get }
    var sortDisplay: FileSortDisplayProtocol { get }
    var galleryDataProvider: FileGalleryDataProviderProtocol { get }
    var gallerySelection: FileGallerySelectionProtocol { get }
    var filePreview: FilePreviewProtocol { get }
    var diffComparator: FileDiffComparatorProtocol { get }
    var repository: FileRepositoryProtocol { get }
    var usbSync: USBFileSyncProtocol { get }
}

enum FileImportResult {
    case success(files: [FileResourceModel])
    case cancelled
    case failed(error: FileImportError)
    case partial(success: [FileResourceModel], failed: [(url: URL, error: FileImportError)])
}

enum FileImportError: Error {
    case pickerError(FilePickerError)
    case insufficientSpace
    case copyFailed(Error)
    case recordCreationFailed
    case invalidFile
}

struct SyncResult {
    let syncedCount: Int
    let failedCount: Int
    let details: [String]
}
