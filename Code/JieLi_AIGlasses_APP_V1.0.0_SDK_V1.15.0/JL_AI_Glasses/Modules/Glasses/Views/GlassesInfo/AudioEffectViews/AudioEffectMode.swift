//
//  AudioEffectMode.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources

/// EQ 模式，对应 JL_EQMode
enum AudioEffectMode: Int, CaseIterable {
    case normal = 0      // 自然 -> JL_EQModeNORMAL (0)
    case rock = 1        // 摇滚 -> JL_EQModeROCK (1)
    case pop = 2         // 流行 -> JL_EQModePOP (2)
    case classical = 3   // 古典 -> JL_EQModeCLASSIC (3)
    case jazz = 4        // 爵士 -> JL_EQModeJAZZ (4)
    case country = 5     // 乡村 -> JL_EQModeCOUNTRY (5)
    case custom = 6      // 自定义 -> JL_EQModeCUSTOM (6)

    /// 从 JL_EQMode 转换为 AudioEffectMode
    static func from(jlMode: UInt8) -> AudioEffectMode {
        guard let mode = AudioEffectMode(rawValue: Int(jlMode)) else {
            return .normal
        }
        return mode
    }

    /// 转换为 JL_EQMode 的原始值
    var jlModeValue: UInt8 {
        return UInt8(self.rawValue)
    }

    var title: String {
        switch self {
        case .normal:
            return R.string.localizable.natural()
        case .rock:
            return R.string.localizable.rock()
        case .pop:
            return R.string.localizable.pop()
        case .classical:
            return R.string.localizable.classical()
        case .jazz:
            return R.string.localizable.jazz()
        case .country:
            return R.string.localizable.country()
        case .custom:
            return R.string.localizable.custom()
        }
    }

    var iconNormal: UIImage? {
        switch self {
        case .normal:
            return R.image.eq_icon_norm_nor()
        case .rock:
            return R.image.eq_icon_rock_nor()
        case .pop:
            return R.image.eq_icon_pop_nor()
        case .classical:
            return R.image.eq_icon_classic_nor()
        case .jazz:
            return R.image.eq_icon_jazz_nol()
        case .country:
            return R.image.eq_icon_country_nor()
        case .custom:
            return R.image.eq_icon_custom_nor()
        }
    }

    var iconSelected: UIImage? {
        switch self {
        case .normal:
            return R.image.eq_icon_norm_sel()
        case .rock:
            return R.image.eq_icon_rock_sel()
        case .pop:
            return R.image.eq_icon_pop_sel()
        case .classical:
            return R.image.eq_icon_classic_sel()
        case .jazz:
            return R.image.eq_icon_jazz_sel()
        case .country:
            return R.image.eq_icon_country_sel()
        case .custom:
            return R.image.eq_icon_custom_sel()
        }
    }
}
