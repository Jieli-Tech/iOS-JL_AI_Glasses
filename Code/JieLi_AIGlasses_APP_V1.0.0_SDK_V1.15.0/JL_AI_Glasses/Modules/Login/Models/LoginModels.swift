//
//  LoginModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 登录模式枚举，驱动单页面 UI 切换
enum LoginMode: Int {
    case password = 0
    case sms = 1
}

/// 登录请求结果
enum LoginResult {
    case success(AppTokenVo)
    case failure(APIError)
}

/// 图片验证码展示数据
struct CaptchaData {
    let base64Image: String
    let code: String
    var captchaKey: String { code }
    init(from response: CaptchaResponse) {
        self.base64Image = response.image
        self.code = response.key
    }
}

/// Token 校验结果
enum TokenValidationResult {
    case valid
    case refreshed
    case invalid
}

/// 性别
enum Gender: Int {
    case male = 1
    case female = 0
}
