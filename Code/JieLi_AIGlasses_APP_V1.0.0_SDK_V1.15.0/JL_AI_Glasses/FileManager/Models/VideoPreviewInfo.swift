//
//  VideoPreviewInfo.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

enum FilePreviewType {
    case image
    case video
    case document
    case audio
    case unknown
}

struct VideoPreviewInfo {
    let duration: TimeInterval
    let durationString: String
    let resolution: CGSize?
    let thumbnail: Data?
}
