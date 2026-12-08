//
//  FileGallerySelectionProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift

protocol FileGallerySelectionProtocol {
    var selectionState: FileSelectionState { get }
    var selectionStateChanged: Observable<FileSelectionState> { get }

    func startSelection(mode: SelectionMode)
    func endSelection()
    func toggleSelection(fileId: String)
    func selectFile(fileId: String)
    func deselectFile(fileId: String)
    func selectAll(fileIds: [String])
    func deselectAll()
    func getSelectedFiles() -> Observable<[FileResourceModel]>
    func deleteSelectedFiles() -> Observable<FileOperationResult<Int>>
    func shareSelectedFiles(from viewController: UIViewController)
}
