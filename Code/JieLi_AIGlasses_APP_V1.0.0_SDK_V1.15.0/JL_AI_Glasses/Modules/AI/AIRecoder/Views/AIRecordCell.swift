//
//  AIRecordCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// AI 录音记录 Cell
final class AIRecordCell: UITableViewCell {

    var onTranscribeTapped: ((AITranslateRecordItem) -> Void)?

    private var currentItem: AITranslateRecordItem?

    private let cardView: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let dateLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.37)
        return lab
    }()

    private let timeLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.37)
        return lab
    }()

    private let actionButton: InsetButton = {
        let btn = InsetButton(type: .custom)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        btn.setTitleColor(UIColor.eHex("#3D9AFF"), for: .normal)
        btn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.08)
        btn.layer.cornerRadius = 16
        btn.contentInset = UIEdgeInsets(top: 2, left: 11, bottom: 3, right: 11)
        return btn
    }()

    private let statusIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.image = R.image.icon_sucess_28()
        return imgv
    }()

    private let transcribeIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        // 与系统 UIActivityIndicatorView 默认灰黑色保持一致
        indicator.color = UIColor.eHex("#8E8E93")
        indicator.hidesWhenStopped = true
        return indicator
    }()

    private let selectImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.isHidden = true
        return imgv
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear

        contentView.addSubview(cardView)
        cardView.addSubview(titleLabel)
        cardView.addSubview(dateLabel)
        cardView.addSubview(timeLabel)
        cardView.addSubview(actionButton)
        cardView.addSubview(statusIcon)
        cardView.addSubview(transcribeIndicator)
        cardView.addSubview(selectImgv)

        cardView.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.bottom.equalToSuperview().offset(-12)
            make.height.equalTo(80)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(18)
            make.left.equalToSuperview().offset(12)
        }

        dateLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(4)
            make.left.equalTo(titleLabel)
        }

        timeLabel.snp.makeConstraints { make in
            make.centerY.equalTo(dateLabel)
            make.left.equalTo(dateLabel.snp.right).offset(6)
        }

        actionButton.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-16)
        }

        statusIcon.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-16)
            make.width.height.equalTo(28)
        }

        transcribeIndicator.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-16)
            make.width.height.equalTo(24)
        }

        selectImgv.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-16)
            make.width.height.equalTo(24)
        }

        actionButton.addTarget(self, action: #selector(transcribeTapped), for: .touchUpInside)
    }

    func configure(with item: AITranslateRecordItem, isEditing: Bool, isSelected: Bool, isTranscribing: Bool) {
        currentItem = item
        titleLabel.text = item.title
        dateLabel.text = item.date
        timeLabel.text = item.time

        if isEditing {
            actionButton.isHidden = true
            statusIcon.isHidden = true
            transcribeIndicator.stopAnimating()
            selectImgv.isHidden = false
            selectImgv.image = isSelected ? R.image.login_icon_choose_sel() : R.image.login_choose_nor()
            return
        }

        selectImgv.isHidden = true
        let showButton = item.type == .onSite && !item.isTranscribed && !isTranscribing
        actionButton.isHidden = !showButton
        statusIcon.isHidden = showButton || isTranscribing

        if isTranscribing {
            transcribeIndicator.startAnimating()
        } else {
            transcribeIndicator.stopAnimating()
        }

        if showButton {
            actionButton.setTitle(R.string.localizable.transcribe(), for: .normal)
        }
    }

    @objc private func transcribeTapped() {
        guard let currentItem = currentItem else { return }
        onTranscribeTapped?(currentItem)
    }
}
