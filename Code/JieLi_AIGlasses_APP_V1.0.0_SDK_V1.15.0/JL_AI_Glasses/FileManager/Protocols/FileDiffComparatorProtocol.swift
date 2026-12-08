//
//  FileDiffComparatorProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol FileDiffComparatorProtocol {
    func compare(
        externalFiles: [FileResourceModel],
        sandboxFiles: [FileResourceModel]
    ) -> FileDiffResult

    func compareWithExternalFolder(folderURL: URL) -> Observable<FileDiffResult>

    func performIncrementalCopy(
        diffResult: FileDiffResult,
        diffTypes: [FileDiffType]
    ) -> Observable<FileCopyProgress>

    func saveSnapshot(files: [FileResourceModel])
    func loadLastSnapshot() -> [FileResourceModel]?
    func generateDiffReport(diffResult: FileDiffResult) -> String
}
