//
//  JWTStorage.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// JWT Token 本地持久化存储
final class JWTStorage {

    static let shared = JWTStorage()

    private enum Key {
        static let accessToken = "com.jieli.jwt.accessToken"
        static let refreshToken = "com.jieli.jwt.refreshToken"
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Access Token

    var accessToken: String? {
        get { defaults.string(forKey: Key.accessToken) }
        set { defaults.set(newValue, forKey: Key.accessToken) }
    }

    // MARK: - Refresh Token

    var refreshToken: String? {
        get { defaults.string(forKey: Key.refreshToken) }
        set { defaults.set(newValue, forKey: Key.refreshToken) }
    }

    // MARK: - Convenience

    var hasToken: Bool {
        accessToken != nil
    }

    func save(accessToken: String, refreshToken: String? = nil) {
        self.accessToken = accessToken
        if let rt = refreshToken {
            self.refreshToken = rt
        }
    }

    func clear() {
        accessToken = nil
        refreshToken = nil
    }
}
