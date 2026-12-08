//
//  APIError.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

/// API 错误类型
enum APIError: Error, Equatable {
    /// 未知错误
    case unknown
    /// 网络错误
    case networkError(String)
    /// 服务器错误
    case serverError(Int, String)
    /// 解析错误
    case parsingError(String)
    /// 参数错误
    case invalidParameters(String)
    /// 手机号不能为空
    case mobileRequired
    /// 短信验证码错误
    case smsCodeError
    /// 当前手机已经注册
    case mobileAlreadyRegistered
    /// 当前帐号未注册
    case accountNotRegistered
    /// 帐号密码错误
    case invalidPassword
    /// 新密码不能为空
    case newPasswordRequired
    /// 旧密码错误
    case oldPasswordError
    /// 设置错误
    case settingsError
    /// 手机号不存在
    case mobileNotExist
    /// Token 已过期
    case tokenExpired
    /// 图片验证码错误
    case captchaError
    /// 发送过于频繁
    case sendTooFrequent
    /// 超过每日发送限制
    case dailyLimitExceeded
    /// 请求超时
    case timeout
    /// 无网络连接
    case noNetwork
    
    /// 错误代码
    var code: Int {
        switch self {
        case .unknown:
            return -10000
        case .networkError:
            return -10001
        case .serverError(let code, _):
            return code
        case .parsingError:
            return -10002
        case .invalidParameters:
            return -10003
        case .mobileRequired:
            return -10001
        case .smsCodeError:
            return -10002
        case .mobileAlreadyRegistered:
            return -10003
        case .accountNotRegistered:
            return -10004
        case .invalidPassword:
            return -10005
        case .newPasswordRequired:
            return -10006
        case .oldPasswordError:
            return -10007
        case .settingsError:
            return -10008
        case .mobileNotExist:
            return -10009
        case .tokenExpired:
            return -20000
        case .captchaError:
            return -10107
        case .sendTooFrequent:
            return -10010
        case .dailyLimitExceeded:
            return -10011
        case .timeout:
            return -10012
        case .noNetwork:
            return -10013
        }
    }
    
    /// 错误描述
    var localizedDescription: String {
        switch self {
        case .unknown:
            return R.string.localizable.unknownError()
        case .networkError(let message):
            return R.string.localizable.networkError(message)
        case .serverError(_, let message):
            return message
        case .parsingError(let message):
            return R.string.localizable.dataParsingError(message)
        case .invalidParameters(let message):
            return R.string.localizable.parameterError(message)
        case .mobileRequired:
            return R.string.localizable.mobileNumberIsRequired()
        case .smsCodeError:
            return R.string.localizable.smsVerificationCodeError()
        case .mobileAlreadyRegistered:
            return R.string.localizable.thisMobileNumberIsAlreadyRegistered()
        case .accountNotRegistered:
            return R.string.localizable.thisAccountIsNotRegistered()
        case .invalidPassword:
            return R.string.localizable.invalidAccountOrPassword()
        case .newPasswordRequired:
            return R.string.localizable.newPasswordIsRequired()
        case .oldPasswordError:
            return R.string.localizable.oldPasswordIsIncorrect()
        case .settingsError:
            return R.string.localizable.settingsError()
        case .mobileNotExist:
            return R.string.localizable.mobileNumberDoesNotExist()
        case .tokenExpired:
            return R.string.localizable.tokenHasExpired()
        case .captchaError:
            return R.string.localizable.captchaVerificationError()
        case .sendTooFrequent:
            return R.string.localizable.sendingTooFrequentlyPleaseTryAgainLater()
        case .dailyLimitExceeded:
            return R.string.localizable.dailySendingLimitExceeded()
        case .timeout:
            return R.string.localizable.requestTimeoutPleaseTryAgainLater()
        case .noNetwork:
            return R.string.localizable.noNetworkConnectionPleaseCheckYourNetworkSettings()
        }
    }
    
    /// 根据服务器错误代码创建错误
    /// - Parameters:
    ///   - code: 服务器错误代码
    ///   - message: 错误消息
    /// - Returns: APIError
    static func fromServerCode(_ code: Int, message: String?) -> APIError {
        switch code {
        case -10001:
            return .mobileRequired
        case -10002:
            return .smsCodeError
        case -10003:
            return .mobileAlreadyRegistered
        case -10004:
            return .accountNotRegistered
        case -10005:
            return .invalidPassword
        case -10006:
            return .newPasswordRequired
        case -10007:
            return .oldPasswordError
        case -10008:
            return .settingsError
        case -10009:
            return .mobileNotExist
        case -20000:
            return .tokenExpired
        case -10107:
            return .captchaError
        default:
            return .serverError(code, message ?? R.string.localizable.serverError())
        }
    }
}

// MARK: - 错误响应包装

/// 错误响应包装器
struct ErrorResponse: Codable {
    let code: Int
    let msg: String?
    let data: String?
}
