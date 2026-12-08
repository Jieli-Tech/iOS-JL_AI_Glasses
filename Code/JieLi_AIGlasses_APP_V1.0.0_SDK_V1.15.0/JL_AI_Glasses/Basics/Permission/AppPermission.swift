//
//  AppPermission.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 应用使用的系统隐私权限
enum AppPermission {
    /// 相机
    case camera
    /// 麦克风
    case microphone
    /// 相册读取/选择
    case photoLibrary
    /// 仅保存到相册
    case photoLibraryAdd
    /// 系统提醒事项
    case reminders
    /// 蓝牙
    case bluetooth
}

/// 权限状态
enum PermissionStatus {
    /// 已授权
    case authorized
    /// 受限可用（相册「部分照片」、提醒事项「仅写入」）
    case limited
    /// 用户已拒绝
    case denied
    /// 系统限制，用户无法自行修改
    case restricted
    /// 尚未询问
    case notDetermined

    /// 当前状态是否足以使用对应功能
    var isUsable: Bool {
        return self == .authorized || self == .limited
    }
}
