//
//  F2FTranslateHelperPool.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 面对面翻译双翻译器生命周期容器
///
/// 两个翻译器在进入面对面翻译页面时创建并常驻，退出页面时销毁：
/// - `phoneToGlasses`：手机端采麦 → 眼镜端播放（手机语言为源，眼镜语言为目标）
/// - `glassesToPhone`：眼镜端采麦 → 手机端播放（眼镜语言为源，手机语言为目标）
final class F2FTranslateHelperPool {

    private(set) var phoneToGlasses: TranslateHelper?
    private(set) var glassesToPhone: TranslateHelper?

    /// 创建两个翻译器（幂等）
    func createIfNeeded() {
        if phoneToGlasses == nil {
            phoneToGlasses = TranslateHelper()
        }
        if glassesToPhone == nil {
            glassesToPhone = TranslateHelper()
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FTranslateHelperPool] 创建双翻译器 phoneToGlasses=\(phoneToGlasses != nil), glassesToPhone=\(glassesToPhone != nil)")
    }

    /// 销毁两个翻译器
    func destroy() {
        phoneToGlasses?.reset()
        glassesToPhone?.reset()
        phoneToGlasses = nil
        glassesToPhone = nil
        JLLogManager.logLevel(.DEBUG, content: "[F2FTranslateHelperPool] 销毁双翻译器")
    }

    var isReady: Bool {
        phoneToGlasses != nil && glassesToPhone != nil
    }
}
