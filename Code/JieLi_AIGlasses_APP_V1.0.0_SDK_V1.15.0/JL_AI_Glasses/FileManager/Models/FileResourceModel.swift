//
//  FileResourceModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - FileResourceModel

struct FileResourceModel: Codable, Equatable, Identifiable {
    let id: String
    let fileName: String
    let fileExtension: String
    let fileSize: Int64
    let creationDate: Date
    let modificationDate: Date
    let sourceURL: String
    let sandboxPath: String
    let fileHash: String?
    let metadata: [String: AnyCodable]?

    var fullSandboxPath: String { sandboxPath + "/" + fileName }

    var displaySize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    static func == (lhs: FileResourceModel, rhs: FileResourceModel) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - FileMetadata

struct FileMetadata: Codable {
    let originalDeviceName: String?
    let importDate: Date
    let importMethod: ImportMethod
    let tags: [String]?
    let notes: String?
}

enum ImportMethod: String, Codable {
    case singleFile
    case multipleFiles
    case folder
    case incremental
}

// MARK: - FileSnapshot

struct FileSnapshot: Codable {
    let snapshotDate: Date
    let files: [FileResourceModel]
    let sourceIdentifier: String
}
