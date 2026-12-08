//
//  AIChatStateCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// AI 生成中的加载气泡（左侧，带头像）
final class AIChatLoadingCell: UITableViewCell {

    private let avatarImgv = UIImageView()
    private let bubbleView = UIView()
    private let loadingLab = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        avatarImgv.image = R.image.aitalk_img_ai()
        avatarImgv.contentMode = .scaleAspectFill
        avatarImgv.layer.cornerRadius = 16
        avatarImgv.layer.masksToBounds = true

        bubbleView.backgroundColor = UIColor.eHex("#FFFFFF")
        bubbleView.layer.cornerRadius = 8
        bubbleView.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]

        loadingLab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        loadingLab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        loadingLab.text = R.string.localizable.loading()
        loadingLab.numberOfLines = 0

        contentView.addSubview(avatarImgv)
        contentView.addSubview(bubbleView)
        bubbleView.addSubview(loadingLab)

        avatarImgv.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(32)
        }

        bubbleView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalTo(avatarImgv.snp.right).offset(8)
            make.right.lessThanOrEqualToSuperview().offset(-12)
            make.bottom.equalToSuperview().offset(-8)
        }

        loadingLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(10)
            make.bottom.equalToSuperview().offset(-10)
            make.left.equalToSuperview().offset(12)
            make.right.equalToSuperview().offset(-12)
        }
    }

    func configure(text: String) {
        loadingLab.text = text
    }
}

/// 用户回合状态提示（右侧）：提示当前是否可以开口 / 正在拾音
final class AIChatTurnPromptCell: UITableViewCell {

    private let bubbleView = UIView()
    private let iconImgv = UIImageView()
    private let textLab = UILabel()
    private var isPulsing = false

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopPulse()
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        bubbleView.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.10)
        bubbleView.layer.cornerRadius = 8

        iconImgv.contentMode = .scaleAspectFit
        iconImgv.tintColor = UIColor.eHex("#3D9AFF")

        textLab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        textLab.textColor = UIColor.eHex("#3D9AFF")
        textLab.numberOfLines = 1

        contentView.addSubview(bubbleView)
        bubbleView.addSubview(iconImgv)
        bubbleView.addSubview(textLab)

        iconImgv.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(10)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(14)
        }

        textLab.snp.makeConstraints { make in
            make.left.equalTo(iconImgv.snp.right).offset(6)
            make.right.equalToSuperview().offset(-10)
            make.top.equalToSuperview().offset(6)
            make.bottom.equalToSuperview().offset(-6)
        }

        bubbleView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(4)
            make.bottom.equalToSuperview().offset(-4)
            make.right.equalToSuperview().offset(-12)
            make.left.greaterThanOrEqualToSuperview().offset(104)
        }
    }

    func configure(with prompt: AIChatTurnPrompt) {
        switch prompt {
        case .readyToSpeak:
            textLab.text = R.string.localizable.youCanSpeakNow()
            iconImgv.image = UIImage(systemName: "mic.fill")
            stopPulse()
        case .listening:
            textLab.text = R.string.localizable.listening()
            iconImgv.image = UIImage(systemName: "waveform") ?? UIImage(systemName: "mic.fill")
            startPulse()
        }
    }

    private func startPulse() {
        guard !isPulsing else { return }
        isPulsing = true
        iconImgv.alpha = 0.4
        UIView.animate(withDuration: 0.7,
                       delay: 0,
                       options: [.autoreverse, .repeat, .allowUserInteraction, .beginFromCurrentState]) {
            self.iconImgv.alpha = 1.0
        }
    }

    private func stopPulse() {
        guard isPulsing else { return }
        isPulsing = false
        iconImgv.layer.removeAllAnimations()
        iconImgv.alpha = 1.0
    }
}

/// 居中提示行（时间 / 底部声明）
final class AIChatTipCell: UITableViewCell {

    private let tipLab = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        tipLab.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        tipLab.textAlignment = .center
        tipLab.numberOfLines = 0

        contentView.addSubview(tipLab)

        tipLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.bottom.equalToSuperview().offset(-8)
            make.left.right.equalToSuperview().inset(40)
        }
    }

    func configure(text: String, color: UIColor) {
        tipLab.text = text
        tipLab.textColor = color
    }
}

/// 顶部加载更多历史时的「加载中…」提示
final class AIChatLoadingMoreCell: UITableViewCell {

    private let indicatorView = UIActivityIndicatorView(style: .medium)
    private let loadingLab = UILabel()
    private let contentStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        indicatorView.color = UIColor.eHex("#000000", alpha: 0.5)
        indicatorView.startAnimating()

        loadingLab.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        loadingLab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        loadingLab.text = R.string.localizable.loading()
        loadingLab.textAlignment = .center
        loadingLab.numberOfLines = 1

        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 8
        contentStack.addArrangedSubview(indicatorView)
        contentStack.addArrangedSubview(loadingLab)

        contentView.addSubview(contentStack)

        contentStack.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(12)
            make.bottom.equalToSuperview().offset(-12)
        }
    }
}
