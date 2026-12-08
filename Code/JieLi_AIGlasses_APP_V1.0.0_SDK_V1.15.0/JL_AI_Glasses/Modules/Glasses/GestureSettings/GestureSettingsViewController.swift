//
//  GestureSettingsViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import JLLogHelper

/// 手势设置页
final class GestureSettingsViewController: BaseViewController {

    private let touchpadRow = GestureSettingRow()
    private let buttonRow = GestureSettingRow()

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.gestureSettings()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#F4F8FB")

        touchpadRow.configure(title: R.string.localizable.touchpadGesture())
        touchpadRow.onTap = { [weak self] in
            let vc = TrackpadGesturesViewController()
            vc.hidesBottomBarWhenPushed = true
            self?.navigationController?.pushViewController(vc, animated: true)
        }
        buttonRow.configure(title: R.string.localizable.buttonGesture())
        buttonRow.onTap = { [weak self] in
            let vc = KeyGestureViewController()
            vc.hidesBottomBarWhenPushed = true
            self?.navigationController?.pushViewController(vc, animated: true)
        }

        view.addSubview(touchpadRow)
        view.addSubview(buttonRow)

        touchpadRow.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
        }

        buttonRow.snp.makeConstraints { make in
            make.top.equalTo(touchpadRow.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
        }
    }
}

/// 手势设置行
private final class GestureSettingRow: BaseView {

    private let titleLab = UILabel()
    private let arrowImgv = UIImageView()
    private let tapButton = UIButton(type: .custom)

    var onTap: (() -> Void)?

    override func initUI() {
        super.initUI()
        backgroundColor = .white
        layer.cornerRadius = 8
        layer.masksToBounds = true

        titleLab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        titleLab.textColor = UIColor.eHex("#242424")

        arrowImgv.image = R.image.icon_next()
        arrowImgv.contentMode = .scaleAspectFit

        tapButton.backgroundColor = .clear
        tapButton.addTarget(self, action: #selector(rowTapped), for: .touchUpInside)

        addSubview(titleLab)
        addSubview(arrowImgv)
        addSubview(tapButton)

        titleLab.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
        }

        arrowImgv.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        tapButton.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    func configure(title: String) {
        titleLab.text = title
    }

    @objc private func rowTapped() {
        JLLogManager.logLevel(.DEBUG, content: "[GestureSettings] \(titleLab.text ?? "") tapped")
        onTap?()
    }
}
