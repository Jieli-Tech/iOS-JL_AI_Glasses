//
//  GlassesSettingsViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper

/// 眼镜设置页面
class GlassesSettingsViewController: BaseViewController {

    // MARK: - 子视图

    /// 摘下休眠卡片容器
    private let sleepCardView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        return view
    }()

    /// 摘下休眠标题
    private let sleepTitleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.sleepOnRemoval()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .eHex("#242424")
        return label
    }()

    /// 摘下休眠开关
    private let sleepSwitch: UISwitch = {
        let sw = UISwitch()
        sw.isEnabled = false
        return sw
    }()

    /// 摘下休眠描述
    private let sleepDescLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.disablingThisWillKeepWiFiBluetoothConnectedWhenRemovingGlassesLongTermDisablingMayCauseRapidBatteryDrain()
        label.font = UIFont(name: "PingFangSC-Regular", size: 11)
            ?? UIFont.systemFont(ofSize: 11, weight: .regular)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }()

    /// 各菜单行容器引用，用于统一控制 isUserInteractionEnabled
    private var menuRows: [UIView] = []

    /// 灰蒙遮罩层（未连接设备时覆盖内容区域）
    private let overlayView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.6)
        view.isHidden = true
        return view
    }()

    /// 内容区域容器（用于统一遮罩覆盖范围）
    private let contentContainer: UIView = {
        let view = UIView()
        return view
    }()

    private let menuStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.distribution = .fill
        return stack
    }()

    // MARK: - 解除配对按钮

    private let unpairButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.unpair(), for: .normal)
        btn.setTitleColor(.eHex("#FF3D4F"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 22
        return btn
    }()

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        setupBindings()
        setupActions()
        updateConnectionStateUI()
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
        navigationView.title = R.string.localizable.glassesSettings()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")

        // 内容容器
        view.addSubview(contentContainer)

        // 摘下休眠卡片
        contentContainer.addSubview(sleepCardView)
        sleepCardView.addSubview(sleepTitleLabel)
        sleepCardView.addSubview(sleepSwitch)
        sleepCardView.addSubview(sleepDescLabel)

        // 菜单列表
        contentContainer.addSubview(menuStackView)
        setupMenuItems()

        // 灰蒙遮罩
        contentContainer.addSubview(overlayView)

        // 解除配对按钮
        view.addSubview(unpairButton)

        setupConstraints()
    }

    private func setupConstraints() {
        contentContainer.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.equalToSuperview()
        }

        sleepCardView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.left.right.equalToSuperview().inset(12)
        }

        sleepTitleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.equalToSuperview().inset(16)
        }

        sleepSwitch.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(12)
            make.centerY.equalTo(sleepTitleLabel)
        }

        sleepDescLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.right.equalToSuperview().inset(90)
            make.top.equalTo(sleepTitleLabel.snp.bottom).offset(15)
            make.bottom.equalToSuperview().offset(-17)
        }

        menuStackView.snp.makeConstraints { make in
            make.top.equalTo(sleepCardView.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview()
        }

        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        unpairButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.width.equalTo(335)
            make.height.equalTo(44)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.bottom).offset(-12)
        }
    }

    // MARK: - 菜单项

    private func setupMenuItems() {
        let items: [(title: String, action: Selector)] = [
            (R.string.localizable.systemUpgrade(), #selector(tapSystemUpgrade)),
            (R.string.localizable.notifications(), #selector(tapNotification)),
            (R.string.localizable.aboutThisDevice(), #selector(tapAboutDevice)),
            (R.string.localizable.factoryReset(), #selector(tapFactoryReset))
        ]

        for (title, action) in items {
            let row = createMenuRow(title: title, action: action)
            menuStackView.addArrangedSubview(row)
            menuRows.append(row)
        }
    }

    private func createMenuRow(title: String, action: Selector) -> UIView {
        let container = UIView()
        container.backgroundColor = .white
        container.layer.cornerRadius = 8

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        titleLabel.textColor = .eHex("#000000", alpha: 0.9)

        let arrowView = UIImageView()
        arrowView.image = R.image.icon_next()
        arrowView.contentMode = .center

        container.addSubview(titleLabel)
        container.addSubview(arrowView)

        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.centerY.equalToSuperview()
        }

        arrowView.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        container.snp.makeConstraints { make in
            make.height.equalTo(56)
        }

        // 点击手势
        let tap = UITapGestureRecognizer(target: self, action: action)
        container.addGestureRecognizer(tap)
        container.isUserInteractionEnabled = true

        return container
    }

    // MARK: - 绑定

    private func setupBindings() {
        // 连接状态监听，后续实现功能时使用
        BleManager.shared.connectionStateObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.updateConnectionStateUI()
            })
            .disposed(by: disposeBag)
    }

    /// 根据连接状态更新 UI
    private func updateConnectionStateUI() {
        let isConnected = !BleManager.shared.connectedDevices.isEmpty
        let hasDeviceHistory = !DeviceDatabaseManager.shared.queryAll().isEmpty

        // 灰蒙遮罩：未连接时显示
        overlayView.isHidden = isConnected
        // 菜单行：未连接时禁用点击
        menuRows.forEach { $0.isUserInteractionEnabled = isConnected }
        // Switch：未连接时禁用
        sleepSwitch.isEnabled = isConnected
        // 解除配对：无任何设备记录时隐藏
        unpairButton.isHidden = !hasDeviceHistory
    }

    // MARK: - 按钮事件

    private func setupActions() {
        unpairButton.addTarget(self, action: #selector(tapUnpair), for: .touchUpInside)
    }

    /// 点击解除配对按钮：弹出确认弹窗
    @objc private func tapUnpair() {
        let alertView = GlassesUnpairAlertView()
        alertView.onCancel = {
            JLLogManager.logLevel(.DEBUG, content: "[GlassesSettings] 用户取消解除配对")
        }
        alertView.onConfirm = { [weak self] in
            JLLogManager.logLevel(.DEBUG, content: "[GlassesSettings] 用户确认解除配对")
            self?.performUnpairAll()
        }
        alertView.show()
    }

    /// 执行解除配对：统一交给 UnpairCoordinator（抑制回连 → 断开 → 清库 → 判定系统层持有 → 回主页 → 提示）
    private func performUnpairAll() {
        JLLogManager.logLevel(.DEBUG, content: "[GlassesSettings] 执行解除配对: 已连接设备\(BleManager.shared.connectedDevices.count)台, 数据库记录\(DeviceDatabaseManager.shared.count())条")
        UnpairCoordinator.shared.perform(
            devices: BleManager.shared.connectedDevices,
            deletingAll: true,
            navigationController: navigationController
        )
    }

    // MARK: - 菜单点击（占位）

    @objc private func tapSystemUpgrade() {
        let vc = OTAUpgradeViewController()
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func tapNotification() {
        // TODO: 消息通知
    }

    @objc private func tapAboutDevice() {
        let vc = AboutDeviceViewController()
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func tapFactoryReset() {
        let vc = RestoreFactorySettingsViewController()
        navigationController?.pushViewController(vc, animated: true)
    }
}
