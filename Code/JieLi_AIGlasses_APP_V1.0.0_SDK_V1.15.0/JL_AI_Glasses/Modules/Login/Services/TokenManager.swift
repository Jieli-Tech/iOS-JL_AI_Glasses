//
//  TokenManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

final class TokenManager {
    static let shared = TokenManager()
    private init() { loadFromStorage() }

    // MARK: - 用户变更通知

    /// 登录 / 登出 / Token 刷新时发送
    static let userDidChange = Notification.Name("com.jieli.login.userDidChange")

    private enum Key {
        static let token = "com.jieli.login.accessToken"
        static let type = "com.jieli.login.tokenType"
        static let expires = "com.jieli.login.expiresAt"
    }

    private(set) var accessToken: String?
    private(set) var tokenType: String?
    private(set) var expiresAt: Date?

    var isLoggedIn: Bool { isTokenValid() }

    func saveToken(_ response: AppTokenVo) {
        accessToken = response.accessToken
        tokenType = "Bearer"
        // 从 JWT 解析过期时间
        if let exp = JWTHelper.expirationDate(from: response.accessToken) {
            expiresAt = exp
        } else {
            expiresAt = Date().addingTimeInterval(7200) // fallback 2h
        }
        let d = UserDefaults.standard
        d.set(accessToken, forKey: Key.token)
        d.set(tokenType, forKey: Key.type)
        d.set(expiresAt?.timeIntervalSince1970, forKey: Key.expires)
        d.synchronize()

        // 从 JWT 解析用户 ID，同步到设备数据库
        if let userId = JWTHelper.userId(from: response.accessToken) {
            DeviceDatabaseManager.shared.currentUserId = userId
            JLLogManager.logLevel(.INFO, content: "[TokenManager] Token saved, userId=\(userId)")
        }
        NotificationCenter.default.post(name: TokenManager.userDidChange, object: nil)
    }

    func refreshToken(_ response: AppTokenVo) {
        saveToken(response)
    }

    func clearToken() {
        accessToken = nil; tokenType = nil; expiresAt = nil
        let d = UserDefaults.standard
        d.removeObject(forKey: Key.token)
        d.removeObject(forKey: Key.type)
        d.removeObject(forKey: Key.expires)
        d.synchronize()

        // 清除设备数据库的用户关联
        DeviceDatabaseManager.shared.currentUserId = nil
        JLLogManager.logLevel(.INFO, content: "[TokenManager] Token cleared")
        NotificationCenter.default.post(name: TokenManager.userDidChange, object: nil)
    }

    func isTokenValid() -> Bool {
        guard let t = accessToken, !t.isEmpty else { return false }
        return true
    }

    private func loadFromStorage() {
        let d = UserDefaults.standard
        accessToken = d.string(forKey: Key.token)
        tokenType = d.string(forKey: Key.type)
        if let ts = d.object(forKey: Key.expires) as? TimeInterval { expiresAt = Date(timeIntervalSince1970: ts) }
    }
}
