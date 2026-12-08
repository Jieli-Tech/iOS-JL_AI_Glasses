//
//  APIConfiguration.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - API 环境

enum APIEnvironment {
    case test
    case production

    var baseURL: String {
        switch self {
        case .test:
            return "http://test03.jieliapp.com"
        case .production:
            return "http://log.jieliapp.com"
        }
    }
}

// MARK: - API 配置

struct APIConfiguration {
    /// 当前环境
    static var environment: APIEnvironment = .production

    /// 基础 URL
    static var baseURL: String { environment.baseURL }

    /// API 前缀（JLEBike）
    static let apiPrefix = "/JLEBike/v1/api"

    /// 完整 Base URL
    static var fullBaseURL: String { baseURL + apiPrefix }

    /// 应用 UUID（需后端分配）
    static let appUuid = "YOUR_APP_UUID"

    /// 请求超时
    static let timeoutInterval: TimeInterval = 30

    /// 短信间隔（秒）
    static let smsSendInterval: TimeInterval = 120

    /// 每日最大短信数
    static let maxDailySmsCount = 5

    // MARK: - 外部文档地址

    /// 隐私政策页面地址
    ///
    /// 由服务端独立托管，与 API 环境无关，故使用绝对地址。
    /// 所有隐私政策入口统一引用此处，勿在别处硬编码。
    static let privacyPolicyURL = "https://cam.jieliapp.com/app/jieli_ai_glasses_app_privacy_policy.html"
}
