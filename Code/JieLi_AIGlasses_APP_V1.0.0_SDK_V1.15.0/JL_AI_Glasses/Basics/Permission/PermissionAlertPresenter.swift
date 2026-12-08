//
//  PermissionAlertPresenter.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import UIKit

/// 权限被拒绝/受限时的统一引导弹窗
enum PermissionAlertPresenter {

    private static weak var visibleAlert: UIAlertController?

    /// 展示权限引导弹窗
    /// - Parameters:
    ///   - permission: 缺失的权限
    ///   - presenter: 承接弹窗的控制器；传 nil 时自动取当前顶层控制器
    ///   - delay: 延迟秒数；系统权限弹窗刚关闭时用于等待转场
    static func present(for permission: AppPermission,
                        from presenter: UIViewController? = nil,
                        delay: TimeInterval = 0) {
        let show = {
            presentNow(for: permission, from: presenter, retryCount: 0)
        }
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: show)
            return
        }
        DispatchQueue.main.async(execute: show)
    }

    // MARK: - Private

    private static func presentNow(for permission: AppPermission,
                                   from presenter: UIViewController?,
                                   retryCount: Int) {
        guard visibleAlert == nil else {
            JLLogManager.logLevel(.DEBUG, content: "[PermissionAlert] 已有权限弹窗在展示，跳过: \(permission)")
            return
        }

        let base: UIViewController?
        if let presenter = presenter, presenter.viewIfLoaded?.window != nil {
            base = presenter
        } else {
            base = UIWindowHelper.topViewController
        }
        guard let root = base, root.viewIfLoaded?.window != nil else {
            JLLogManager.logLevel(.WARN, content: "[PermissionAlert] 无可用窗口，跳过弹窗: \(permission)")
            return
        }

        let top = topMostViewController(from: root)
        guard !(top is UIAlertController) else {
            // 当前页面正在收起 ActionSheet 等系统弹窗，稍后重试
            guard retryCount < 2 else {
                JLLogManager.logLevel(.DEBUG, content: "[PermissionAlert] 顶层弹窗未收起，放弃: \(permission)")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                presentNow(for: permission, from: presenter, retryCount: retryCount + 1)
            }
            return
        }

        let alert = UIAlertController(
            title: title(for: permission),
            message: message(for: permission),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel) { _ in
            visibleAlert = nil
        })
        alert.addAction(UIAlertAction(title: R.string.localizable.goToSettings(), style: .default) { _ in
            visibleAlert = nil
            openSettings()
        })
        visibleAlert = alert
        top.present(alert, animated: true)
        // present 失败时 weak 引用仍非 nil，延迟兜底复位，避免后续权限弹窗被永久阻塞
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if visibleAlert === alert, alert.presentingViewController == nil {
                visibleAlert = nil
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[PermissionAlert] 展示权限引导: \(permission)")
    }

    private static func topMostViewController(from base: UIViewController) -> UIViewController {
        var top = base
        while let presented = top.presentedViewController {
            top = presented
        }
        if let nav = top as? UINavigationController {
            top = nav.visibleViewController ?? nav
        }
        if let tab = top as? UITabBarController {
            top = tab.selectedViewController ?? tab
        }
        return top
    }

    private static func title(for permission: AppPermission) -> String {
        if permission == .bluetooth {
            return R.string.localizable.bluetoothPermissionRequired()
        }
        return R.string.localizable.permissionRequired(displayName(for: permission))
    }

    private static func message(for permission: AppPermission) -> String {
        if permission == .bluetooth {
            return R.string.localizable.pleaseEnableBluetoothInSettingsToDiscoverNearbyDevices()
        }
        if PermissionManager.shared.status(for: permission) == .restricted {
            return R.string.localizable.thisPermissionIsRestrictedPleaseContactYourDeviceAdministrator()
        }
        return R.string.localizable.pleaseAllowAccessToInSettingsToUseThisFeature(displayName(for: permission))
    }

    private static func displayName(for permission: AppPermission) -> String {
        switch permission {
        case .camera:
            return R.string.localizable.camera()
        case .microphone:
            return R.string.localizable.microphone()
        case .photoLibrary, .photoLibraryAdd:
            return R.string.localizable.album()
        case .reminders:
            return R.string.localizable.reminders()
        case .bluetooth:
            return R.string.localizable.bluetooth()
        }
    }

    private static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}
