//
//  OTAHelpButton.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// OTA 页面通用按钮样式
class OTAHelpButton: UIButton {

    /// 样式枚举
    enum Style {
        /// 蓝色实心按钮（主操作）
        case solid
        /// 淡蓝底蓝色文字按钮（次要操作）
        case outline
    }

    // MARK: - Constants

    private static let blueColor = UIColor.eHex("#3D9AFF")
    private static let blueBgColor = UIColor.eHex("#3D9AFF", alpha: 0.06)

    // MARK: - Init

    convenience init(title: String, style: Style) {
        self.init(type: .system)
        setTitle(title, for: .normal)
        titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        layer.cornerRadius = 24
        clipsToBounds = true

        switch style {
        case .solid:
            backgroundColor = Self.blueColor
            setTitleColor(.white, for: .normal)
        case .outline:
            backgroundColor = Self.blueBgColor
            setTitleColor(Self.blueColor, for: .normal)
        }
    }
}
