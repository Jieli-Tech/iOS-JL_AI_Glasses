//
//  RestoreFactoryAlertView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

/// 恢复出厂设置确认弹窗
class RestoreFactoryAlertView: BaseView {

    var onConfirm: (() -> Void)?
    var onCancel: (() -> Void)?

    // MARK: - UI 组件

    private let bgView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 16
        view.layer.masksToBounds = true
        return view
    }()

    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.restoreFactorySettingsThisCannotBeUndone()
        lab.textColor = .eHex("#242424")
        lab.font = UIFont(name: "PingFangSC-Medium", size: 18)
            ?? UIFont.systemFont(ofSize: 18, weight: .medium)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let confirmBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.confirm(), for: .normal)
        btn.setTitleColor(.eHex("#1689FC"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 18)
            ?? UIFont.systemFont(ofSize: 18, weight: .medium)
        btn.backgroundColor = .white
        return btn
    }()

    private let cancelBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.cancel(), for: .normal)
        btn.setTitleColor(.eHex("#000000", alpha: 0.6), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Regular", size: 18)
            ?? UIFont.systemFont(ofSize: 18, weight: .regular)
        btn.backgroundColor = .white
        return btn
    }()

    private let lineVertical: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F7F7F7")
        return view
    }()

    private let lineHorizontal: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F7F7F7")
        return view
    }()

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        setupUI()
        setupActions()
    }

    private func setupUI() {
        addSubview(bgView)
        addSubview(containerView)
        containerView.addSubview(titleLab)
        containerView.addSubview(lineHorizontal)
        containerView.addSubview(cancelBtn)
        containerView.addSubview(lineVertical)
        containerView.addSubview(confirmBtn)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.height.greaterThanOrEqualTo(180)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(65)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-20)
        }

        lineHorizontal.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(39)
            make.left.right.equalToSuperview()
            make.height.equalTo(1)
        }

        cancelBtn.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalToSuperview()
            make.height.equalTo(50)
            make.bottom.equalToSuperview()
        }

        lineVertical.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalTo(cancelBtn.snp.right)
            make.width.equalTo(1)
            make.height.equalTo(50)
        }

        confirmBtn.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalTo(lineVertical.snp.right)
            make.right.equalToSuperview()
            make.height.equalTo(50)
            make.width.equalTo(cancelBtn.snp.width)
            make.bottom.equalToSuperview()
        }
    }

    private func setupActions() {
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        let tap = UITapGestureRecognizer(target: self, action: #selector(cancelTapped))
        bgView.addGestureRecognizer(tap)
    }

    // MARK: - 事件处理

    @objc private func cancelTapped() {
        dismiss()
        onCancel?()
    }

    @objc private func confirmTapped() {
        dismiss()
        onConfirm?()
    }

    // MARK: - 显示/隐藏

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        window.addSubview(self)
        snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        alpha = 0
        containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.containerView.transform = .identity
        }
    }

    private func dismiss() {
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.alpha = 0
            self.containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}
