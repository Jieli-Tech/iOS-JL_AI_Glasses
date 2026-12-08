//
//  FileSortDisplayProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol FileSortDisplayProtocol {
    var currentSortOption: FileSortOption { get }
    var currentSortOrder: FileSortOrder { get }
    var sortOptionChanged: Observable<FileSortOption> { get }
    var sortOrderChanged: Observable<FileSortOrder> { get }

    func setSortOption(_ option: FileSortOption)
    func setSortOrder(_ order: FileSortOrder)
    func toggleSortOrder()
    func sortFiles(_ files: [FileResourceModel]) -> [FileResourceModel]
    func getSortDescription() -> String
}
