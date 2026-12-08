//
//  AIViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JL_BLEKit
import JLLogHelper
import RswiftResources
import RxRelay
import SnapKit
import Toast_Swift
import UIKit

class AIViewController: BaseViewController {

    // MARK: - UI Components

    private let bgImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.menu_img_bg()
        imgv.contentMode = .scaleAspectFill
        return imgv
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 20) ?? .systemFont(ofSize: 20, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.text = R.string.localizable.aI()
        return label
    }()

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.showsHorizontalScrollIndicator = false
        sv.alwaysBounceVertical = true
        sv.contentInsetAdjustmentBehavior = .never
        return sv
    }()

    private let contentView = UIView()

    private let talkCard = AIFunctionCard()
    private let recordCard = AIFunctionCard()
    private let translateCard = AIFunctionCard()

    // MARK: - Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true

        view.addSubview(bgImgv)
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(talkCard)
        contentView.addSubview(recordCard)
        contentView.addSubview(translateCard)

        configureCards()
        setupConstraints()
        setupCardActions()
    }

    // MARK: - Configuration

    private func configureCards() {
        talkCard.configure(
            title: R.string.localizable.aiTalk(),
            subtitle: R.string.localizable.chatHistory(),
            backgroundColor: UIColor.eHex("#E1DFF9"),
            textColor: UIColor.eHex("#7B70DA"),
            icon: R.image.img_talk(),
            iconSize: CGSize(width: 130, height: 84)
        )

        recordCard.configure(
            title: R.string.localizable.aiRecording(),
            subtitle: R.string.localizable.recordingHistory(),
            backgroundColor: UIColor.eHex("#D8E9FF"),
            textColor: UIColor.eHex("#2C86E7"),
            icon: R.image.img_record(),
            iconSize: CGSize(width: 130, height: 84)
        )

        translateCard.configure(
            title: R.string.localizable.aiTranslate(),
            subtitle: R.string.localizable.translationHistory(),
            backgroundColor: UIColor.eHex("#F9ECDF"),
            textColor: UIColor.eHex("#E07228"),
            icon: R.image.img_translate(),
            iconSize: CGSize(width: 156, height: 138)
        )
    }

    private func setupCardActions() {
        // 三个功能入口均受 AI 认证门禁保护：凭证缺失/过期时引导扫码，通过后放行
        talkCard.onTap = { [weak self] in
            guard let self = self else { return }
            // 录制与 AI 对话互斥：设备录音 / 录像中禁止进入对话（放在鉴权前，避免白跑鉴权流程）
            guard !DeviceRecordGate.isDeviceRecording else {
                let message = DeviceAudioRecordService.shared.state.value == .recording
                    ? R.string.localizable.pleaseStopRecordingFirst()
                    : R.string.localizable.pleaseStopVideoRecordingFirst()
                self.view.makeToast(message, position: .center)
                JLLogManager.logLevel(.DEBUG, content: "[AIVC] 设备录制中，拦截 AI 对话入口")
                return
            }
            JLLogManager.logLevel(.DEBUG, content: "AI对话 tapped")
            AIAuthGate.requestAccess(from: self) {
                let chatVC = AIChatViewController()
                chatVC.hidesBottomBarWhenPushed = true
                self.navigationController?.pushViewController(chatVC, animated: true)
            }
        }

        recordCard.onTap = { [weak self] in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "AI录音 tapped")
            AIAuthGate.requestAccess(from: self) {
                let recordVC = AITranslateRecordViewController()
                recordVC.hidesBottomBarWhenPushed = true
                self.navigationController?.pushViewController(recordVC, animated: true)
            }
        }

        translateCard.onTap = { [weak self] in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "AI翻译 tapped")
            let historyVC = AITranslateHistoryViewController()
            historyVC.hidesBottomBarWhenPushed = true
            self.navigationController?.pushViewController(historyVC, animated: true)
        }
    }

    // MARK: - Layout

    private func setupConstraints() {
        bgImgv.snp.makeConstraints { make in
            make.left.right.top.equalToSuperview()
        }

        scrollView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(14)
        }

        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(18)
            make.left.equalToSuperview().offset(16)
        }

        talkCard.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(20)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(148)
        }

        recordCard.snp.makeConstraints { make in
            make.top.equalTo(talkCard.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(148)
        }

        translateCard.snp.makeConstraints { make in
            make.top.equalTo(recordCard.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(148)
            make.bottom.equalToSuperview().offset(-155)
        }
    }
}

// MARK: - AIFunctionCard

final class AIFunctionCard: UIView {

    var onTap: (() -> Void)?

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 26) ?? .systemFont(ofSize: 26, weight: .medium)
        label.textAlignment = .left
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .left
        return label
    }()

    private let iconImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        layer.cornerRadius = 8
        clipsToBounds = true

        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(iconImageView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    func configure(
        title: String,
        subtitle: String,
        backgroundColor: UIColor,
        textColor: UIColor,
        icon: UIImage?,
        iconSize: CGSize
    ) {
        self.backgroundColor = backgroundColor
        titleLabel.text = title
        titleLabel.textColor = textColor
        subtitleLabel.text = subtitle
        subtitleLabel.textColor = textColor

        iconImageView.image = icon
        iconImageView.snp.remakeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview().offset(6)
            make.size.equalTo(iconSize)
        }

        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(20)
            make.top.equalToSuperview().offset(24)
            make.right.lessThanOrEqualTo(iconImageView.snp.left).offset(-12)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(20)
            make.top.equalTo(titleLabel.snp.bottom)
            make.right.lessThanOrEqualTo(iconImageView.snp.left).offset(-12)
        }
    }

    @objc private func handleTap() {
        onTap?()
    }
}
