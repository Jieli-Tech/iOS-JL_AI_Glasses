//
//  ResponseModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 基础响应

struct ServerResponse<T: Codable>: Codable {
    let code: Int
    let msg: String?
    let data: T?

    enum CodingKeys: String, CodingKey { case code, msg, data }
}

struct EmptyResponse: Codable {}

// MARK: - 布尔响应（data 为 Bool 直传时）

struct BoolResponse: Codable {
    let value: Bool

    init(value: Bool) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        value = try container.decode(Bool.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

// MARK: - Auth 响应

/// 登录/注册/刷新 返回的 token
struct AppTokenVo: Codable {
    let accessToken: String

    enum CodingKeys: String, CodingKey {
        case accessToken
    }
}

/// 检查手机号状态
struct CheckMobileStatusVo: Codable {
    let registered: Bool
    let bindWechat: Bool?
    let bindMiniProgram: Bool?
}

// MARK: - User 响应

/// 用户信息
struct UserInfoVo: Codable {
    let id: Int64
    let username: String?
    let avatar: String?
    let gender: Int?
    let mac: String?
    let mobile: String?
    let wxAppOpenid: String?
    let birthday: String?
}

/// 已绑定设备
struct BindDeviceVo: Codable {
    let id: Int64
    let master: Bool?
    let uuid: String?
    let name: String?
    let info: String?
    let createTime: String?
    let relateId: Int64?
}

/// 修改手机号 - 验证 key
struct ChangeMobileKeyVo: Codable {
    let key: String
}

// MARK: - Captcha

struct CaptchaResponse: Codable {
    /// 图片验证码的 key，后续发送短信时需要回传
    let key: String
    /// 图片验证码，base64 编码
    let image: String
}

// MARK: - Bind 响应

/// 设备准许证
struct LicenseVo: Codable {
    let deviceId: Int64
    let license: String
}
