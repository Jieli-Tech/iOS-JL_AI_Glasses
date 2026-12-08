//
//  UIWindowHelper.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/19.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit

/// 全局窗口 / Scene / 安全区域统一入口
///
/// iOS 26 起可调整窗口（iPhone Mirroring、iPad 多窗口、iPhone Duo）使
/// 物理屏幕尺寸不再等于窗口尺寸。新增代码必须经由本入口获取窗口信息，
/// 禁止直读 `UIApplication.shared.windows`、`keyWindow`、`delegate.window`。
enum UIWindowHelper {

    // MARK: - Scene / Window

    /// 当前前台活跃的 window：优先 active 场景的 keyWindow，
    /// 其次 active 场景的第一个可见 window，最后回退到 AppDelegate.window
    static var currentWindow: UIWindow? {
        if let scene = activeWindowScene {
            if let key = scene.keyWindow {
                return key
            }
            if let visible = scene.windows.first(where: { !$0.isHidden }) {
                return visible
            }
        }
        return (UIApplication.shared.delegate as? AppDelegate)?.window
    }

    /// 当前前台活跃的 windowScene
    static var currentWindowScene: UIWindowScene? {
        activeWindowScene
    }

    /// 当前窗口 bounds（禁止使用物理屏幕尺寸）
    static var windowBounds: CGRect {
        currentWindow?.bounds ?? .zero
    }

    /// 屏幕缩放：优先取当前窗口所在场景，避免依赖物理屏幕
    static var screenScale: CGFloat {
        if let scale = activeWindowScene?.screen.scale, scale > 0 {
            return scale
        }
        if #available(iOS 17.0, *) {
            let scale = UITraitCollection.current.displayScale
            if scale > 0 {
                return scale
            }
        }
        // TODO(iOS27): 无窗口上下文时的最后回退，新增代码不得直接依赖物理屏幕
        return UIScreen.main.scale
    }

    /// 当前窗口安全区域
    static var safeAreaInsets: UIEdgeInsets {
        currentWindow?.safeAreaInsets ?? .zero
    }

    /// 当前窗口的顶层视图控制器（穿透导航栈与模态）
    static var topViewController: UIViewController? {
        topViewController(from: currentWindow?.rootViewController)
    }

    /// 从指定根控制器向上查找顶层视图控制器
    static func topViewController(from base: UIViewController?) -> UIViewController? {
        var top = base
        while let presented = top?.presentedViewController {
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

    /// 当前窗口支持的屏幕方向（Scene / App 代理共用）
    static func supportedInterfaceOrientations(for window: UIWindow?) -> UIInterfaceOrientationMask {
        topViewController(from: (window ?? currentWindow)?.rootViewController)?
            .supportedInterfaceOrientations ?? .portrait
    }

    // MARK: - 垂直条（iPhone Duo / iOS 27.1+）

    /// 系统当前是否呈现垂直条
    static var isVerticalBarPresent: Bool {
        guard #available(iOS 27.1, *) else { return false }
        return currentWindow?.traitCollection.verticalBarEdge != .unspecified
    }

    /// 垂直条所在边缘；nil 表示当前无垂直条
    @available(iOS 27.1, *)
    static var verticalBarEdge: UIVerticalBarEdge? {
        guard let edge = currentWindow?.traitCollection.verticalBarEdge, edge != .unspecified else {
            return nil
        }
        return edge
    }

    /// 指定视图坐标空间中被系统占用的区域（自绘栏动态避让用）
    @available(iOS 27.1, *)
    static func occlusionRegions(in view: UIView) -> [CGRect] {
        view.reservedRegions(kind: .occlusion).filter { $0.isActive }.map { $0.frame }
    }

    // MARK: - Private

    private static var activeWindowScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }) {
            return active
        }
        if let inactive = scenes.first(where: { $0.activationState == .foregroundInactive }) {
            return inactive
        }
        return scenes.first
    }
}

// MARK: - 垂直条避让

extension UIView {

    /// 当前视图需要避让的系统预留区域（垂直条 / 状态栏 / 摄像头）
    ///
    /// 返回值已换算到本视图坐标空间；无垂直条或低版本系统返回 `.zero`。
    /// 自绘顶栏、角落按钮等非系统容器管理的控件应在 `layoutSubviews` 中调用。
    func jl_verticalBarAvoidanceInsets() -> UIEdgeInsets {
        guard #available(iOS 27.1, *) else { return .zero }
        let host = window ?? self
        var insets = UIEdgeInsets.zero
        for region in host.reservedRegions(kind: .occlusion) where region.isActive && !region.frame.isEmpty {
            let frame = convert(region.frame, from: host)
            guard frame.intersects(bounds), frame.width < bounds.width * 0.5 else { continue }
            if frame.midX >= bounds.midX {
                insets.right = max(insets.right, bounds.maxX - frame.minX)
            } else {
                insets.left = max(insets.left, frame.maxX)
            }
        }
        return insets
    }
}
