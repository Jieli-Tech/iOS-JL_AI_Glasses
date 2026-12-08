//
//  DeviceFileModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit

/// 设备文件浏览配置，集中管理，便于后续调整
enum AIRecordDeviceFileConfig {
    /// 录音存储卡浏览根目录（产品语义，用于日志/提示）
    static let browseRootPath = "/"

    /// 映射到 JL_FileManager 浏览所需的根目录名称
    static let browseRootFolderName = "Root"

    /// 根目录簇号
    static let browseRootCluster: UInt32 = 0

    /// 单次请求条数，SDK 头文件明确建议 < 20，取 8
    static let browseBatchSize: UInt8 = 8

    /// 仅处理的扩展名（协议中录音文件为 .ops，即 OPUS 编码；同时兼容 .OPUS）
    static let allowedExtensions: Set<String> = ["OPS", "OPUS"]

    /// 目录浏览失败最大重试次数
    static let browseMaxRetries = 3

    /// 单次目录请求等待超时（秒）：超时按失败重试，避免浏览卡死导致 HUD 常驻
    static let browseRequestTimeout: TimeInterval = 6

    /// 下载失败最大重试次数
    static let downloadMaxRetries = 2

    /// 杰理无头 OPUS 解码输出 PCM 采样率等参数沿用 JLAudioUnitKit 默认配置
    /// JLOpusFormat.defaultFormats()：16k / 单声道 / 20ms
    static let useDefaultOpusDecodeConfig = true

    /// 录音文件所在存储卡：优先访问 SD1；SD1 不可用时回退 FLASH 卡
    static let primaryBrowseCardType: JL_CardType = .SD_1
    static let fallbackBrowseCardType: JL_CardType = .FLASH

    /// 录音目录（相对卡根目录）：SD1 句柄下的 /JL_REC
    static let recordingPathComponents: [String] = ["JL_REC"]
}

/// 设备文件浏览状态
enum DeviceFileBrowseState {
    case idle
    case browsing(receivedCount: Int)
    case finished(files: [DeviceAudioFile])
    case failed(DeviceFileBrowseError)
}

/// 设备文件浏览错误
enum DeviceFileBrowseError: Error, LocalizedError {
    case deviceUnavailable
    case cardUnavailable
    case browseFailed(String)
    case invalidRootModel

    var errorDescription: String? {
        switch self {
        case .deviceUnavailable:
            return "设备未连接"
        case .cardUnavailable:
            return "设备存储卡不可用"
        case .browseFailed(let reason):
            return reason
        case .invalidRootModel:
            return "无法获取存储卡句柄"
        }
    }
}

/// 单文件下载进度
struct DeviceDownloadProgress {
    let completedCount: Int
    let totalCount: Int
    let currentFileName: String
    let currentFileProgress: Float
    let overallProgress: Float
}

/// 浏览获取到的设备端 OPUS 文件
struct DeviceAudioFile {
    let deviceUUID: String
    let userId: Int64
    let fileName: String
    let fileClus: UInt32
    let fileIndex: UInt16
    let cardType: JL_CardType
    let fileHandle: String
    let folderName: String
    let pathData: Data?
}
