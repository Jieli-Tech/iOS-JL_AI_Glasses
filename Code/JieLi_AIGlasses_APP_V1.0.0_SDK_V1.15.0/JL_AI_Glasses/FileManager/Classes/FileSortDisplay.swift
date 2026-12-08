//
//  FileSortDisplay.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxRelay
import RswiftResources

final class FileSortDisplay: FileSortDisplayProtocol {

    private let sortOptionRelay = BehaviorRelay<FileSortOption>(value: .creationDate)
    private let sortOrderRelay = BehaviorRelay<FileSortOrder>(value: .descending)

    var currentSortOption: FileSortOption { sortOptionRelay.value }
    var currentSortOrder: FileSortOrder { sortOrderRelay.value }

    var sortOptionChanged: Observable<FileSortOption> { sortOptionRelay.asObservable().distinctUntilChanged() }
    var sortOrderChanged: Observable<FileSortOrder> { sortOrderRelay.asObservable().distinctUntilChanged() }

    func setSortOption(_ option: FileSortOption) {
        sortOptionRelay.accept(option)
    }

    func setSortOrder(_ order: FileSortOrder) {
        sortOrderRelay.accept(order)
    }

    func toggleSortOrder() {
        let newOrder: FileSortOrder = sortOrderRelay.value == .ascending ? .descending : .ascending
        sortOrderRelay.accept(newOrder)
    }

    func sortFiles(_ files: [FileResourceModel]) -> [FileResourceModel] {
        let option = sortOptionRelay.value
        let order = sortOrderRelay.value
        return files.sorted { file1, file2 in
            let result: Bool
            switch option {
            case .creationDate:
                result = file1.creationDate < file2.creationDate
            case .modificationDate:
                result = file1.modificationDate < file2.modificationDate
            case .fileName:
                result = file1.fileName.localizedCompare(file2.fileName) == .orderedAscending
            case .fileSize:
                result = file1.fileSize < file2.fileSize
            }
            return order == .ascending ? result : !result
        }
    }

    func getSortDescription() -> String {
        let option: String
        switch sortOptionRelay.value {
        case .creationDate: option = R.string.localizable.creationDate()
        case .modificationDate: option = R.string.localizable.modificationDate()
        case .fileName: option = R.string.localizable.fileName()
        case .fileSize: option = R.string.localizable.fileSize()
        }
        let order = sortOrderRelay.value == .ascending ? R.string.localizable.ascending() : R.string.localizable.descending()
        return R.string.localizable.by(option,order)
    }
}
