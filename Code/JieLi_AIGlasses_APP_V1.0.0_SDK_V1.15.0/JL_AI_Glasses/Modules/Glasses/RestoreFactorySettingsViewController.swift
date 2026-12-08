//
//  RestoreFactorySettingsViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit
import Toast_Swift
import JLLogHelper

/// 恢复出厂设置页面
class RestoreFactorySettingsViewController: BaseViewController {

    // MARK: - 常量

    private enum Constants {
        /// 命令回复成功后，等待设备完成恢复出厂的时长（秒）
        static let factoryResetWaitDuration: TimeInterval = 4.0
    }

    // MARK: - UI 组件

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.alwaysBounceVertical = true
        return sv
    }()

    private let contentView: UIView = {
        let view = UIView()
        return view
    }()

    private let warningLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.theFollowingDataWillBeClearedAndCannotBeRecovered()
        lab.textColor = .eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.numberOfLines = 0
        return lab
    }()

    private let itemStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 18
        stack.distribution = .fill
        return stack
    }()

    private let startResetButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.startFactoryReset(), for: .normal)
        btn.setTitleColor(.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = .eHex("#3D9AFF")
        btn.layer.cornerRadius = 24
        return btn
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
        navigationView.title = R.string.localizable.factoryReset()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")

        view.addSubview(scrollView)
        view.addSubview(startResetButton)
        scrollView.addSubview(contentView)
        contentView.addSubview(warningLabel)
        contentView.addSubview(itemStackView)

        setupItems()
        setupConstraints()
    }

    private func setupItems() {
        let items: [(image: UIImage?, title: String)] = [
            (R.image.recover_icon_01(), R.string.localizable.glassesFunctionSettings()),
            (R.image.recover_icon_02(), R.string.localizable.localUsageRecords()),
            (R.image.recover_icon_03(), R.string.localizable.accountLoginHistory()),
            (R.image.recover_icon_04(), R.string.localizable.glassesPairingRecords()),
        ]

        for (image, title) in items {
            let row = createItemRow(image: image, title: title)
            itemStackView.addArrangedSubview(row)
        }
    }

    private func createItemRow(image: UIImage?, title: String) -> UIView {
        let container = UIView()

        let iconView = UIImageView()
        iconView.image = image
        iconView.contentMode = .scaleAspectFit

        let label = UILabel()
        label.text = title
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.font = UIFont(name: "PingFangSC-Medium", size: 14)
            ?? UIFont.systemFont(ofSize: 14, weight: .medium)

        container.addSubview(iconView)
        container.addSubview(label)

        iconView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(10)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(20)
        }

        label.snp.makeConstraints { make in
            make.left.equalTo(iconView.snp.right).offset(10)
            make.centerY.equalToSuperview()
        }

        container.snp.makeConstraints { make in
            make.height.equalTo(20)
        }

        return container
    }

    private func setupConstraints() {
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(startResetButton.snp.top).offset(-20)
        }

        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalToSuperview()
        }

        warningLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }

        itemStackView.snp.makeConstraints { make in
            make.top.equalTo(warningLabel.snp.bottom).offset(19)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-24)
            make.bottom.equalToSuperview().offset(-24)
        }

        startResetButton.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(24)
            make.height.equalTo(48)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-12)
        }
    }

    // MARK: - 按钮事件

    private func setupActions() {
        startResetButton.addTarget(self, action: #selector(startResetTapped), for: .touchUpInside)
    }

    @objc private func startResetTapped() {
        startResetButton.isUserInteractionEnabled = false

        let alertView = RestoreFactoryAlertView()
        alertView.onCancel = { [weak self] in
            JLLogManager.logLevel(.DEBUG, content: "[RestoreFactory] 用户取消恢复出厂设置")
            self?.startResetButton.isUserInteractionEnabled = true
        }
        alertView.onConfirm = { [weak self] in
            JLLogManager.logLevel(.DEBUG, content: "[RestoreFactory] 用户确认恢复出厂设置")
            self?.performFactoryReset()
        }
        alertView.show()
    }

    // MARK: - 恢复出厂设置

    /// 执行恢复出厂设置：
    /// 1. 向当前设备下发恢复出厂设置命令
    /// 2. 命令回复成功后，等待设备完成恢复，再断开连接并从数据库删除设备
    /// 3. 返回主页后检查 EDR 是否仍连接，若是则弹窗提示用户忽略设备
    private func performFactoryReset() {
        guard let uuid = BleManager.shared.activeDeviceUUID,
              BleManager.shared.node(for: uuid) != nil else {
            JLLogManager.logLevel(.ERROR, content: "[RestoreFactory] 当前无已连接设备，无法执行恢复出厂设置")
            showFactoryResetFailure()
            return
        }

        let progressView = RestoreFactoryProgressView()
        progressView.show()

        JLLogManager.logLevel(.DEBUG, content: "[RestoreFactory] 向设备下发恢复出厂设置命令，当前设备: \(uuid)")

        BleManager.shared.sendCommand(to: uuid) { manager in
            manager.cmdDeviceFactoryResetResult { [weak self] status, sn, data in
                guard let self = self else { return }
                let payload = data?.jlHexString ?? "nil"
                JLLogManager.logLevel(.DEBUG, content: "[RestoreFactory] 恢复出厂设置命令回复: status=0x\(String(format: "%02X", Int(status.rawValue))), sn=\(sn), data=\(payload)")

                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    switch status {
                    case .success:
                        // 设备已确认接收命令，等待其完成恢复后再做本地清理
                        DispatchQueue.main.asyncAfter(deadline: .now() + Constants.factoryResetWaitDuration) { [weak self] in
                            self?.finishFactoryReset(uuid: uuid, progressView: progressView)
                        }
                    case .noResponse:
                        // 无回复：若设备已断开，视为恢复流程已开始；否则按失败处理
                        if BleManager.shared.node(for: uuid) == nil {
                            finishFactoryReset(uuid: uuid, progressView: progressView)
                        } else {
                            progressView.dismiss { [weak self] in
                                self?.showFactoryResetFailure()
                            }
                        }
                    default:
                        progressView.dismiss { [weak self] in
                            self?.showFactoryResetFailure()
                        }
                    }
                }
            }
        }
    }

    /// 本地清理：断开连接、删除数据库记录，并返回主页检查系统层是否仍持有设备
    private func finishFactoryReset(uuid: String, progressView: RestoreFactoryProgressView) {
        let devices = BleManager.shared.connectedDevices.filter { $0.mUUID == uuid }
        JLLogManager.logLevel(.DEBUG, content: "[RestoreFactory] 本地清理设备: \(uuid), 待断开 \(devices.count) 台")

        // 关闭进度弹窗后，统一交给 UnpairCoordinator 收尾
        // （抑制回连 → 断开 → 删库 → 多采样判定系统层持有 → 回主页 → 必要时提示）
        progressView.dismiss { [weak self] in
            UnpairCoordinator.shared.perform(
                devices: devices,
                deletingAll: false,
                extraUUIDs: [uuid],
                navigationController: self?.navigationController
            )
        }
    }

    /// 恢复出厂设置失败提示（保留页面以便用户重试）
    private func showFactoryResetFailure() {
        startResetButton.isUserInteractionEnabled = true
        view.makeToast(R.string.localizable.factoryResetFailedPleaseTryAgain(), position: .center)
    }
}
