//
//  ASTSpeakerConfig.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/4.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// AST 同传 TTS 音色配置：目标语言 → speaker_id
///
/// 规则：
/// - 中/英默认 → zh_female_cancan_uranus_bigtts
/// - 日 → ja_male_bv524_uranus_bigtts
/// - 西(es-mx) → es_female_bv084_uranus_bigtts
/// - 印尼 → id_female_bv161_uranus_bigtts
/// - 巴葡(pt-br / pt) → pt_female_bv173_uranus_bigtts
/// - 未配置的语言返回 nil，请求不下发 speaker_id，由服务端使用默认音色
enum ASTSpeakerConfig {

    /// 目标语言 code → speaker_id
    /// 兼容地区码写法（es-mx / pt-br），与主工程语言 code（es / pt）同值
    static let speakerByLanguage: [String: String] = [
        "zh": "zh_female_cancan_uranus_bigtts",
        "en": "zh_female_cancan_uranus_bigtts",
        "ja": "ja_male_bv524_uranus_bigtts",
        "es": "es_female_bv084_uranus_bigtts",
        "es-mx": "es_female_bv084_uranus_bigtts",
        "id": "id_female_bv161_uranus_bigtts",
        "pt": "pt_female_bv173_uranus_bigtts",
        "pt-br": "pt_female_bv173_uranus_bigtts"
    ]

    /// 查询目标语言对应的 speaker_id；未配置返回 nil
    static func speakerId(for language: String) -> String? {
        speakerByLanguage[language]
    }
}
