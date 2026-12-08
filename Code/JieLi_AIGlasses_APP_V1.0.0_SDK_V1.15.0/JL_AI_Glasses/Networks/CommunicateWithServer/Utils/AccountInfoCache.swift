//
//  AccountInfoCache.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 账号信息本地缓存
///
/// 持久化登录后返回的关键信息（如手机号），在退出登录后、token 失效后回到登录页时自动加载。
/// - 登录成功：缓存手机号
/// - Token 失效 → 回到 LoginVC：自动填入缓存手机号（不清除）
/// - 主动退出登录 / 注销：调用 `clear()` 清除所有缓存
final class AccountInfoCache {

    static let shared = AccountInfoCache()

    private enum Key {
        static let lastLoginMobile = "com.jieli.cache.lastLoginMobile"
        static let agreedMobiles = "com.jieli.cache.agreedMobiles"
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - 最后登录手机号

    /// 最后成功登录的手机号（持久化在 UserDefaults，App 卸载前一直保留）
    var lastLoginMobile: String? {
        get { defaults.string(forKey: Key.lastLoginMobile) }
        set {
            if let v = newValue, !v.isEmpty {
                defaults.set(v, forKey: Key.lastLoginMobile)
            } else {
                defaults.removeObject(forKey: Key.lastLoginMobile)
            }
        }
    }

    // MARK: - 隐私协议勾选（按手机号记录）

    /// 已勾选过协议的手机号集合
    private var agreedMobiles: Set<String> {
        get {
            let arr = defaults.stringArray(forKey: Key.agreedMobiles) ?? []
            return Set(arr)
        }
        set {
            defaults.set(Array(newValue), forKey: Key.agreedMobiles)
        }
    }

    /// 查询某手机号是否已勾选过协议
    func hasAgreedPolicy(for mobile: String) -> Bool {
        agreedMobiles.contains(mobile)
    }

    /// 记录某手机号已勾选协议（登录成功后调用）
    func markAgreedPolicy(for mobile: String) {
        guard !mobile.isEmpty else { return }
        var set = agreedMobiles
        set.insert(mobile)
        agreedMobiles = set
    }

    // MARK: - 清除

    /// 清除所有缓存数据（主动退出登录 / 注销账号时调用）
    func clear() {
        let keys = [Key.lastLoginMobile, Key.agreedMobiles]
        keys.forEach { defaults.removeObject(forKey: $0) }
        defaults.synchronize()
    }
}
