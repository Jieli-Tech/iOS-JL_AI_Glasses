//
//  ResponseModelsTests.swift
//  JL_AI_GlassesTests
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import XCTest
@testable import JL_AI_Glasses

/// 响应模型单元测试
class ResponseModelsTests: XCTestCase {
    
    // MARK: - ServerResponse 测试
    
    func testServerResponseDecoding() {
        let json = """
        {
            "code": 0,
            "data": {
                "access_token": "test-token",
                "token_type": "JWT",
                "expires_in": 604800
            },
            "msg": "执行成功"
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(ServerResponse<LoginResponse>.self, from: data)
        
        XCTAssertEqual(response.code, 0)
        XCTAssertEqual(response.msg, "执行成功")
        XCTAssertNotNil(response.data)
        XCTAssertEqual(response.data?.accessToken, "test-token")
        XCTAssertEqual(response.data?.tokenType, "JWT")
        XCTAssertEqual(response.data?.expiresIn, 604800)
    }
    
    func testServerResponseWithNullData() {
        let json = """
        {
            "code": -10001,
            "data": null,
            "msg": "手机号不能为空"
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(ServerResponse<EmptyResponse>.self, from: data)
        
        XCTAssertEqual(response.code, -10001)
        XCTAssertEqual(response.msg, "手机号不能为空")
        XCTAssertNil(response.data)
    }
    
    // MARK: - CaptchaResponse 测试
    
    func testCaptchaResponseDecoding() {
        let json = """
        {
            "base64": "R0lGODlhZAAeAPcAAAAAA...",
            "code": "bd286f09-da3e-43ee-aa37-5c168e156e5f",
            "type": "gif",
            "updateTime": "2024-07-15 17:11:28"
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(CaptchaResponse.self, from: data)
        
        XCTAssertEqual(response.base64, "R0lGODlhZAAeAPcAAAAAA...")
        XCTAssertEqual(response.code, "bd286f09-da3e-43ee-aa37-5c168e156e5f")
        XCTAssertEqual(response.type, "gif")
        XCTAssertEqual(response.updateTime, "2024-07-15 17:11:28")
    }
    
    func testCaptchaResponseWithoutUpdateTime() {
        let json = """
        {
            "base64": "R0lGODlhZAAeAPcAAAAAA...",
            "code": "test-code",
            "type": "gif"
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(CaptchaResponse.self, from: data)
        
        XCTAssertEqual(response.base64, "R0lGODlhZAAeAPcAAAAAA...")
        XCTAssertEqual(response.code, "test-code")
        XCTAssertEqual(response.type, "gif")
        XCTAssertNil(response.updateTime)
    }
    
    // MARK: - LoginResponse 测试
    
    func testLoginResponseDecoding() {
        let json = """
        {
            "access_token": "eyJhbGciOiJIUzI1NiJ9...",
            "token_type": "JWT",
            "expires_in": 604800
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(LoginResponse.self, from: data)
        
        XCTAssertEqual(response.accessToken, "eyJhbGciOiJIUzI1NiJ9...")
        XCTAssertEqual(response.tokenType, "JWT")
        XCTAssertEqual(response.expiresIn, 604800)
    }
    
    func testLoginResponseEncoding() {
        let login = LoginResponse(accessToken: "test-token", tokenType: "JWT", expiresIn: 3600)
        let data = try! JSONEncoder().encode(login)
        let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
        
        XCTAssertEqual(json["access_token"] as? String, "test-token")
        XCTAssertEqual(json["token_type"] as? String, "JWT")
        XCTAssertEqual(json["expires_in"] as? TimeInterval, 3600)
    }
    
    // MARK: - TokenCheckResponse 测试
    
    func testTokenCheckResponseDecoding() {
        let json = """
        {
            "exp": "2021-03-25 14:59:19",
            "iat": "2021-03-18 14:59:19"
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(TokenCheckResponse.self, from: data)
        
        XCTAssertEqual(response.exp, "2021-03-25 14:59:19")
        XCTAssertEqual(response.iat, "2021-03-18 14:59:19")
    }
    
    // MARK: - TokenRefreshResponse 测试
    
    func testTokenRefreshResponseDecoding() {
        let json = """
        {
            "access_token": "new-token",
            "token_type": "JWT",
            "expires_in": 604800
        }
        """
        
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(TokenRefreshResponse.self, from: data)
        
        XCTAssertEqual(response.accessToken, "new-token")
        XCTAssertEqual(response.tokenType, "JWT")
        XCTAssertEqual(response.expiresIn, 604800)
    }
    
    // MARK: - BoolResponse 测试
    
    func testBoolResponseDecodingTrue() {
        let json = "true"
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(BoolResponse.self, from: data)
        
        XCTAssertTrue(response.value)
    }
    
    func testBoolResponseDecodingFalse() {
        let json = "false"
        let data = json.data(using: .utf8)!
        let response = try! JSONDecoder().decode(BoolResponse.self, from: data)
        
        XCTAssertFalse(response.value)
    }
    
    func testBoolResponseEncoding() {
        let boolResponse = BoolResponse(value: true)
        let data = try! JSONEncoder().encode(boolResponse)
        let json = String(data: data, encoding: .utf8)!
        
        XCTAssertEqual(json, "true")
    }
    
    // MARK: - SmsSendRecord 测试
    
    func testSmsSendRecordCanSend() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date().addingTimeInterval(-130), dailyCount: 1)
        XCTAssertTrue(record.canSend())
    }
    
    func testSmsSendRecordCannotSendTooFrequent() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date().addingTimeInterval(-60), dailyCount: 1)
        XCTAssertFalse(record.canSend())
    }
    
    func testSmsSendRecordDailyLimitNotReached() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date(), dailyCount: 4)
        XCTAssertFalse(record.isDailyLimitReached())
    }
    
    func testSmsSendRecordDailyLimitReached() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date(), dailyCount: 5)
        XCTAssertTrue(record.isDailyLimitReached())
    }
    
    func testSmsSendRecordDailyLimitExceeded() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date(), dailyCount: 6)
        XCTAssertTrue(record.isDailyLimitReached())
    }
    
    func testSmsSendRecordEncoding() {
        let record = SmsSendRecord(mobile: "13800138000", sendTime: Date(), dailyCount: 3)
        let data = try! JSONEncoder().encode(record)
        let decoded = try! JSONDecoder().decode(SmsSendRecord.self, from: data)
        
        XCTAssertEqual(decoded.mobile, record.mobile)
        XCTAssertEqual(decoded.dailyCount, record.dailyCount)
    }
    
    // MARK: - UserInfo 测试
    
    func testUserInfoDecoding() {
        let json = """
        {
            "id": "1367075707782139906",
            "mobile": "13800138000",
            "type": "user"
        }
        """
        
        let data = json.data(using: .utf8)!
        let user = try! JSONDecoder().decode(UserInfo.self, from: data)
        
        XCTAssertEqual(user.id, "1367075707782139906")
        XCTAssertEqual(user.mobile, "13800138000")
        XCTAssertEqual(user.type, "user")
    }
    
    func testUserInfoEncoding() {
        let user = UserInfo(id: "123", mobile: "13800138000", type: "user")
        let data = try! JSONEncoder().encode(user)
        let json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
        
        XCTAssertEqual(json["id"] as? String, "123")
        XCTAssertEqual(json["mobile"] as? String, "13800138000")
        XCTAssertEqual(json["type"] as? String, "user")
    }
    
    // MARK: - EmptyResponse 测试
    
    func testEmptyResponseDecoding() {
        let json = "{}"
        let data = json.data(using: .utf8)!
        let _ = try! JSONDecoder().decode(EmptyResponse.self, from: data)
        // 空响应应该能正常解码
        XCTAssertTrue(true)
    }
}
