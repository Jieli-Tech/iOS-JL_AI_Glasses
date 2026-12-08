//
//  LaunchScreenViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/3.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import UIKit
import RswiftResources
import SnapKit

class LaunchScreenViewController: BaseViewController {

    // MARK: - 子视图
    /// 背景图片
    private let bgImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.image = R.image.img_startpage()
        return imgv
    }()

    /// Logo 图标
    private let logoImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.image = R.image.about_img_88()
        return imgv
    }()

    /// 主标题
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        label.text = R.string.localizable.jieliSmartGlasses()
        return label
    }()

    /// 副标题
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .eHex("#000000", alpha: 0.4)
        label.textAlignment = .center
        label.text = R.string.localizable.smartLifeNewVision()
        return label
    }()

    // MARK: - 生命周期
    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        setupUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigateToMainViewController()
    }

    // MARK: - UI 设置
    private func setupUI() {
        // 先设置与背景图匹配的纯色背景，避免图片加载前的白屏
        view.backgroundColor = .white

        // 先添加背景图片，确保最先显示
        view.addSubview(bgImageView)
        bgImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        // 添加其他子视图
        view.addSubview(logoImageView)
        view.addSubview(titleLabel)
        view.addSubview(subtitleLabel)

        // Logo 图标
        logoImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(204)
            make.width.height.equalTo(88)
        }

        // 主标题
        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(logoImageView.snp.bottom).offset(17)
            make.left.right.equalToSuperview().inset(20)
        }

        // 副标题
        subtitleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(10)
        }
    }

    // MARK: - 导航到主界面
    private func navigateToMainViewController() {
        // 先校验登录态
        AuthValidator.shared.validate { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, let window = self.view.window else { return }

                switch result {
                case .valid, .refreshed:
                    JLLogManager.logLevel(.INFO, content: "[LaunchScreen] 登录态有效，进入主页")
                    // 配置蓝牙权限拒绝回调
                    (UIApplication.shared.delegate as? AppDelegate)?.setupBluetoothPermissionHandler()
                    let mainVC = MainViewController()
                    window.rootViewController = mainVC
                    // 登录态确认后，延迟启动自动连接（确保 MainViewController 初始化完成）
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        BleManager.shared.startAutoConnect()
                    }
                    UIView.transition(with: window,
                                      duration: 0.3,
                                      options: .transitionCrossDissolve,
                                      animations: nil,
                                      completion: nil)

                case .invalid:
                    JLLogManager.logLevel(.INFO, content: "[LaunchScreen] 未登录，跳转登录页")
                    let loginVC = LoginViewController()
                    let nav = NavViewController(rootViewController: loginVC)
                    window.rootViewController = nav
                    UIView.transition(with: window,
                                      duration: 0.3,
                                      options: .transitionCrossDissolve,
                                      animations: nil,
                                      completion: nil)
                }
            }
        }
    }
}
