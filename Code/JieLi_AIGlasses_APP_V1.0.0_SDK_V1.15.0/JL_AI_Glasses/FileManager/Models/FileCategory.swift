//
//  FileCategory.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

enum FileCategory: String, CaseIterable {
    case all = "all"
    case image = "image"
    case video = "video"
    case document = "document"
    case audio = "audio"

    var icon: String {
        switch self {
        case .all: return "📁"
        case .image: return "🖼️"
        case .video: return "🎬"
        case .document: return "📄"
        case .audio: return "🎵"
        }
    }

    var displayName: String {
        switch self {
        case .all: return R.string.localizable.all()
        case .image: return R.string.localizable.image()
        case .video: return R.string.localizable.video()
        case .document: return R.string.localizable.document()
        case .audio: return R.string.localizable.audio()
        }
    }
}
