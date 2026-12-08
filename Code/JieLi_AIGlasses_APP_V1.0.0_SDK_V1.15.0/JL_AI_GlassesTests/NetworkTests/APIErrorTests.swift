//
//  APIErrorTests.swift
//  JL_AI_GlassesTests
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import XCTest
@testable import JL_AI_Glasses

/// APIError 单元测试
class APIErrorTests: XCTestCase {
    
    // MARK: - 错误代码测试
    
    func testUnknownErrorCode() {
        let error = APIError.unknown
        XCTAssertEqual(error.code, -10000)
        XCTAssertEqual(error.localizedDescription, "未知错误")
    }
    
    func testNetworkErrorCode() {
        let error = APIError.networkError("Connection failed")
        XCTAssertEqual(error.code, -10001)
        XCTAssertEqual(error.localizedDescription, "网络错误: Connection failed")
    }
    
    func testServerErrorCode() {
        let error = APIError.serverError(-500, "Internal Server Error")
        XCTAssertEqual(error.code, -500)
        XCTAssertEqual(error.localizedDescription, "Internal Server Error")
    }
    
    func testParsingErrorCode() {
        let error = APIError.parsingError("Invalid JSON")
        XCTAssertEqual(error.code, -10002)
        XCTAssertEqual(error.localizedDescription, "数据解析错误: Invalid JSON")
    }
    
    func testInvalidParametersErrorCode() {
        let error = APIError.invalidParameters("Missing field")
        XCTAssertEqual(error.code, -10003)
        XCTAssertEqual(error.localizedDescription, "参数错误: Missing field")
    }
    
    func testMobileRequiredErrorCode() {
        let error = APIError.mobileRequired
        XCTAssertEqual(error.code, -10001)
        XCTAssertEqual(error.localizedDescription, "手机号不能为空")
    }
    
    func testSmsCodeErrorCode() {
        let error = APIError.smsCodeError
        XCTAssertEqual(error.code, -10002)
        XCTAssertEqual(error.localizedDescription, "短信验证码错误")
    }
    
    func testMobileAlreadyRegisteredErrorCode() {
        let error = APIError.mobileAlreadyRegistered
        XCTAssertEqual(error.code, -10003)
        XCTAssertEqual(error.localizedDescription, "当前手机已经注册")
    }
    
    func testAccountNotRegisteredErrorCode() {
        let error = APIError.accountNotRegistered
        XCTAssertEqual(error.code, -10004)
        XCTAssertEqual(error.localizedDescription, "当前帐号未注册")
    }
    
    func testInvalidPasswordErrorCode() {
        let error = APIError.invalidPassword
        XCTAssertEqual(error.code, -10005)
        XCTAssertEqual(error.localizedDescription, "帐号密码错误")
    }
    
    func testNewPasswordRequiredErrorCode() {
        let error = APIError.newPasswordRequired
        XCTAssertEqual(error.code, -10006)
        XCTAssertEqual(error.localizedDescription, "新密码不能为空")
    }
    
    func testOldPasswordErrorCode() {
        let error = APIError.oldPasswordError
        XCTAssertEqual(error.code, -10007)
        XCTAssertEqual(error.localizedDescription, "旧密码错误")
    }
    
    func testSettingsErrorCode() {
        let error = APIError.settingsError
        XCTAssertEqual(error.code, -10008)
        XCTAssertEqual(error.localizedDescription, "设置错误")
    }
    
    func testMobileNotExistErrorCode() {
        let error = APIError.mobileNotExist
        XCTAssertEqual(error.code, -10009)
        XCTAssertEqual(error.localizedDescription, "手机号不存在")
    }
    
    func testTokenExpiredErrorCode() {
        let error = APIError.tokenExpired
        XCTAssertEqual(error.code, -20000)
        XCTAssertEqual(error.localizedDescription, "Token 已过期")
    }
    
    func testCaptchaErrorCode() {
        let error = APIError.captchaError
        XCTAssertEqual(error.code, -10107)
        XCTAssertEqual(error.localizedDescription, "图片验证码错误")
    }
    
    func testSendTooFrequentErrorCode() {
        let error = APIError.sendTooFrequent
        XCTAssertEqual(error.code, -10010)
        XCTAssertEqual(error.localizedDescription, "发送过于频繁，请稍后再试")
    }
    
    func testDailyLimitExceededErrorCode() {
        let error = APIError.dailyLimitExceeded
        XCTAssertEqual(error.code, -10011)
        XCTAssertEqual(error.localizedDescription, "今日发送次数已达上限")
    }
    
    func testTimeoutErrorCode() {
        let error = APIError.timeout
        XCTAssertEqual(error.code, -10012)
        XCTAssertEqual(error.localizedDescription, "请求超时，请稍后重试")
    }
    
    func testNoNetworkErrorCode() {
        let error = APIError.noNetwork
        XCTAssertEqual(error.code, -10013)
        XCTAssertEqual(error.localizedDescription, "无网络连接，请检查网络设置")
    }
    
    // MARK: - 服务器错误代码转换测试
    
    func testFromServerCodeMobileRequired() {
        let error = APIError.fromServerCode(-10001, message: "手机号不能为空")
        XCTAssertEqual(error, APIError.mobileRequired)
    }
    
    func testFromServerCodeSmsCodeError() {
        let error = APIError.fromServerCode(-10002, message: "短信验证码错误")
        XCTAssertEqual(error, APIError.smsCodeError)
    }
    
    func testFromServerCodeMobileAlreadyRegistered() {
        let error = APIError.fromServerCode(-10003, message: "当前手机已经注册")
        XCTAssertEqual(error, APIError.mobileAlreadyRegistered)
    }
    
    func testFromServerCodeAccountNotRegistered() {
        let error = APIError.fromServerCode(-10004, message: "当前帐号未注册")
        XCTAssertEqual(error, APIError.accountNotRegistered)
    }
    
    func testFromServerCodeInvalidPassword() {
        let error = APIError.fromServerCode(-10005, message: "帐号密码错误")
        XCTAssertEqual(error, APIError.invalidPassword)
    }
    
    func testFromServerCodeNewPasswordRequired() {
        let error = APIError.fromServerCode(-10006, message: "新密码不能为空")
        XCTAssertEqual(error, APIError.newPasswordRequired)
    }
    
    func testFromServerCodeOldPasswordError() {
        let error = APIError.fromServerCode(-10007, message: "旧密码错误")
        XCTAssertEqual(error, APIError.oldPasswordError)
    }
    
    func testFromServerCodeSettingsError() {
        let error = APIError.fromServerCode(-10008, message: "设置错误")
        XCTAssertEqual(error, APIError.settingsError)
    }
    
    func testFromServerCodeMobileNotExist() {
        let error = APIError.fromServerCode(-10009, message: "手机号不存在")
        XCTAssertEqual(error, APIError.mobileNotExist)
    }
    
    func testFromServerCodeTokenExpired() {
        let error = APIError.fromServerCode(-20000, message: "Token 已过期")
        XCTAssertEqual(error, APIError.tokenExpired)
    }
    
    func testFromServerCodeCaptchaError() {
        let error = APIError.fromServerCode(-10107, message: "图片验证码错误")
        XCTAssertEqual(error, APIError.captchaError)
    }
    
    func testFromServerCodeUnknownError() {
        let error = APIError.fromServerCode(-99999, message: "未知服务器错误")
        if case .serverError(let code, let message) = error {
            XCTAssertEqual(code, -99999)
            XCTAssertEqual(message, "未知服务器错误")
        } else {
            XCTFail("Expected serverError")
        }
    }
    
    // MARK: - 错误相等性测试
    
    func testErrorEquality() {
        XCTAssertEqual(APIError.unknown, APIError.unknown)
        XCTAssertEqual(APIError.mobileRequired, APIError.mobileRequired)
        XCTAssertEqual(APIError.smsCodeError, APIError.smsCodeError)
        XCTAssertNotEqual(APIError.unknown, APIError.mobileRequired)
    }
    
    func testServerErrorEquality() {
        let error1 = APIError.serverError(-500, "Error")
        let error2 = APIError.serverError(-500, "Error")
        let error3 = APIError.serverError(-501, "Error")
        let error4 = APIError.serverError(-500, "Different")
        
        XCTAssertEqual(error1, error2)
        XCTAssertNotEqual(error1, error3)
        XCTAssertNotEqual(error1, error4)
    }
    
    func testNetworkErrorEquality() {
        let error1 = APIError.networkError("Error")
        let error2 = APIError.networkError("Error")
        let error3 = APIError.networkError("Different")
        
        XCTAssertEqual(error1, error2)
        XCTAssertNotEqual(error1, error3)
    }
}
