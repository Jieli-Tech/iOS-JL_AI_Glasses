//
//  BaseViewController.swift
//  IPCLink
//
//  Created by EzioChan on 2023/4/10.
//  Copyright © 2023 Zhuhai Jieli Technology Co.,Ltd. All rights reserved.
//

import JLLogHelper
import RswiftResources
import RxSwift
import UIKit
import SnapKit
import JL_BLEKit

class BaseViewController: UIViewController {
    open var navigationView = NaviView()
    open var disposeBag = DisposeBag()
    open var canNotPushBack: Bool = false
    open var bgColor = UIColor.eHex("#F4F8FB")
    static let BLE_STATUS_LISTENER = "BLE_STATUS_LISTENER"

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(navigationView)
        view.backgroundColor = bgColor
        navigationView.snp.makeConstraints { make in
            // 自绘导航栏需覆盖状态栏区域：顶部贴 view 顶边，
            // 底部 = 安全区顶部 + 44，高度随安全区自动变化
            make.top.equalTo(view.snp.top)
            make.left.right.equalTo(view).inset(0)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.top).offset(44)
        }
        // TODO(iOS27): 自绘导航栏不会被垂直条机制识别；待真机确认 Duo 形态下是否需要 ReservedRegion 避让

        setupNavigationBackButton()
        setupDeviceDisconnectObserver()
        initData()
        initUI()
    }

    /// 设置导航栏返回按钮
    private func setupNavigationBackButton() {
        // 如果不是根视图控制器，显示返回按钮
        if navigationController?.viewControllers.first != self {
            navigationView.leftBtn.isHidden = false
            navigationView.leftBtn.setImage(R.image.nav_icon_back(), for: .normal)
            navigationView.leftBtn.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)
        } else {
            navigationView.leftBtn.isHidden = true
        }
    }

    @objc private func backButtonTapped() {
        navigationController?.popViewController(animated: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground(_:)),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(didBecomeActive(_:)),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground(_:)),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground(_:)),
            name: UIApplication.willTerminateNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground(_:)),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
//        listenDisconnect(true)
        NotificationCenter.default.addObserver(self, selector: #selector(handleListenDisconnect(_:)), name: NSNotification.Name(BaseViewController.BLE_STATUS_LISTENER), object: nil)
    }
   

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self, name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        if canNotPushBack {
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if canNotPushBack {
            navigationController?.interactivePopGestureRecognizer?.isEnabled = false
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    /// 子类可覆盖此方法返回支持的方向，默认仅支持竖屏
    open var supportedOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        let mask = supportedOrientations
        return mask
    }

    override var shouldAutorotate: Bool {
        return false
    }

    /// 父类统一监听设备断开事件，断开后回到主页
    private func setupDeviceDisconnectObserver() {
        BleManager.shared.connectionStateObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] event in
                // 蓝牙被关闭时 iOS 不会回调断开，视同断开处理
                let isDisconnected = event.status == .disconnectOk || event.status == .bleOFF
                guard isDisconnected, BleManager.shared.connectedDevices.isEmpty else { return }
                self?.handleActiveDeviceDisconnected()
            })
            .disposed(by: disposeBag)
    }

    /// 防止多个 VC 同时处理断开事件的重入标志
    private static var isHandlingDisconnect = false

    private func handleActiveDeviceDisconnected() {
        // 只有主页模式（root 为 MainViewController）才需要返回主页
        guard let window = AppDelegate.getKeyWindow(),
              let tabBarVC = window.rootViewController as? MainViewController else {
            return
        }

        // 防止重入：多个 VC 同时收到事件时只处理一次
        guard !BaseViewController.isHandlingDisconnect else { return }
        BaseViewController.isHandlingDisconnect = true

        JLLogManager.logLevel(.DEBUG, content: "设备断开连接，自动返回主页")

        if tabBarVC.presentedViewController != nil {
            tabBarVC.dismiss(animated: false) {
                BaseViewController.resetToMain(tabBarVC)
            }
        } else {
            BaseViewController.resetToMain(tabBarVC)
        }
    }

    /// 关闭模态页并重置各 Tab 导航栈，回到眼镜 Tab 首页
    private static func resetToMain(_ tabBarVC: MainViewController) {
        tabBarVC.selectedIndex = 0
        tabBarVC.viewControllers?.forEach { nav in
            (nav as? UINavigationController)?.popToRootViewController(animated: false)
        }
        BaseViewController.isHandlingDisconnect = false
    }

    func initUI() {}

    func initData() {}

    @objc func didBecomeActive(_: Notification) {}

    @objc func willEnterForeground(_: Notification) {}
    
    static func listenDisconnect(_ status: Bool) {
        NotificationCenter.default.post(name: NSNotification.Name(BaseViewController.BLE_STATUS_LISTENER), object: status)
    }
    
    @objc private func handleListenDisconnect(_ note: Notification) {
        _ = note.object as? Bool
    }
    
//    private func listenDisconnect(_ status: Bool) {
//        if status {
//            NotificationCenter.default.addObserver(self, selector: #selector(disconnectStatusChange(_:)), name: NSNotification.Name(kJL_BLE_M_ENTITY_DISCONNECTED), object: nil)
//        } else {
//            NotificationCenter.default.removeObserver(self, name: NSNotification.Name(kJL_BLE_M_ENTITY_DISCONNECTED), object: nil)
//        }
//    }
}

final class DeviceOrientation {
    static let shared: DeviceOrientation = .init()

    // MARK: - Private methods

    private var windowScene: UIWindowScene? {
        return UIWindowHelper.currentWindowScene
    }

    // MARK: - Public methods

    func set(orientation: UIInterfaceOrientationMask) {
        if #available(iOS 16.0, *) {
            guard let windowScene = windowScene else {
                return
            }
            let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: orientation)
            windowScene.requestGeometryUpdate(preferences) { error in
            }
        } else {
            UIDevice.current.setValue(orientation.toUIInterfaceOrientation.rawValue, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    // MARK: - Properties

    var isLandscape: Bool {
        if #available(iOS 26.0, *) {
            return windowScene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false
        }
        if #available(iOS 16.0, *) {
            return windowScene?.interfaceOrientation.isLandscape ?? false
        }
        return UIDevice.current.orientation.isLandscape
    }

    var isPortrait: Bool {
        if #available(iOS 26.0, *) {
            return windowScene?.effectiveGeometry.interfaceOrientation.isPortrait ?? false
        }
        if #available(iOS 16.0, *) {
            return windowScene?.interfaceOrientation.isPortrait ?? false
        }
        return UIDevice.current.orientation.isPortrait
    }

    var isFlat: Bool {
        if #available(iOS 16.0, *) {
            return false
        }
        return UIDevice.current.orientation.isFlat
    }
}

extension UIInterfaceOrientationMask {
    var toUIInterfaceOrientation: UIInterfaceOrientation {
        switch self {
        case .portrait:
            return UIInterfaceOrientation.portrait
        case .portraitUpsideDown:
            return UIInterfaceOrientation.portraitUpsideDown
        case .landscapeRight:
            return UIInterfaceOrientation.landscapeRight
        case .landscapeLeft:
            return UIInterfaceOrientation.landscapeLeft
        default:
            return UIInterfaceOrientation.unknown
        }
    }
}
