//
//  FileGallerySelection.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift
import RxRelay

final class FileGallerySelection: FileGallerySelectionProtocol {

    private let stateRelay = BehaviorRelay<FileSelectionState>(
        value: FileSelectionState(selectedFileIds: [], isSelecting: false, selectionMode: .single)
    )

    var dataInterface: FileDataInterfaceProtocol?

    var selectionState: FileSelectionState { stateRelay.value }
    var selectionStateChanged: Observable<FileSelectionState> { stateRelay.asObservable().distinctUntilChanged() }

    func startSelection(mode: SelectionMode) {
        let current = stateRelay.value
        stateRelay.accept(FileSelectionState(
            selectedFileIds: [],
            isSelecting: true,
            selectionMode: mode
        ))
    }

    func endSelection() {
        stateRelay.accept(FileSelectionState(
            selectedFileIds: [],
            isSelecting: false,
            selectionMode: .single
        ))
    }

    func toggleSelection(fileId: String) {
        var current = stateRelay.value
        guard current.isSelecting else { return }

        if current.selectedFileIds.contains(fileId) {
            deselectFile(fileId: fileId)
        } else {
            selectFile(fileId: fileId)
        }
    }

    func selectFile(fileId: String) {
        var current = stateRelay.value
        guard current.isSelecting else { return }

        switch current.selectionMode {
        case .single:
            current = FileSelectionState(
                selectedFileIds: [fileId],
                isSelecting: true,
                selectionMode: current.selectionMode
            )
        case .multiple:
            var ids = current.selectedFileIds
            ids.insert(fileId)
            current = FileSelectionState(
                selectedFileIds: ids,
                isSelecting: true,
                selectionMode: current.selectionMode
            )
        }
        stateRelay.accept(current)
    }

    func deselectFile(fileId: String) {
        var current = stateRelay.value
        var ids = current.selectedFileIds
        ids.remove(fileId)
        stateRelay.accept(FileSelectionState(
            selectedFileIds: ids,
            isSelecting: current.isSelecting,
            selectionMode: current.selectionMode
        ))
    }

    func selectAll(fileIds: [String]) {
        var current = stateRelay.value
        stateRelay.accept(FileSelectionState(
            selectedFileIds: Set(fileIds),
            isSelecting: current.isSelecting,
            selectionMode: current.selectionMode
        ))
    }

    func deselectAll() {
        var current = stateRelay.value
        stateRelay.accept(FileSelectionState(
            selectedFileIds: [],
            isSelecting: current.isSelecting,
            selectionMode: current.selectionMode
        ))
    }

    func getSelectedFiles() -> Observable<[FileResourceModel]> {
        guard let dataInterface = dataInterface else {
            return Observable.just([])
        }
        return dataInterface.readAllFiles().map { result in
            guard case .success(let files) = result else { return [] }
            let selectedIds = self.stateRelay.value.selectedFileIds
            return files.filter { selectedIds.contains($0.id) }
        }
    }

    func deleteSelectedFiles() -> Observable<FileOperationResult<Int>> {
        let selectedIds = Array(stateRelay.value.selectedFileIds)
        guard !selectedIds.isEmpty, let dataInterface = dataInterface else {
            return Observable.just(.failure(error: .fileNotFound))
        }
        return dataInterface.deleteFileRecords(fileIds: selectedIds).map { batchResult in
            if case .failure = batchResult {
                return .failure(error: .fileDeleteFailed(underlying: NSError(domain: "selection", code: -1)))
            }
            return .success(data: selectedIds.count)
        }
    }

    func shareSelectedFiles(from viewController: UIViewController) {
        getSelectedFiles()
            .subscribe(onNext: { files in
                let urls = files.map { URL(fileURLWithPath: $0.fullSandboxPath) }
                let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
                viewController.present(controller, animated: true)
            })
            .disposed(by: DisposeBag())
    }
}
