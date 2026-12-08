//
//  AlbumAutoSaveManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 相册自动保存管理器（按用户隔离持久化）
final class AlbumAutoSaveManager {

    // MARK: - 单例
    static let shared = AlbumAutoSaveManager()

    private init() {}

    // MARK: - 属性

    /// 是否启用自动保存
    var isAutoSaveEnabled: Bool {
        get {
            return UserDefaults.standard.bool(forKey: storageKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: storageKey)
            UserDefaults.standard.synchronize()
            JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 自动保存已\(newValue ? "启用" : "关闭")")
        }
    }

    // MARK: - 私有

    /// 按用户隔离的存储 Key
    private var storageKey: String {
        let userId = currentUserId
        return "AlbumAutoSave_\(userId)"
    }

    private var currentUserId: Int64 {
        guard let token = TokenManager.shared.accessToken else { return 0 }
        return JWTHelper.userId(from: token) ?? 0
    }
}
