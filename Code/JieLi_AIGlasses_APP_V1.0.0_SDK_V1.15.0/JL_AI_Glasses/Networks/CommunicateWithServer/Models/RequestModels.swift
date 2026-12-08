//
//  RequestModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - Auth 请求体

struct CaptchaRequest: Encodable {
    let mobile: String
}

struct SendCodeRequest: Encodable {
    let mobile: String
    let key: String?
    let captcha: String?
}

struct MobileRegisterRequest: Encodable {
    let code: String
    let mobile: String
    let password: String
    let appUuid: String
}

struct PasswordLoginRequest: Encodable {
    let mobile: String
    let password: String
    let appUuid: String
}

struct MobileLoginRequest: Encodable {
    let code: String
    let mobile: String
    let appUuid: String
}

struct ForgetPasswordRequest: Encodable {
    let mobile: String
    let password: String
    let code: String
    let appUuid: String
}

struct CheckMobileRegisteredRequest: Encodable {
    let mobile: String
    let appUuid: String
}

// MARK: - User 请求体

struct BindMobileRequest: Encodable {
    let mobile: String
    let password: String
    let code: String
}

struct MsgCodeRequest: Encodable {
    let code: String
}

struct ChangeMobileRequest: Encodable {
    let key: String
    let mobile: String
    let code: String
}

struct ChangePasswordRequest: Encodable {
    let oldPass: String
    let newPass: String
}

struct UpdateUserInfoRequest: Encodable {
    let username: String?
    let gender: Int?
    let birthday: String?
}

// MARK: - Bind 请求体

struct MasterBindRequest: Encodable {
    let deviceUuid: String
    let deviceName: String
    let info: String
}

struct MasterUnbindRequest: Encodable {
    let relateId: Int64
}

struct LicenseRequest: Encodable {
    let deviceId: Int64
}
