//
//  RestoreFactoryProgressView.swift
import RswiftResources
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// 恢复出厂设置进度弹窗 (Toast 风格)
class RestoreFactoryProgressView: BaseView {

    var onDismiss: (() -> Void)?

    // MARK: - UI 组件

    private let bgView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.8)
        view.layer.cornerRadius = 4
        view.layer.masksToBounds = true
        return view
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .white)
        indicator.hidesWhenStopped = false
        return indicator
    }()

    private let statusLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.restoring()
        lab.textColor = .eHex("#FFFFFF")
        lab.font = UIFont(name: "PingFangSC-Regular", size: 16)
            ?? UIFont.systemFont(ofSize: 16)
        lab.textAlignment = .center
        return lab
    }()

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        setupUI()
    }

    private func setupUI() {
        addSubview(bgView)
        addSubview(containerView)
        containerView.addSubview(activityIndicator)
        containerView.addSubview(statusLabel)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.greaterThanOrEqualTo(93)
        }

        activityIndicator.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(24)
        }

        statusLabel.snp.makeConstraints { make in
            make.top.equalTo(activityIndicator.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-16)
        }
    }

    // MARK: - 显示/隐藏

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        window.addSubview(self)
        snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        alpha = 0
        UIView.animate(withDuration: 0.25) {
            self.alpha = 1
            self.activityIndicator.startAnimating()
        }
    }

    func dismiss(completion: (() -> Void)? = nil) {
        UIView.animate(withDuration: 0.2) {
            self.alpha = 0
            self.activityIndicator.stopAnimating()
        } completion: { _ in
            self.removeFromSuperview()
            completion?()
        }
    }
}
