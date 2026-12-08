//
//  AIRecordDialogModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources
import UIKit

/// 录音对话列表 Cell 模型
struct AIRecordDialogCellModel {
    let speakerKey: String
    let speakerTitle: String
    let speakerColor: UIColor
    let original: String
    let translate: String
    let startTime: TimeInterval
    let endTime: TimeInterval
    var isHighlighted: Bool

    var hasTranslation: Bool {
        !translate.isEmpty
    }
}

/// 说话人颜色分配器
enum AIRecordSpeakerPalette {

    static let firstSpeakerColor = UIColor.eHex("#28CE41")
    static let secondSpeakerColor = UIColor.eHex("#3D9AFF")

    static func color(for index: Int) -> UIColor {
        switch index {
        case 0:
            return firstSpeakerColor
        case 1:
            return secondSpeakerColor
        default:
            return randomSpeakerColor()
        }
    }

    /// 随机生成说话人颜色，排除白色/接近白色。
    private static func randomSpeakerColor() -> UIColor {
        var color = UIColor.white
        repeat {
            let hue = CGFloat.random(in: 0..<1)
            let saturation = CGFloat.random(in: 0.55...0.85)
            let brightness = CGFloat.random(in: 0.60...0.90)
            color = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
        } while isCloseToWhite(color)
        return color
    }

    private static func isCloseToWhite(_ color: UIColor) -> Bool {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return true }
        return red + green + blue > 2.8
    }
}

/// 识别会话 → 对话 Cell 模型
enum AIRecordDialogModelFactory {

    static func makeModels(session: RecognitionSession) -> [AIRecordDialogCellModel] {
        let segments = session.segments
        var speakerKeys: [String] = []

        func key(for segment: RecognitionSegment) -> String {
            let raw = segment.speaker.trimmingCharacters(in: .whitespacesAndNewlines)
            return raw.isEmpty ? "__empty_speaker__" : raw
        }

        for segment in segments {
            let speakerKey = key(for: segment)
            if !speakerKeys.contains(speakerKey) {
                speakerKeys.append(speakerKey)
            }
        }

        return segments.map { segment in
            let speakerKey = key(for: segment)
            let speakerIndex = speakerKeys.firstIndex(of: speakerKey) ?? 0
            return AIRecordDialogCellModel(
                speakerKey: speakerKey,
                speakerTitle: R.string.localizable.speakerD(speakerIndex + 1),
                speakerColor: AIRecordSpeakerPalette.color(for: speakerIndex),
                original: segment.sourceText,
                translate: segment.targetText,
                startTime: Double(segment.startMs) / 1000.0,
                endTime: Double(segment.endMs) / 1000.0,
                isHighlighted: false
            )
        }
    }
}
