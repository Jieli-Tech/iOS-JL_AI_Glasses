//
//  SceneDelegate.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//

import JLLogHelper
import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        let launchVC = LaunchScreenViewController()
        window.rootViewController = launchVC
        self.window = window
        // 过渡期兼容：同步给 AppDelegate.window，仅作统一 Helper 的最后回退
        (UIApplication.shared.delegate as? AppDelegate)?.window = window
        window.makeKeyAndVisible()

        if #available(iOS 27.1, *) {
            let edge = window.traitCollection.verticalBarEdge
            JLLogManager.logLevel(.DEBUG, content: "[SceneDelegate] scene 就绪，bounds=\(window.bounds)，verticalBarEdge=\(edge.rawValue)")
        }
    }

    /// iOS 27 起由 Scene 代理决定方向，替代已弃用的 UIApplicationDelegate 版本
    @available(iOS 27.0, *)
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        let mask = UIWindowHelper.supportedInterfaceOrientations(for: windowScene.keyWindow)
        JLLogManager.logLevel(.DEBUG, content: "[SceneDelegate] supportedInterfaceOrientations: \(mask.rawValue)")
        return mask
    }

    // TODO(iOS27): 该签名不在 UIWindowSceneDelegate 协议中，方向已由上方 iOS 27 API 接管；确认无外部依赖后可删除
    func windowScene(_ windowScene: UIWindowScene, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        let mask = UIWindowHelper.supportedInterfaceOrientations(for: window ?? windowScene.keyWindow)
        JLLogManager.logLevel(.DEBUG, content: "[SceneDelegate] supportedInterfaceOrientationsFor: \(mask.rawValue)")
        return mask
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Called when the scene has moved from an inactive state to an active state.
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // Called as the scene transitions from the background to the foreground.
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Called as the scene transitions from the foreground to the background.
    }
}
