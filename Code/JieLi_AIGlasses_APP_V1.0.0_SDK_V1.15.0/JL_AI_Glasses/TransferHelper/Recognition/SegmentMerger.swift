//
//  SegmentMerger.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// ASR 转写分句与机器翻译译文组装器
enum SegmentMerger {

    /// 以 ASR definite utterance 为分段基准。
    /// - 翻译模式：`translations` 与 `asrUtterances` 一一对应，作为 targetText。
    /// - 仅转写模式：`translations` 忽略，targetText 为空。
    static func merge(
        sessionId: String,
        userId: Int64,
        mode: RecognitionMode,
        asrUtterances: [ASRUtterance],
        translations: [String]
    ) -> [RecognitionSegment] {
        let definite = asrUtterances.filter { $0.definite && !$0.text.isEmpty }

        var segments: [RecognitionSegment] = []
        segments.reserveCapacity(definite.count)
        for (order, utterance) in definite.enumerated() {
            let targetText = mode.hasTranslation ? translations[safe: order] ?? "" : ""
            segments.append(RecognitionSegment(
                id: UUID().uuidString,
                sessionId: sessionId,
                userId: userId,
                sortOrder: order,
                startMs: utterance.startTimeMs,
                endMs: utterance.endTimeMs,
                sourceText: utterance.text,
                targetText: targetText,
                speaker: utterance.speaker ?? "",
                hasTranslation: mode.hasTranslation && !targetText.isEmpty,
                targetAudio: Data(),
                isFinal: true
            ))
        }
        return segments
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
