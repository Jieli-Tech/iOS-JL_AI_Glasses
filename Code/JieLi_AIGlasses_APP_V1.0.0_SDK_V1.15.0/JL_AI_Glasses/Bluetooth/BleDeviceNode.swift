//
//  BleDeviceNode.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper

/// 设备连接节点
/// 封装单个设备的连接管理和通信，每个设备持有独立的 JL_Assist 实例
class BleDeviceNode {

    /// 设备实体
    var entity: JL_EntityM

    /// 独立的 AssistManager 实例（非单例）
    let assistManager: JL_Assist

    /// 当前连接状态
    var connectionState: JL_EntityM_Status = .null

    /// 设备初始化是否完成（已获取设备信息）
    var isReady: Bool = false

    /// RSSI 信号强度（用于自动连接时排序，值越大信号越强）
    var rssi: Int = -100

    /// 设备信息（从 assistManager 获取）
    var deviceModel: JLModel_Device? {
        return assistManager.mCmdManager.getDeviceModel()
    }

    /// 设备电量（0-9）
    var battery: UInt {
        return deviceModel?.battery ?? 0
    }

    /// 设备 UUID
    var uuid: String {
        return entity.mUUID
    }

    /// 设备显示名称
    var displayName: String {
        return entity.mPeripheral?.name ?? entity.mItem
    }

    /// 设备级 AI 对话实例：连接就绪后创建并监听设备进入请求，断开/切换时回收
    private(set) var chatManager: ChatManager?

    // MARK: - AI 对话实例

    /// 启动 AI 对话实例（设备连接就绪后调用）
    func startAIChatSession() {
        guard chatManager == nil else {
            JLLogManager.logLevel(.DEBUG, content: "[BleDeviceNode] AI 对话实例已存在，跳过启动 uuid=\(uuid)")
            return
        }
        let instance = ChatManager()
        instance.bind(manager: assistManager.mCmdManager)
        instance.start(mode: .device)
        chatManager = instance
        JLLogManager.logLevel(.DEBUG, content: "[BleDeviceNode] AI 对话实例已启动 uuid=\(uuid)")
    }

    /// 回收 AI 对话实例（断开/切换设备时调用）
    func stopAIChatSession() {
        chatManager?.stop()
        chatManager = nil
        JLLogManager.logLevel(.DEBUG, content: "[BleDeviceNode] AI 对话实例已回收 uuid=\(uuid)")
    }

    // MARK: - 初始化

    init(entity: JL_EntityM) {
        self.entity = entity
        self.assistManager = JL_Assist()
        self.assistManager.mAuthEnable = true
    }
}
