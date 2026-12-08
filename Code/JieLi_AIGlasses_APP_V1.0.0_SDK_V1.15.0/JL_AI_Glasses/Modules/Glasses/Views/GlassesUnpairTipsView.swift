//
//  GlassesUnpairTipsView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit

class GlassesUnpairTipsView: BaseView {

    // MARK: - 回调
    var onGoToSettings: (() -> Void)?
    var onDismiss: (() -> Void)?

    // MARK: - UI 组件
    private let bgView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let containerView: UIView = {
       let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 12
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        view.layer.masksToBounds = true
        return view
    }()

    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.appHasUnpairedPleaseIgnoreTheDeviceInSystemSettings()
        lab.textColor = .eHex("#000000", alpha: 0.9)
        lab.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let tipsImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.ing_tips()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let goToSettingsButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.goToSettings(), for: .normal)
        btn.backgroundColor = .eHex("#3D9AFF")
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.layer.cornerRadius = 22
        return btn
    }()

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupConstraints()
        setupActions()
    }

    // MARK: - UI 设置
    private func setupUI() {
        backgroundColor = .clear

        addSubview(bgView)
        addSubview(containerView)
        containerView.addSubview(titleLab)
        containerView.addSubview(tipsImgv)
        containerView.addSubview(goToSettingsButton)
    }

    private func setupConstraints() {
        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalToSuperview()
            make.height.equalTo(470)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(22)
            make.left.right.equalToSuperview().inset(20)
        }

        tipsImgv.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(22)
            make.centerX.equalToSuperview()
            make.width.equalTo(312)
            make.height.equalTo(224)
        }

        goToSettingsButton.snp.makeConstraints { make in
            make.top.equalTo(tipsImgv.snp.bottom).offset(42)
            make.left.right.equalToSuperview().inset(20)
            make.height.equalTo(44)
        }
    }

    private func setupActions() {
        // 背景点击关闭
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        bgView.addGestureRecognizer(tapGesture)
        bgView.isUserInteractionEnabled = true

        // 前往设置按钮
        goToSettingsButton.addTarget(self, action: #selector(goToSettingsTapped), for: .touchUpInside)
    }

    // MARK: - 事件处理
    @objc private func backgroundTapped() {
        dismiss()
        onDismiss?()
    }

    @objc private func goToSettingsTapped() {
        // 跳系统设置（蓝牙开关不在本 App 设置页），失败自动回落
        SystemSettingsOpener.openBluetoothSettings()
        onGoToSettings?()
        dismiss()
        onDismiss?()
    }

    // MARK: - 公共方法
    /// 显示弹窗
    func show() {
        guard let window = AppDelegate.getKeyWindow() else {
            return
        }
        window.addSubview(self)
        self.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        // 动画显示
        containerView.snp.updateConstraints { make in
            make.bottom.equalToSuperview()
        }

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.layoutIfNeeded()
        }
    }

    /// 关闭弹窗
    func dismiss() {
        containerView.snp.updateConstraints { make in
            make.bottom.equalToSuperview().offset(400)
        }

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseIn) {
            self.layoutIfNeeded()
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}
