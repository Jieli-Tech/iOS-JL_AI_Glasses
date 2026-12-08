//
//  AuthServiceTests.swift
//  JL_AI_GlassesTests
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import XCTest
@testable import JL_AI_Glasses

/// AuthService 单元测试
/// 使用 Mock 方式测试业务逻辑，不依赖真实网络请求
class AuthServiceTests: XCTestCase {
    
    var authService: AuthService!
    
    override func setUp() {
        super.setUp()
        authService = AuthService.shared
    }
    
    override func tearDown() {
        authService = nil
        super.tearDown()
    }
    
    // MARK: - 参数验证测试
    
    func testCheckCaptchaWithEmptyCode() {
        let expectation = self.expectation(description: "Empty code validation")
        
        authService.checkCaptcha(code: "", value: "test") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码标识不能为空"))
            case .success:
                XCTFail("Should fail with empty code")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckCaptchaWithEmptyValue() {
        let expectation = self.expectation(description: "Empty value validation")
        
        authService.checkCaptcha(code: "test", value: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码值不能为空"))
            case .success:
                XCTFail("Should fail with empty value")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsCaptchaWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation")
        
        authService.sendSmsCaptcha(mobile: "", code: "code", value: "value") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsCaptchaWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation")
        
        authService.sendSmsCaptcha(mobile: "123", code: "code", value: "value") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsCaptchaWithEmptyCode() {
        let expectation = self.expectation(description: "Empty captcha code validation")
        
        authService.sendSmsCaptcha(mobile: "13800138000", code: "", value: "value") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码标识不能为空"))
            case .success:
                XCTFail("Should fail with empty code")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsCaptchaWithEmptyValue() {
        let expectation = self.expectation(description: "Empty captcha value validation")
        
        authService.sendSmsCaptcha(mobile: "13800138000", code: "code", value: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码值不能为空"))
            case .success:
                XCTFail("Should fail with empty value")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckRegisterWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for checkRegister")
        
        authService.checkRegister(mobile: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckRegisterWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation for checkRegister")
        
        authService.checkRegister(mobile: "12345") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRegisterWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for register")
        
        authService.register(mobile: "", password: "123456", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRegisterWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation for register")
        
        authService.register(mobile: "123", password: "123456", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRegisterWithEmptyPassword() {
        let expectation = self.expectation(description: "Empty password validation")
        
        authService.register(mobile: "13800138000", password: "", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.newPasswordRequired)
            case .success:
                XCTFail("Should fail with empty password")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRegisterWithShortPassword() {
        let expectation = self.expectation(description: "Short password validation")
        
        authService.register(mobile: "13800138000", password: "12345", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("密码长度不能少于6位"))
            case .success:
                XCTFail("Should fail with short password")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRegisterWithEmptyCode() {
        let expectation = self.expectation(description: "Empty code validation for register")
        
        authService.register(mobile: "13800138000", password: "123456", code: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码不能为空"))
            case .success:
                XCTFail("Should fail with empty code")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testResetPasswordWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for resetPassword")
        
        authService.resetPassword(mobile: "", password: "newpass", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testResetPasswordWithEmptyPassword() {
        let expectation = self.expectation(description: "Empty password validation for resetPassword")
        
        authService.resetPassword(mobile: "13800138000", password: "", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.newPasswordRequired)
            case .success:
                XCTFail("Should fail with empty password")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testResetPasswordWithShortPassword() {
        let expectation = self.expectation(description: "Short password validation for resetPassword")
        
        authService.resetPassword(mobile: "13800138000", password: "12345", code: "654321") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("密码长度不能少于6位"))
            case .success:
                XCTFail("Should fail with short password")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSmsLoginWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for smsLogin")
        
        authService.smsLogin(mobile: "", code: "123456") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSmsLoginWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation for smsLogin")
        
        authService.smsLogin(mobile: "123456", code: "123456") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSmsLoginWithEmptyCode() {
        let expectation = self.expectation(description: "Empty code validation for smsLogin")
        
        authService.smsLogin(mobile: "13800138000", code: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码不能为空"))
            case .success:
                XCTFail("Should fail with empty code")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testPasswordLoginWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for passwordLogin")
        
        authService.passwordLogin(mobile: "", password: "123456") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testPasswordLoginWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation for passwordLogin")
        
        authService.passwordLogin(mobile: "123456789", password: "123456") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testPasswordLoginWithEmptyPassword() {
        let expectation = self.expectation(description: "Empty password validation for passwordLogin")
        
        authService.passwordLogin(mobile: "13800138000", password: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("密码不能为空"))
            case .success:
                XCTFail("Should fail with empty password")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckTokenWithEmptyToken() {
        let expectation = self.expectation(description: "Empty token validation")
        
        authService.checkToken("") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("Token 不能为空"))
            case .success:
                XCTFail("Should fail with empty token")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testRefreshTokenWithEmptyToken() {
        let expectation = self.expectation(description: "Empty token validation for refresh")
        
        authService.refreshToken("") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("Token 不能为空"))
            case .success:
                XCTFail("Should fail with empty token")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckSmsCodeWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for checkSmsCode")
        
        authService.checkSmsCode(mobile: "", code: "123456") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testCheckSmsCodeWithEmptyCode() {
        let expectation = self.expectation(description: "Empty code validation for checkSmsCode")
        
        authService.checkSmsCode(mobile: "13800138000", code: "") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("验证码不能为空"))
            case .success:
                XCTFail("Should fail with empty code")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsRegisterCodeWithEmptyMobile() {
        let expectation = self.expectation(description: "Empty mobile validation for sendSmsRegisterCode")
        
        authService.sendSmsRegisterCode(mobile: "", code: "code", value: "value") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.mobileRequired)
            case .success:
                XCTFail("Should fail with empty mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
    
    func testSendSmsRegisterCodeWithInvalidMobile() {
        let expectation = self.expectation(description: "Invalid mobile validation for sendSmsRegisterCode")
        
        authService.sendSmsRegisterCode(mobile: "123", code: "code", value: "value") { result in
            switch result {
            case .failure(let error):
                XCTAssertEqual(error, APIError.invalidParameters("手机号格式不正确"))
            case .success:
                XCTFail("Should fail with invalid mobile")
            }
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 1.0)
    }
}
