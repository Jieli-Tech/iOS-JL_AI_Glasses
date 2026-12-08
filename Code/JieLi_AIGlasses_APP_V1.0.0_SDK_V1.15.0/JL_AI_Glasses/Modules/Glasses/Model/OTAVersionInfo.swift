//
//  OTAVersionInfo.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// OTA 版本信息 Model
struct OTAVersionInfo {
    /// 当前版本号
    let currentVersion: String
    /// 最新版本号
    let latestVersion: String
    /// 更新包大小
    let updateSize: String
    /// 更新内容描述
    let changelog: String
}
