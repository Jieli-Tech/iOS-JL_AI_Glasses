//
//  AITranslateHistoryCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// AI 翻译历史会话 Cell
final class AITranslateHistoryCell: UITableViewCell {

    private let cardView = UIView()
    private let selectImgv = UIImageView()
    private let iconImgv = UIImageView()
    private let typeLab = UILabel()
    private let timeLab = UILabel()
    private let sourceLab = UILabel()
    private let targetLab = UILabel()

    private var timeRightConstraint: Constraint?
    private var sourceRightConstraint: Constraint?
    private var targetRightConstraint: Constraint?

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

        cardView.backgroundColor = UIColor.eHex("#FFFFFF")
        cardView.layer.cornerRadius = 8
        cardView.layer.masksToBounds = true

        selectImgv.isHidden = true
        selectImgv.contentMode = .scaleAspectFit

        contentView.addSubview(cardView)
        cardView.addSubview(selectImgv)

        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.bottom.equalToSuperview().offset(-11)
        }

        selectImgv.snp.makeConstraints { make in
            make.centerY.equalTo(cardView)
            make.right.equalToSuperview().offset(-16)
            make.width.height.equalTo(24)
        }

        typeLab.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        typeLab.textColor = UIColor.eHex("#000000", alpha: 0.5)

        timeLab.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        timeLab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        timeLab.textAlignment = .center

        sourceLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        sourceLab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        sourceLab.numberOfLines = 1
        sourceLab.lineBreakMode = .byTruncatingTail

        targetLab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        targetLab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        targetLab.numberOfLines = 1
        targetLab.lineBreakMode = .byTruncatingTail

        cardView.addSubview(iconImgv)
        cardView.addSubview(typeLab)
        cardView.addSubview(timeLab)
        cardView.addSubview(sourceLab)
        cardView.addSubview(targetLab)

        iconImgv.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(9)
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(16)
        }

        typeLab.snp.makeConstraints { make in
            make.centerY.equalTo(iconImgv)
            make.left.equalTo(iconImgv.snp.right).offset(4)
        }

        timeLab.snp.makeConstraints { make in
            make.centerY.equalTo(iconImgv)
            timeRightConstraint = make.right.equalToSuperview().offset(-12).constraint
        }

        sourceLab.snp.makeConstraints { make in
            make.top.equalTo(iconImgv.snp.bottom).offset(4)
            make.left.equalToSuperview().offset(16)
            sourceRightConstraint = make.right.equalToSuperview().offset(-16).constraint
        }

        targetLab.snp.makeConstraints { make in
            make.top.equalTo(sourceLab.snp.bottom).offset(4)
            make.left.equalToSuperview().offset(16)
            targetRightConstraint = make.right.equalToSuperview().offset(-16).constraint
            make.bottom.equalToSuperview().offset(-11)
        }
    }

    func configure(with item: AITranslateHistoryItem, isEditing: Bool, isSelected: Bool) {
        if item.type == .faceToFace {
            iconImgv.image = R.image.icon_facetoface_16()
            typeLab.text = R.string.localizable.faceToFaceTranslation()
        } else {
            iconImgv.image = R.image.icon_chuanyi_16()
            typeLab.text = R.string.localizable.simultaneousInterpretation()
        }
        timeLab.text = Self.dateFormatter.string(from: item.createdAt)
        sourceLab.text = item.sourcePreview
        targetLab.text = item.targetPreview

        selectImgv.isHidden = !isEditing
        selectImgv.image = isSelected ? R.image.login_icon_choose_sel() : R.image.login_choose_nor()

        let timeRightOffset = isEditing ? -44.0 : -12.0
        timeRightConstraint?.update(offset: timeRightOffset)

        let contentRightOffset = isEditing ? -44.0 : -16.0
        sourceRightConstraint?.update(offset: contentRightOffset)
        targetRightConstraint?.update(offset: contentRightOffset)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter
    }()
}
