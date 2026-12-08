//
//  JWTHelper.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// JWT 解析工具
///
/// 注意：**不要依赖客户端本地时间戳来判断 JWT 是否有效。**
/// 正确做法是拿着 token 去调用 refreshToken 接口：
///   - 刷新成功 → token 有效，存储新 token
///   - 刷新失败 → token 已失效
/// 参见 `AuthValidator` 和 `NetworkManager.handleUnauthorized`。
enum JWTHelper {

    // MARK: - 解析

    /// 从 JWT payload 中解析 exp（过期时间戳）
    /// - Note: 仅用于信息展示 / 调试，**不应**用于 token 有效性判断
    static func expirationDate(from token: String) -> Date? {
        guard let payload = parsePayload(token),
              let exp = payload["exp"] as? TimeInterval else { return nil }
        return Date(timeIntervalSince1970: exp)
    }

    /// 从 JWT payload 中解析用户 ID
    ///
    /// 按优先级尝试: `sub` → `userId` → `id`
    static func userId(from token: String) -> Int64? {
        guard let payload = parsePayload(token),
              let raw = (payload["sub"] ?? payload["userId"] ?? payload["id"]) else { return nil }
        return Int64("\(raw)")
    }

    // MARK: - Helpers

    private static func parsePayload(_ token: String) -> [String: Any]? {
        let segments = token.components(separatedBy: ".")
        guard segments.count == 3 else { return nil }
        guard let data = base64URLDecode(segments[1]),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json
    }

    private static func base64URLDecode(_ base64URL: String) -> Data? {
        var base64 = base64URL
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 {
            base64.append("=")
        }
        return Data(base64Encoded: base64)
    }
}
