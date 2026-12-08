//
//  FileSelectionState.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

enum SelectionMode {
    case single
    case multiple
}

struct FileSelectionState: Equatable {
    let selectedFileIds: Set<String>
    let isSelecting: Bool
    let selectionMode: SelectionMode

    var selectedCount: Int { selectedFileIds.count }

    func isSelected(_ fileId: String) -> Bool {
        selectedFileIds.contains(fileId)
    }
}
