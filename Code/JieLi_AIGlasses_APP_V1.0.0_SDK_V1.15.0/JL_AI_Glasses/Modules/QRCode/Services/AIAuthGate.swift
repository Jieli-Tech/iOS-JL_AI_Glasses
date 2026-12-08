//
//  AIAuthGate.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import UIKit

/// 扫码认证成功通知（AIAuthScanViewModel 在凭证入库并应用后发出）
extension Notification.Name {
    static let aiAuthScanSucceeded = Notification.Name("aiAuthScanSucceeded")
}

/// AI 认证门禁：凭证缺失或过期时弹窗引导用户扫码，扫码通过后才放行进入目标页面。
///
/// 使用方式：
/// ```swift
/// AIAuthGate.requestAccess(from: self) { [weak self] in
///     self?.navigationController?.pushViewController(targetVC, animated: true)
/// }
/// ```
enum AIAuthGate {

    /// 校验本地认证凭证：有效直接放行；无效弹窗引导扫码，扫码成功后自动放行
    /// - Parameters:
    ///   - vc: 发起进入的页面（用于弹窗与推入扫码页）
    ///   - onAuthorized: 凭证可用（或扫码通过）后回调，回调时当前栈顶已回到 vc
    static func requestAccess(from vc: UIViewController, onAuthorized: @escaping () -> Void) {
        if TranslateKeyManager.shared.hasValidKey() {
            onAuthorized()
            return
        }
        presentGuideAlert(from: vc, onAuthorized: onAuthorized)
    }

    // MARK: - Private

    private static func presentGuideAlert(from vc: UIViewController, onAuthorized: @escaping () -> Void) {
        let alert = UIAlertController(
            title: R.string.localizable.aiAuthRequired(),
            message: R.string.localizable.yourAIAuthCredentialIsMissingOrExpiredScanTheQRCodeToActivate(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.goToScan(), style: .default) { _ in
            pushScanPage(from: vc, onAuthorized: onAuthorized)
        })
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        vc.present(alert, animated: true)
    }

    private static func pushScanPage(from vc: UIViewController, onAuthorized: @escaping () -> Void) {
        var observer: NSObjectProtocol?
        observer = NotificationCenter.default.addObserver(
            forName: .aiAuthScanSucceeded, object: nil, queue: .main
        ) { _ in
            if let observer = observer {
                NotificationCenter.default.removeObserver(observer)
            }
            // 等扫码页 pop 动画结束后再放行进入目标页；放行前二次确认凭证确实生效
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard TranslateKeyManager.shared.hasValidKey() else { return }
                onAuthorized()
            }
        }
        let scanVC = AIAuthScanViewController()
        scanVC.hidesBottomBarWhenPushed = true
        vc.navigationController?.pushViewController(scanVC, animated: true)
    }
}
