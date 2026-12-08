//
//  APIConfigurationTests.swift
//  JL_AI_GlassesTests
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import XCTest
@testable import JL_AI_Glasses

/// APIConfiguration 单元测试
class APIConfigurationTests: XCTestCase {
    
    // MARK: - 环境配置测试
    
    func testTestEnvironmentBaseURL() {
        let environment = APIEnvironment.test
        XCTAssertEqual(environment.baseURL, "http://test03.jieliapp.com")
    }
    
    func testProductionEnvironmentBaseURL() {
        let environment = APIEnvironment.production
        XCTAssertEqual(environment.baseURL, "https://health.jieliapp.com")
    }
    
    func testDefaultConfiguration() {
        XCTAssertEqual(APIConfiguration.apiVersion, "/health/v1")
        XCTAssertEqual(APIConfiguration.timeoutInterval, 30.0)
        XCTAssertEqual(APIConfiguration.smsSendInterval, 120)
        XCTAssertEqual(APIConfiguration.smsCodeValidity, 600)
        XCTAssertEqual(APIConfiguration.maxDailySmsCount, 5)
    }
    
    func testFullBaseURLWithTestEnvironment() {
        APIConfiguration.environment = .test
        XCTAssertEqual(APIConfiguration.fullBaseURL, "http://test03.jieliapp.com/health/v1")
    }
    
    func testFullBaseURLWithProductionEnvironment() {
        APIConfiguration.environment = .production
        XCTAssertEqual(APIConfiguration.fullBaseURL, "https://health.jieliapp.com/health/v1")
    }
    
    // MARK: - API 路由测试
    
    func testCaptchaRoute() {
        let route = APIRoute.captcha
        XCTAssertEqual(route.path, "/api/auth/captcha")
        XCTAssertEqual(route.method, "GET")
        XCTAssertNil(route.parameters)
    }
    
    func testCheckCaptchaRoute() {
        let route = APIRoute.checkCaptcha(code: "test-code", value: "test-value")
        XCTAssertEqual(route.path, "/api/auth/captcha/check")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["code"] as? String, "test-code")
        XCTAssertEqual(route.parameters?["value"] as? String, "test-value")
    }
    
    func testSendSmsCaptchaRoute() {
        let route = APIRoute.sendSmsCaptcha(mobile: "13800138000", code: "captcha-code", value: "captcha-value")
        XCTAssertEqual(route.path, "/api/auth/sms/captcha/send")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["code"] as? String, "captcha-code")
        XCTAssertEqual(route.parameters?["value"] as? String, "captcha-value")
    }
    
    func testSendSmsRegisterCodeRoute() {
        let route = APIRoute.sendSmsRegisterCode(mobile: "13800138000", code: "captcha-code", value: "captcha-value")
        XCTAssertEqual(route.path, "/api/auth/sms/captcha/sendregistercode")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
    }
    
    func testCheckSmsCodeRoute() {
        let route = APIRoute.checkSmsCode(mobile: "13800138000", code: "123456")
        XCTAssertEqual(route.path, "/api/auth/sms/check")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["code"] as? String, "123456")
    }
    
    func testCheckRegisterRoute() {
        let route = APIRoute.checkRegister(mobile: "13800138000")
        XCTAssertEqual(route.path, "/api/auth/sms/checkregister")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
    }
    
    func testRegisterRoute() {
        let route = APIRoute.register(mobile: "13800138000", password: "123456", code: "654321")
        XCTAssertEqual(route.path, "/api/auth/sms/register")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["password"] as? String, "123456")
        XCTAssertEqual(route.parameters?["code"] as? String, "654321")
    }
    
    func testResetPasswordRoute() {
        let route = APIRoute.resetPassword(mobile: "13800138000", password: "newpass", code: "654321")
        XCTAssertEqual(route.path, "/api/auth/sms/resetpassword")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["password"] as? String, "newpass")
        XCTAssertEqual(route.parameters?["code"] as? String, "654321")
    }
    
    func testSmsLoginRoute() {
        let route = APIRoute.smsLogin(mobile: "13800138000", code: "123456")
        XCTAssertEqual(route.path, "/api/auth/sms/login")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["code"] as? String, "123456")
    }
    
    func testPasswordLoginRoute() {
        let route = APIRoute.passwordLogin(mobile: "13800138000", password: "123456")
        XCTAssertEqual(route.path, "/api/auth/user/login")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["mobile"] as? String, "13800138000")
        XCTAssertEqual(route.parameters?["password"] as? String, "123456")
    }
    
    func testCheckTokenRoute() {
        let route = APIRoute.checkToken(token: "test-token")
        XCTAssertEqual(route.path, "/api/auth/user/check")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["token"] as? String, "test-token")
    }
    
    func testRefreshTokenRoute() {
        let route = APIRoute.refreshToken(token: "test-token")
        XCTAssertEqual(route.path, "/api/auth/user/refresh")
        XCTAssertEqual(route.method, "GET")
        XCTAssertEqual(route.parameters?["token"] as? String, "test-token")
    }
    
    // MARK: - URL 构建测试
    
    func testRouteURLWithTestEnvironment() {
        APIConfiguration.environment = .test
        let route = APIRoute.captcha
        XCTAssertEqual(route.url, "http://test03.jieliapp.com/health/v1/api/auth/captcha")
    }
    
    func testRouteURLWithProductionEnvironment() {
        APIConfiguration.environment = .production
        let route = APIRoute.captcha
        XCTAssertEqual(route.url, "https://health.jieliapp.com/health/v1/api/auth/captcha")
    }
}
