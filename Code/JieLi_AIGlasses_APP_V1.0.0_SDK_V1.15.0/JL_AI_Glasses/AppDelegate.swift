//
//  AppDelegate.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//

import JLLogHelper
import UIKit
import CoreBluetooth
import RswiftResources

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    /// Scene 创建后同步的旧窗口指针，仅作为统一窗口 Helper 的最后回退，
    /// 新增代码请使用 `UIWindowHelper.currentWindow`
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        setupLogger()

        // 预热网络，触发 iOS 网络权限弹窗
        warmUpNetwork()

        return true
    }

    /// 日志多文件轮转：每次启动新建带时间戳的日志文件，最多保留 20 份，
    /// 超出自动删除最旧的，避免单文件模式反复覆盖导致历史日志丢失
    private func setupLogger() {
        JLLogManager.setMaxLogFileCount(20)
        JLLogManager.logLevel(.INFO, content: "[Logger] 多日志轮转已启用，当前日志文件: \(JLLogManager.currentLogFilePath())")
    }
    
    /// 网络预热：向 baseURL 发一个轻量 HEAD 请求，触发 iOS 首次网络访问权限弹窗
    private func warmUpNetwork() {
        guard let url = URL(string: APIConfiguration.baseURL) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 5
        URLSession.shared.dataTask(with: request).resume()
    }

    /// 配置蓝牙权限拒绝回调（供 BleManager 使用，在 BleManager.shared init 时调用）
    func setupBluetoothPermissionHandler() {
        BleManager.shared.onBluetoothPermissionDenied = { [weak self] in
            self?.showBluetoothPermissionAlert()
        }
    }

    /// 蓝牙权限被拒绝时显示引导弹窗
    private func showBluetoothPermissionAlert() {
        BluetoothUnavailableAlert.present(reason: .unauthorized)
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }

    // TODO(iOS27): iOS 27 已弃用 UIApplicationDelegate 版本，由
    // SceneDelegate.supportedInterfaceOrientations(for:) 接管；此处保留给低版本系统回退
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIWindowHelper.supportedInterfaceOrientations(for: window)
    }

    /// 获取当前 Key Window
    /// - Note: 统一转发到 `UIWindowHelper`，新增代码请直接使用 Helper
    static func getKeyWindow() -> UIWindow? {
        UIWindowHelper.currentWindow
    }

}

