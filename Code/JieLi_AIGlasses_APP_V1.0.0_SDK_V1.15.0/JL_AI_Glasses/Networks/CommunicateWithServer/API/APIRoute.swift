//
//  APIRoute.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - API 路由

enum APIRoute {
    // Auth 认证
    case sendCode(mobile: String, key: String?, captcha: String?)
    case captcha(mobile: String)
    case registerByMobile(mobile: String, password: String, code: String)
    case loginByPassword(mobile: String, password: String)
    case loginByMobile(mobile: String, code: String)
    case forgetPassword(mobile: String, password: String, code: String)
    case refreshToken
    case checkMobileRegistered(mobile: String)

    // User 用户
    case bindMobile(mobile: String, password: String, code: String)
    case unbindMobile
    case authMobile(code: String)
    case changeMobile(key: String, mobile: String, code: String)
    case changePassword(oldPass: String, newPass: String)
    case userInfo
    case updateUserInfo(info: UpdateUserInfoRequest)
    case userDevices
    case destroyAccount(code: String)

    // Bind 设备
    case masterBind(deviceUuid: String, deviceName: String, info: String)
    case masterUnbind(relateId: Int64)
    case license(deviceId: Int64)
    case updateLicense(deviceId: Int64)

    // MARK: - Path

    var path: String {
        switch self {
        // Auth
        case .sendCode:             return "/app/auth/sendCode"
        case .captcha:              return "/app/auth/captcha"
        case .registerByMobile:     return "/app/auth/registerByMobile"
        case .loginByPassword:      return "/app/auth/loginByPassword"
        case .loginByMobile:        return "/app/auth/loginByMobile"
        case .forgetPassword:       return "/app/auth/forgetPassword"
        case .refreshToken:         return "/app/auth/refreshToken"
        case .checkMobileRegistered:return "/app/auth/checkMobileRegistered"
        // User
        case .bindMobile:           return "/app/user/bindMobile"
        case .unbindMobile:         return "/app/user/unbindMobile"
        case .authMobile:           return "/app/user/authMobile"
        case .changeMobile:         return "/app/user/changeMobile"
        case .changePassword:       return "/app/user/changePassword"
        case .userInfo:             return "/app/user/info"
        case .updateUserInfo:       return "/app/user/info"
        case .userDevices:          return "/app/user/devices"
        case .destroyAccount:       return "/app/user/destroyAccount"
        // Bind
        case .masterBind:           return "/app/bind/masterBind"
        case .masterUnbind:         return "/app/bind/masterUnbind"
        case .license:              return "/app/bind/license"
        case .updateLicense:        return "/app/bind/updateLicense"
        }
    }

    var url: String { APIConfiguration.fullBaseURL + path }

    // MARK: - 请求体 (Codable → JSON)

    var body: (any Encodable)? {
        switch self {
        // Auth
        case let .sendCode(mobile, key, captcha):
            return SendCodeRequest(mobile: mobile, key: key, captcha: captcha)
        case let .captcha(mobile):
            return CaptchaRequest(mobile: mobile)
        case let .registerByMobile(mobile, password, code):
            return MobileRegisterRequest(code: code, mobile: mobile, password: password, appUuid: APIConfiguration.appUuid)
        case let .loginByPassword(mobile, password):
            return PasswordLoginRequest(mobile: mobile, password: password, appUuid: APIConfiguration.appUuid)
        case let .loginByMobile(mobile, code):
            return MobileLoginRequest(code: code, mobile: mobile, appUuid: APIConfiguration.appUuid)
        case let .forgetPassword(mobile, password, code):
            return ForgetPasswordRequest(mobile: mobile, password: password, code: code, appUuid: APIConfiguration.appUuid)
        case .refreshToken:
            return nil
        case let .checkMobileRegistered(mobile):
            return CheckMobileRegisteredRequest(mobile: mobile, appUuid: APIConfiguration.appUuid)
        // User
        case let .bindMobile(mobile, password, code):
            return BindMobileRequest(mobile: mobile, password: password, code: code)
        case .unbindMobile:
            return nil
        case let .authMobile(code):
            return MsgCodeRequest(code: code)
        case let .changeMobile(key, mobile, code):
            return ChangeMobileRequest(key: key, mobile: mobile, code: code)
        case let .changePassword(oldPass, newPass):
            return ChangePasswordRequest(oldPass: oldPass, newPass: newPass)
        case .userInfo:
            return nil
        case let .updateUserInfo(info):
            return info
        case .userDevices:
            return nil
        case let .destroyAccount(code):
            return MsgCodeRequest(code: code)
        // Bind
        case let .masterBind(deviceUuid, deviceName, info):
            return MasterBindRequest(deviceUuid: deviceUuid, deviceName: deviceName, info: info)
        case let .masterUnbind(relateId):
            return MasterUnbindRequest(relateId: relateId)
        case let .license(deviceId):
            return LicenseRequest(deviceId: deviceId)
        case let .updateLicense(deviceId):
            return LicenseRequest(deviceId: deviceId)
        }
    }

    /// 是否需要 JWT（部分 Auth 接口不需要）
    var requiresAuth: Bool {
        switch self {
        case .sendCode, .captcha, .registerByMobile, .loginByPassword, .loginByMobile,
             .forgetPassword, .checkMobileRegistered,
             .changeMobile, .changePassword, .destroyAccount:
            return false
        default:
            return true
        }
    }
}
