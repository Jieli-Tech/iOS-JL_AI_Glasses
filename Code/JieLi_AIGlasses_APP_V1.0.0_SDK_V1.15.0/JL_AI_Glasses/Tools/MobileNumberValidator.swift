//
//  MobileNumberValidator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/22.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 手机号校验与输入规范
enum MobileNumberValidator {

    /// 手机号长度
    static let length = 11

    /// 中国大陆手机号正则：1 开头，第二位 3-9，共 11 位数字
    private static let pattern = "^1[3-9]\\d{9}$"

    private static let regex = try? NSRegularExpression(pattern: pattern)

    /// 校验是否为合法的中国大陆手机号
    static func isValid(_ mobile: String) -> Bool {
        guard mobile.count == length, let regex = regex else { return false }
        let range = NSRange(location: 0, length: (mobile as NSString).length)
        return regex.firstMatch(in: mobile, options: [], range: range) != nil
    }

    /// 仅保留 ASCII 数字并按最大长度截断
    static func sanitize(_ text: String) -> String {
        let digits = text.filter { "0123456789".contains($0) }
        return String(digits.prefix(length))
    }
}
