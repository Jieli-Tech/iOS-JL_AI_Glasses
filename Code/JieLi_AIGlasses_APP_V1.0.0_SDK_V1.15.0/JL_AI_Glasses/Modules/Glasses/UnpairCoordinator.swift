//
//  UnpairCoordinator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/16.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import UIKit
import JLLogHelper
import JL_BLEKit

/// 解除配对 / 恢复出厂后的统一收尾流程
///
/// 负责：抑制系统回连 → 断开连接 → 删除数据库记录 → 多采样判定系统层是否仍持有设备
/// → 返回眼镜主页并强制刷新 → 必要时提示用户去系统设置忽略设备。
///
/// 三个入口共用：设置页「解除配对」、设备下拉「解除绑定」、恢复出厂设置。
final class UnpairCoordinator {

    static let shared = UnpairCoordinator()

    /// 系统层持有状态的采样时间点（秒）
    ///
    /// `cancelPeripheralConnection` 是异步的，单点采样会漏（时早时晚），
    /// 故取多个时间点，任一次命中即判定「系统层仍持有」并提前结束。
    private let checkDelays: [TimeInterval] = [0.5, 1.5, 3.0]

    /// 等导航动画完成后再弹提示
    private let tipDelay: TimeInterval = 0.35

    private var checkWorkItems: [DispatchWorkItem] = []
    private var didShowTips = false

    private init() { }

    // MARK: - 对外入口

    /// 执行解除配对
    ///
    /// - Parameters:
    ///   - devices: 需要断开的已连接设备（可为空：仅清理记录）
    ///   - deletingAll: true = 清空整个设备库；false = 仅删除 `devices` 与 `extraUUIDs`
    ///   - extraUUIDs: 额外的待删除 / 待检查 UUID（如 App 无节点但库中有记录的设备）
    ///   - navigationController: 用于返回眼镜主页
    func perform(devices: [JL_EntityM],
                 deletingAll: Bool,
                 extraUUIDs: [String] = [],
                 navigationController: UINavigationController?) {

        // 1. 采集待检查 UUID —— 必须在删库之前，且要并入库中历史
        //    （解除配对入口只看数据库，设备可能只被系统持有而 App 并无节点）
        var checkUUIDs = Set(devices.map { $0.mUUID })
        checkUUIDs.formUnion(extraUUIDs)
        if deletingAll {
            checkUUIDs.formUnion(DeviceDatabaseManager.shared.queryAll().map { $0.mUUID })
        }
        JLLogManager.logLevel(.DEBUG, content: "[Unpair] 待检查设备 \(checkUUIDs.count) 台")

        // 2. 先抑制系统回连，堵住「断开 → 删库」之间的竞态窗口
        for uuid in checkUUIDs {
            BleManager.shared.suppressSystemReconnect(uuid: uuid)
        }

        // 3. 断开连接
        for device in devices {
            BleManager.shared.disconnect(device)
            JLLogManager.logLevel(.DEBUG, content: "[Unpair] 已断开: \(device.mItem)")
        }

        // 4. 删除数据库记录
        if deletingAll {
            DeviceDatabaseManager.shared.deleteAll()
            JLLogManager.logLevel(.DEBUG, content: "[Unpair] 数据库已清空")
        } else {
            for uuid in checkUUIDs {
                DeviceDatabaseManager.shared.delete(uuid: uuid)
            }
            JLLogManager.logLevel(.DEBUG, content: "[Unpair] 已删除数据库记录 \(checkUUIDs.count) 条")
        }

        // 5. 返回眼镜主页并强制刷新
        popToGlassesHome(navigationController)

        // 6. 多采样判定系统层是否仍持有设备
        startHoldingCheck(targets: Array(checkUUIDs))
    }

    /// 仅登记系统回连抑制（用于「删除未连接设备」这类不弹提示的场景）
    ///
    /// - Parameter uuid: 设备 UUID
    func suppressOnly(uuid: String) {
        BleManager.shared.suppressSystemReconnect(uuid: uuid)
    }

    // MARK: - 返回主页

    private func popToGlassesHome(_ navigationController: UINavigationController?) {
        guard let navVC = navigationController else { return }
        navVC.popToRootViewController(animated: true)
        if let glassesVC = navVC.viewControllers.first as? GlassesViewController {
            glassesVC.refreshAfterUnpair()
        }
    }

    // MARK: - 系统层持有判定

    private func startHoldingCheck(targets: [String]) {
        cancelHoldingCheck()
        didShowTips = false

        for delay in checkDelays {
            let item = DispatchWorkItem { [weak self] in
                guard let self = self, !self.didShowTips else { return }
                let held = self.systemHeldUUIDs(matching: targets)
                JLLogManager.logLevel(.DEBUG, content: "[Unpair] 采样(\(delay)s): 系统层仍持有 \(held)")
                guard !held.isEmpty else { return }
                self.didShowTips = true
                self.cancelHoldingCheck()
                self.showIgnoreTips()
            }
            checkWorkItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func cancelHoldingCheck() {
        checkWorkItems.forEach { $0.cancel() }
        checkWorkItems.removeAll()
    }

    /// 系统层仍持有的目标设备
    ///
    /// 待检查集合为空时，以「系统层是否仍持有任意本工程设备」兜底，
    /// 避免因 App 侧没有任何记录而漏判。
    private func systemHeldUUIDs(matching targets: [String]) -> [String] {
        let held = BleManager.shared.systemHeldDeviceUUIDs()
        guard !targets.isEmpty else { return held }
        return targets.filter { held.contains($0) }
    }

    // MARK: - 提示

    private func showIgnoreTips() {
        let delay = tipDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let tipsView = GlassesUnpairTipsView()
            tipsView.onGoToSettings = {
                JLLogManager.logLevel(.DEBUG, content: "[Unpair] 用户前往系统设置忽略设备")
            }
            tipsView.onDismiss = {
                JLLogManager.logLevel(.DEBUG, content: "[Unpair] 用户关闭忽略设备提示")
            }
            tipsView.show()
        }
    }
}
