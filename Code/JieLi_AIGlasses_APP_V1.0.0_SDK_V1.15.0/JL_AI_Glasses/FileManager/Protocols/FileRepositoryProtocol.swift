//
//  FileRepositoryProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol FileRepositoryProtocol {
    func saveFileRecord(_ model: FileResourceModel) -> Observable<Void>
    func saveFileRecords(_ models: [FileResourceModel]) -> Observable<Void>
    func fetchFileRecord(fileId: String) -> Observable<FileResourceModel?>
    func fetchAllFileRecords() -> Observable<[FileResourceModel]>
    func removeFileRecord(fileId: String) -> Observable<Void>
    func saveSnapshot(_ files: [FileResourceModel])
    func loadSnapshot() -> [FileResourceModel]?
    func getSandboxFilePath(fileName: String) -> URL
    func sandboxFileExists(fileName: String) -> Bool
    func getSandboxFileSize(fileName: String) -> Int64?
}
