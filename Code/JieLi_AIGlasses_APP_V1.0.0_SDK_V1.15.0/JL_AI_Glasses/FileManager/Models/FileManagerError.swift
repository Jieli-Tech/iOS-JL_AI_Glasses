//
//  FileManagerError.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

enum FileManagerError: Error, LocalizedError {
    case accessDenied
    case securityScopeError
    case fileNotFound
    case fileAlreadyExists
    case fileCopyFailed(underlying: Error)
    case fileDeleteFailed(underlying: Error)
    case fileReadFailed(underlying: Error)
    case fileWriteFailed(underlying: Error)
    case storageFull
    case storageNotAvailable
    case deviceDisconnected
    case deviceNotAvailable
    case invalidFileData
    case serializationFailed
    case deserializationFailed
    case unknown(underlying: Error)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            return R.string.localizable.cannotAccessFilePleaseCheckPermissions()
        case .fileNotFound:
            return R.string.localizable.fileNotFound()
        case .storageFull:
            return R.string.localizable.insufficientStorageSpace()
        case .deviceDisconnected:
            return R.string.localizable.externalDeviceDisconnected()
        case .cancelled:
            return R.string.localizable.operationCancelled()
        default:
            return R.string.localizable.fileOperationFailed()
        }
    }
}
