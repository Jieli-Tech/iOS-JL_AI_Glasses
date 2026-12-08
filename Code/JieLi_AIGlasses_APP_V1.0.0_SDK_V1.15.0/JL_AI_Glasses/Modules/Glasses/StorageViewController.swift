//
//  StorageViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RxSwift
import RxCocoa
import RswiftResources
import JLLogHelper
import JL_BLEKit

final class StorageViewController: BaseViewController {
    private let viewModel: StorageViewModel

    init(viewModel: StorageViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private let ringView = StorageRingView()

    private let infoCard: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 12
        return view
    }()

    private let usedIndicator: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 2
        view.backgroundColor = .eHex("#5fd36a")
        return view
    }()

    private let usedTitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
            ?? UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.4)
        label.text = "--"
        return label
    }()

    private let usedValueLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 24)
            ?? UIFont.systemFont(ofSize: 24, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .left
        label.text = "--"
        return label
    }()

    private let dividerView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.08)
        return view
    }()

    private let freeIndicator: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#EBECF1")
        view.layer.cornerRadius = 1
        return view
    }()

    private let freeTitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
            ?? UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.4)
        label.text = "--"
        return label
    }()

    private let freeValueLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 24)
            ?? UIFont.systemFont(ofSize: 24, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .left
        label.text = "--"
        return label
    }()

    private var didAppear = false

    override func initUI() {
        super.initUI()
        view.backgroundColor = .eHex("#F4F8FB")
        view.addSubview(ringView)
        view.addSubview(infoCard)
        infoCard.addSubview(usedIndicator)
        infoCard.addSubview(usedTitleLabel)
        infoCard.addSubview(usedValueLabel)
        infoCard.addSubview(dividerView)
        infoCard.addSubview(freeIndicator)
        infoCard.addSubview(freeTitleLabel)
        infoCard.addSubview(freeValueLabel)
        navigationView.title = R.string.localizable.storageSpace()
        ringView.snp.makeConstraints {
            $0.centerX.equalToSuperview()
            $0.top.equalTo(navigationView.snp.bottom).offset(46)
            $0.width.height.equalTo(240)
        }
        infoCard.snp.makeConstraints {
            $0.left.right.equalToSuperview().inset(16)
            $0.top.equalTo(ringView.snp.bottom).offset(19)
        }
        usedIndicator.snp.makeConstraints {
            $0.left.equalToSuperview().inset(26)
            $0.top.equalToSuperview().inset(16)
            $0.width.height.equalTo(8)
        }
        usedTitleLabel.snp.makeConstraints {
            $0.left.equalTo(usedIndicator.snp.right).offset(8)
            $0.centerY.equalTo(usedIndicator)
        }
        usedValueLabel.snp.makeConstraints {
            $0.top.equalTo(usedTitleLabel.snp.bottom).offset(3)
            $0.right.equalTo(dividerView.snp.left).offset(-41)
            $0.left.equalTo(usedIndicator.snp.left)
            $0.bottom.equalToSuperview().inset(14)
        }
        dividerView.snp.makeConstraints {
            $0.centerX.equalToSuperview()
            $0.top.equalToSuperview().inset(16)
            $0.bottom.equalToSuperview().inset(14)
            $0.width.equalTo(1)
        }
        freeIndicator.snp.makeConstraints {
            $0.left.equalTo(dividerView.snp.right).offset(41)
            $0.top.equalToSuperview().inset(16)
            $0.width.height.equalTo(8)
        }
        freeTitleLabel.snp.makeConstraints {
            $0.left.equalTo(freeIndicator.snp.right).offset(8)
            $0.centerY.equalTo(freeIndicator)
        }
        freeValueLabel.snp.makeConstraints {
            $0.top.equalTo(freeTitleLabel.snp.bottom).offset(3)
            $0.left.equalTo(freeIndicator)
            $0.bottom.equalToSuperview().inset(14)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        bindViewModel()
        guard let uuid = BleManager.shared.activeDeviceUUID,
              let mgr = BleManager.shared.node(for: uuid)?.assistManager.mCmdManager
        else { return }
        viewModel.load(with: mgr)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        didAppear = true
    }

    private func bindViewModel() {
        viewModel.storageInfo
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] info in
                guard let self = self, let info = info else { return }
                self.updateUI(with: info)
            })
            .disposed(by: disposeBag)
    }

    private func updateUI(with info: StorageInfo) {
        usedTitleLabel.text = R.string.localizable.used()
        freeTitleLabel.text = R.string.localizable.remaining()
        usedValueLabel.text = info.usedFormatted
        freeValueLabel.text = info.freeFormatted
        let usageText = "\(R.string.localizable.storageUsed())"
            + " \(info.usedFormatted)/\(info.totalFormatted)"
        if didAppear {
            ringView.animateProgress(to: info.percentage)
        } else {
            ringView.configure(percentage: info.percentage, usageText: usageText)
        }
    }
}
