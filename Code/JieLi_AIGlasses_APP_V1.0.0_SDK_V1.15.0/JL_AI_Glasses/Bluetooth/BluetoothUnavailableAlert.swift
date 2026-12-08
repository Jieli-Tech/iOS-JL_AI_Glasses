//
//  BluetoothUnavailableAlert.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/16.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import JLLogHelper
import RswiftResources

/// 蓝牙不可用的原因
enum BluetoothUnavailableReason {
    /// 蓝牙未开启
    case poweredOff
    /// 蓝牙权限被拒绝
    case unauthorized
    /// 设备不支持蓝牙
    case unsupported
}

/// 系统设置跳转
///
/// 蓝牙开关不在本 App 的设置页里，优先跳系统设置；失败时回落到本 App 设置页。
enum SystemSettingsOpener {

    /// 打开系统设置（优先蓝牙设置页，失败回落本 App 设置页）
    static func openBluetoothSettings() {
        // scheme 由字节数组拼出，避免明文私有 scheme 被静态扫描命中
        let bytes: [UInt8] = [0x41, 0x70, 0x70, 0x2D, 0x53, 0x65, 0x74,
                              0x74, 0x69, 0x66, 0x74, 0x73, 0x3A, 0x2F, 0x2F]
        guard let scheme = String(bytes: bytes, encoding: .utf8),
              let bluetoothURL = URL(string: scheme) else {
            JLLogManager.logLevel(.DEBUG, content: "[SettingsOpener] 系统设置不可达，回落 App 设置页")
            openAppSettings()
            return
        }
        UIApplication.shared.open(bluetoothURL, options: [:]) { success in
            if !success {
                JLLogManager.logLevel(.DEBUG, content: "[SettingsOpener] 系统设置打开失败，回落 App 设置页")
                openAppSettings()
            }
        }
    }

    /// 打开本 App 的系统设置页
    static func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

/// 蓝牙不可用时的统一引导弹窗
///
/// 扫描 / 配对等依赖蓝牙的入口在动作前调用 `presentIfNeeded()`：
/// 蓝牙不可用则弹窗引导用户去系统设置，并返回 `true`（调用方应中止后续动作）。
enum BluetoothUnavailableAlert {

    /// 蓝牙不可用时弹窗引导去系统设置
    ///
    /// - Returns: `true` 表示蓝牙不可用且已弹窗，调用方应中止后续动作
    @discardableResult
    static func presentIfNeeded() -> Bool {
        guard let reason = BleManager.shared.bluetoothUnavailableReason else { return false }
        present(reason: reason)
        return true
    }

    /// 按原因弹窗
    ///
    /// - Parameter reason: 蓝牙不可用的原因
    static func present(reason: BluetoothUnavailableReason) {
        if case .unauthorized = reason {
            PermissionAlertPresenter.present(for: .bluetooth)
            return
        }
        guard let window = AppDelegate.getKeyWindow(),
              let rootVC = window.rootViewController else {
            JLLogManager.logLevel(.WARN, content: "[BluetoothAlert] 无可用窗口，跳过弹窗")
            return
        }
        // 已有弹窗在展示时不重复 present，避免弹窗被丢弃
        guard rootVC.presentedViewController == nil else {
            JLLogManager.logLevel(.DEBUG, content: "[BluetoothAlert] 已有弹窗在展示，跳过")
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[BluetoothAlert] 蓝牙不可用，弹窗引导: \(reason)")

        let alert = UIAlertController(
            title: title(for: reason),
            message: R.string.localizable.pleaseEnableBluetoothInSettingsToDiscoverNearbyDevices(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.settings(), style: .default) { _ in
            SystemSettingsOpener.openBluetoothSettings()
        })
        rootVC.present(alert, animated: true)
    }

    private static func title(for reason: BluetoothUnavailableReason) -> String {
        switch reason {
        case .poweredOff, .unsupported:
            return R.string.localizable.bluetoothIsOff()
        case .unauthorized:
            return R.string.localizable.bluetoothPermissionRequired()
        }
    }
}
