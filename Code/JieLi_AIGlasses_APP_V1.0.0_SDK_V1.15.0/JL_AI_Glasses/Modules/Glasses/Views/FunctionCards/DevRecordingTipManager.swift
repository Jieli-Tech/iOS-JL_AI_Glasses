//
//  DevRecordingTipManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/22.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 录音提示持久化管理器
/// 按用户手机号记录"不再提示"状态，用于控制录音开始前是否展示提示页
final class DevRecordingTipManager {

    static let shared = DevRecordingTipManager()

    private enum Key {
        static let ignoredMobiles = "com.jieli.recording.tips.ignoredMobiles"
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - 已忽略的手机号集合

    /// 已勾选"不再提示"的手机号集合
    private var ignoredMobiles: Set<String> {
        get {
            let arr = defaults.stringArray(forKey: Key.ignoredMobiles) ?? []
            return Set(arr)
        }
        set {
            defaults.set(Array(newValue), forKey: Key.ignoredMobiles)
        }
    }

    // MARK: - 查询

    /// 查询当前手机号是否已忽略录音提示
    func hasIgnoredTips(for mobile: String?) -> Bool {
        guard let mobile = mobile, !mobile.isEmpty else { return false }
        return ignoredMobiles.contains(mobile)
    }

    // MARK: - 标记

    /// 标记当前手机号已忽略录音提示（勾选"不再提示"并确认后调用）
    func markIgnored(for mobile: String?) {
        guard let mobile = mobile, !mobile.isEmpty else { return }
        var set = ignoredMobiles
        set.insert(mobile)
        ignoredMobiles = set
    }

    // MARK: - 清除

    /// 清除所有忽略记录（退出登录 / 注销时调用）
    func clear() {
        defaults.removeObject(forKey: Key.ignoredMobiles)
        defaults.synchronize()
    }
}
