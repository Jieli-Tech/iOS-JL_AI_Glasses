//
//  AITranslateRecordModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

/// 录音类型
enum AITranslateRecordType: Int, CaseIterable {
    case all
    case onSite
    case call

    var title: String {
        switch self {
        case .all:
            return R.string.localizable.all()
        case .onSite:
            return R.string.localizable.onSiteRecording()
        case .call:
            return R.string.localizable.phoneCallRecording()
        }
    }
}

/// 录音记录模型
struct AITranslateRecordItem {
    let id: String
    let title: String
    let date: String
    let time: String
    let type: AITranslateRecordType
    let isTranscribed: Bool
    let audioURL: URL?
    let recognitionSessionId: String
    let deviceUUID: String
    let fileCluster: UInt32

    init(
        id: String,
        title: String,
        date: String,
        time: String,
        type: AITranslateRecordType,
        isTranscribed: Bool,
        audioURL: URL?,
        recognitionSessionId: String = "",
        deviceUUID: String = "",
        fileCluster: UInt32 = 0
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.time = time
        self.type = type
        self.isTranscribed = isTranscribed
        self.audioURL = audioURL
        self.recognitionSessionId = recognitionSessionId
        self.deviceUUID = deviceUUID
        self.fileCluster = fileCluster
    }
}
