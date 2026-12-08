//
//  F2FPlaybackModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 面对面翻译播放页的一句话片段
struct F2FPlaybackSegment {
    let speaker: FaceToFaceSpeaker
    let sourceText: String
    let targetText: String
    /// 该句在整段音频中的起始时间
    let startTime: TimeInterval
    /// 该句目标语言 TTS 音频时长（秒）
    let duration: TimeInterval

    var endTime: TimeInterval {
        startTime + duration
    }
}
