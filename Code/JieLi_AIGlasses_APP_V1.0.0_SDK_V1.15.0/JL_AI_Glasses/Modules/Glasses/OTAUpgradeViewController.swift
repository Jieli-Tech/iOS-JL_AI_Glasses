//
//  OTAUpgradeViewController.swift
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
import JLLogHelper

/// OTA 升级页面状态
enum OTAUpgradeState {
    case checking      // Step1: 检查更新
    case haveNewVersion // Step2: 发现新版本
    case noNewVersion   // Step2: 已经是最新版本
    case updating       // Step3: 正在下载/更新中
    case success        // Step4: 升级成功
    case failed         // Step4: 升级失败
}

/// 眼镜系统升级页面
class OTAUpgradeViewController: BaseViewController {

    // MARK: - Constants

    private static let bodyTextColor = UIColor.eHex("#000000", alpha: 0.9)
    private static let mutedTextColor = UIColor.eHex("#000000", alpha: 0.7)
    private static let blueBgColor = UIColor.eHex("#3D9AFF", alpha: 0.06)

    // MARK: - ViewModel

    private let viewModel = OTAUpgradeViewModel()

    // MARK: - Data

    /// 当前版本信息（发现新版本时赋值）
    private var currentVersionInfo: OTAVersionInfo?

    // MARK: - UI

    private let contentContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()

    // MARK: - Progress reference

    private weak var progressRingView: OTAProgressRingView?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupUI()
        bindViewModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
        viewModel.stopSimulation()
    }

    // MARK: - Navigation

    private func setupNavigation() {
        navigationView.title = R.string.localizable.systemUpgrade()
    }

    // MARK: - UI Setup

    private func setupUI() {
        view.addSubview(contentContainer)
        contentContainer.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }
    }

    // MARK: - Binding

    private func bindViewModel() {
        // 状态驱动 UI 切换
        viewModel.state
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                self?.renderState(state)
            })
            .disposed(by: disposeBag)

        // 进度驱动百分比更新
        viewModel.progress
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] percent in
                self?.progressRingView?.updateProgress(percent)
            })
            .disposed(by: disposeBag)

        // 版本信息绑定
        viewModel.versionInfo
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] info in
                self?.currentVersionInfo = info
            })
            .disposed(by: disposeBag)
    }

    // MARK: - State Render

    private func renderState(_ state: OTAUpgradeState) {
        contentContainer.subviews.forEach { $0.removeFromSuperview() }
        progressRingView = nil

        switch state {
        case .checking:      renderChecking()
        case .haveNewVersion: renderHaveNewVersion()
        case .noNewVersion:   renderNoNewVersion()
        case .updating:      renderUpdating()
        case .success:       renderResult(isSuccess: true)
        case .failed:        renderResult(isSuccess: false)
        }
    }

    // MARK: - Step1: 检查更新

    private func renderChecking() {
        let iconView = OTAIconCircleView(
            bgColor: Self.blueBgColor,
            image: R.image.update_icon_default()
        )

        let versionLabel = makeLabel(
            R.string.localizable.currentVersion() + "：v1.3.4",
            size: 20, color: Self.bodyTextColor, align: .center
        )

        let button = OTAHelpButton(
            title: R.string.localizable.checkForUpdates(), style: .solid
        )
        button.addTarget(self, action: #selector(tapCheckUpdate), for: .touchUpInside)

        contentContainer.addSubview(iconView)
        contentContainer.addSubview(versionLabel)
        contentContainer.addSubview(button)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(89)
        }

        versionLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(52)
        }

        button.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.height.equalTo(47)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.bottom).offset(-54)
        }
    }

    // MARK: - Step2: 发现新版本

    private func renderHaveNewVersion() {
        let info = currentVersionInfo ?? viewModel.mockVersionInfo

        let scrollView = UIScrollView()
        scrollView.showsVerticalScrollIndicator = false
        contentContainer.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        let scrollContent = UIView()
        scrollView.addSubview(scrollContent)
        scrollContent.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(scrollView)
        }

        let iconView = OTAIconCircleView(
            bgColor: Self.blueBgColor,
            image: R.image.update_icon_new()
        )

        iconView.resetFrame(size: 96)

        let foundLabel = makeLabel(
            R.string.localizable.newVersionAvailable(), size: 14, color: Self.mutedTextColor, align: .center
        )

        // 信息卡片
        let card = UIView()
        card.backgroundColor = UIColor.eHex("#F3F4F6")
        card.layer.cornerRadius = 16

        let currentRow = OTAInfoRowView(
            label: R.string.localizable.currentVersion(), value: info.currentVersion
        )
        let latestRow = OTAInfoRowView(
            label: R.string.localizable.latestVersion(), value: info.latestVersion
        )
        let sizeRow = OTAInfoRowView(
            label: R.string.localizable.updateSize(), value: info.updateSize
        )

        let changelogLabel = makeMultilineLabel(
            R.string.localizable.changelog() + "\n" + info.changelog,
            size: 14, color: UIColor.eHex("#000000", alpha: 0.6)
        )

        card.addSubview(currentRow)
        card.addSubview(latestRow)
        card.addSubview(sizeRow)
        card.addSubview(changelogLabel)

        currentRow.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(13)
            make.left.right.equalToSuperview().inset(16)
        }
        latestRow.snp.makeConstraints { make in
            make.top.equalTo(currentRow.snp.bottom).offset(26)
            make.left.right.equalToSuperview().inset(16)
        }
        sizeRow.snp.makeConstraints { make in
            make.top.equalTo(latestRow.snp.bottom).offset(26)
            make.left.right.equalToSuperview().inset(16)
        }
        changelogLabel.snp.makeConstraints { make in
            make.top.equalTo(sizeRow.snp.bottom).offset(25)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-16)
        }

        let button = OTAHelpButton(
            title: R.string.localizable.updateNow(), style: .solid
        )
        button.addTarget(self, action: #selector(tapStartUpdate), for: .touchUpInside)

        scrollContent.addSubview(iconView)
        scrollContent.addSubview(foundLabel)
        scrollContent.addSubview(card)
        scrollContent.addSubview(button)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(48)
        }
        foundLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(16)
        }
        card.snp.makeConstraints { make in
            make.top.equalTo(foundLabel.snp.bottom).offset(27)
            make.left.right.equalToSuperview().inset(16)
        }
        button.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.height.equalTo(47)
            make.left.right.equalToSuperview().inset(16)
            make.top.equalTo(card.snp.bottom).offset(40)
            make.bottom.equalToSuperview().offset(-58)
        }
    }

    // MARK: - Step2: 已经是最新版本

    private func renderNoNewVersion() {
        let iconView = OTAIconCircleView(
            bgColor: Self.blueBgColor,
            image: R.image.update_icon_default()
        )

        let titleLabel = makeLabel(
            R.string.localizable.alreadyLatestVersion(),
            size: 20, color: Self.bodyTextColor, align: .center
        )
        let versionLabel = makeLabel(
            R.string.localizable.currentVersion() + "：v1.3.4",
            size: 16, color: Self.bodyTextColor, align: .center
        )

        contentContainer.addSubview(iconView)
        contentContainer.addSubview(titleLabel)
        contentContainer.addSubview(versionLabel)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(89)
        }
        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(52)
        }
        versionLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
        }
    }

    // MARK: - Step3: 正在更新

    private func renderUpdating() {
        let progressView = OTAProgressRingView(
            statusText: R.string.localizable.downloading(),
            hintText: R.string.localizable.keepDevicePoweredOnWithNetworkConnectedDuringUpgradeAndEnsureSufficientBattery()
        )
        self.progressRingView = progressView

        contentContainer.addSubview(progressView)
        progressView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(79)
            make.left.right.equalToSuperview()
        }
    }

    // MARK: - Step4: 升级成功/失败

    private func renderResult(isSuccess: Bool) {
        let bgColor: UIColor = isSuccess
            ? UIColor.eHex("#3D9AFF", alpha: 0.06)
            : UIColor.eHex("#F5F5F5")

        let iconView = OTAIconCircleView(
            bgColor: bgColor,
            image: isSuccess ? R.image.update_icon_sucess() : R.image.update_icon_fail()
        )
        
        iconView.resetFrame(size: 164)

        let titleColor: UIColor = isSuccess
            ? UIColor.eHex("#000000", alpha: 0.9)
            : UIColor.eHex("#000000", alpha: 0.7)

        let subtitleContent: String = isSuccess
            ? R.string.localizable.currentVersion() + "：v1.3.4"
            : R.string.localizable.error() + "XXXXXX"

        let titleLabel = makeLabel(
            isSuccess ? R.string.localizable.upgradeSuccessful() : R.string.localizable.upgradeFailed(),
            size: 20, color: titleColor, align: .center
        )
        let subtitleLabel = makeLabel(
            subtitleContent, size: 16, color: titleColor, align: .center
        )
        let button = OTAHelpButton(
            title: R.string.localizable.oK(), style: .outline
        )
        button.addTarget(self, action: #selector(tapConfirmResult), for: .touchUpInside)

        contentContainer.addSubview(iconView)
        contentContainer.addSubview(titleLabel)
        contentContainer.addSubview(subtitleLabel)
        contentContainer.addSubview(button)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(89)
        }
        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(52)
        }
        subtitleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
        }
        button.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.height.equalTo(47)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.bottom).offset(-54)
        }
    }

    // MARK: - Factory Helpers

    private func makeLabel(_ text: String, size: CGFloat, color: UIColor, align: NSTextAlignment) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFont(name: "PingFangSC-Medium", size: size)
            ?? UIFont.systemFont(ofSize: size, weight: .medium)
        label.textColor = color
        label.textAlignment = align
        return label
    }

    private func makeMultilineLabel(_ text: String, size: CGFloat, color: UIColor) -> UILabel {
        let label = makeLabel(text, size: size, color: color, align: .left)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }

    // MARK: - Actions

    @objc private func tapCheckUpdate() {
        viewModel.checkForUpdate()
    }

    @objc private func tapStartUpdate() {
        viewModel.startUpdate()
    }

    @objc private func tapConfirmResult() {
        viewModel.confirmResult()
    }
}
