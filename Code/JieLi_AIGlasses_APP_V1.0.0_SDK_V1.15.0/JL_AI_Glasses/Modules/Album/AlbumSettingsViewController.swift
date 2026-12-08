//
//  AlbumSettingsViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JLLogHelper

/// 相册设置页面
class AlbumSettingsViewController: BaseViewController {

    // MARK: - 子视图

    /// 设置卡片容器
    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#FFFFFF")
        view.layer.cornerRadius = 8
        return view
    }()

    /// 标题：自动保存
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.autoSave()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .eHex("#242424")
        return label
    }()

    /// 描述文字
    private let descLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.autoSaveToDeviceAlbumWhenPhotosVideosAreSyncedToTheApp()
        label.font = UIFont(name: "PingFangSC-Regular", size: 11)
            ?? UIFont.systemFont(ofSize: 11, weight: .regular)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }()

    /// 开关
    private let autoSaveSwitch: UISwitch = {
        let sw = UISwitch()
        sw.onTintColor = .eHex("#3D9AFF")
        return sw
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        setupActions()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
    }

    // MARK: - 导航栏

    private func setupNavigation() {
        navigationView.title = R.string.localizable.albumSettings()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")

        view.addSubview(cardView)
        cardView.addSubview(titleLabel)
        cardView.addSubview(descLabel)
        cardView.addSubview(autoSaveSwitch)

        cardView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
        }

        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.equalToSuperview().inset(16)
        }

        autoSaveSwitch.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(12)
            make.centerY.equalTo(titleLabel)
        }

        descLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.right.equalTo(autoSaveSwitch.snp.left).offset(-12)
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.bottom.equalToSuperview().inset(16)
        }

        // 读取当前设置状态；权限被回收后同步关闭开关，避免自动保存静默失效
        let canAutoSave = PermissionManager.shared.status(for: .photoLibraryAdd).isUsable
        if !canAutoSave {
            AlbumAutoSaveManager.shared.isAutoSaveEnabled = false
        }
        autoSaveSwitch.isOn = canAutoSave && AlbumAutoSaveManager.shared.isAutoSaveEnabled
    }

    // MARK: - 事件

    private func setupActions() {
        autoSaveSwitch.addTarget(self, action: #selector(switchValueChanged(_:)), for: .valueChanged)
    }

    @objc private func switchValueChanged(_ sender: UISwitch) {
        guard sender.isOn else {
            AlbumAutoSaveManager.shared.isAutoSaveEnabled = false
            JLLogManager.logLevel(.DEBUG, content: "[AlbumSettings] 自动保存开关切换为: false")
            return
        }

        PermissionManager.shared.require([.photoLibraryAdd], from: self, onDenied: { [weak self] in
            self?.autoSaveSwitch.setOn(false, animated: true)
        }, onGranted: {
            AlbumAutoSaveManager.shared.isAutoSaveEnabled = true
            JLLogManager.logLevel(.DEBUG, content: "[AlbumSettings] 自动保存开关切换为: true")
        })
    }
}
