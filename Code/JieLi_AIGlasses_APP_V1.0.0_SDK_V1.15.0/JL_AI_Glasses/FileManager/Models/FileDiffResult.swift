//
//  FileDiffResult.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

enum FileDiffType {
    case added
    case modified
    case deleted
    case unchanged
}

struct FileDiffItem {
    let fileName: String
    let diffType: FileDiffType
    let externalFile: FileResourceModel?
    let sandboxFile: FileResourceModel?
    let changeDescription: String
}

struct FileDiffResult {
    let addedFiles: [FileDiffItem]
    let modifiedFiles: [FileDiffItem]
    let deletedFiles: [FileDiffItem]
    let unchangedFiles: [FileDiffItem]
    let summary: String

    var hasDifferences: Bool {
        !addedFiles.isEmpty || !modifiedFiles.isEmpty || !deletedFiles.isEmpty
    }
}
