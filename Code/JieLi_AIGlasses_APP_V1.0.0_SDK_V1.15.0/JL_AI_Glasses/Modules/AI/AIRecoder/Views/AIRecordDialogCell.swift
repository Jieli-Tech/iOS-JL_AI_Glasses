//
//  AIRecordDialogCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit

/// 录音转写对话列表 Cell
final class AIRecordDialogCell: UITableViewCell {

    private let speakerDotView: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 3
        v.layer.masksToBounds = true
        return v
    }()

    private let speakerLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.8)
        return lab
    }()

    private let bubbleView: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let originalLabel: UILabel = {
        let lab = UILabel()
        lab.numberOfLines = 0
        lab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let translateLabel: UILabel = {
        let lab = UILabel()
        lab.numberOfLines = 0
        lab.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        return lab
    }()

    private let textStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill
        stack.distribution = .fill
        return stack
    }()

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
        contentView.backgroundColor = .clear
        selectionStyle = .none

        contentView.addSubview(speakerDotView)
        contentView.addSubview(speakerLabel)
        contentView.addSubview(bubbleView)
        bubbleView.addSubview(textStackView)
        textStackView.addArrangedSubview(originalLabel)
        textStackView.addArrangedSubview(translateLabel)

        speakerDotView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(6)
        }

        speakerLabel.snp.makeConstraints { make in
            make.centerY.equalTo(speakerDotView)
            make.left.equalTo(speakerDotView.snp.right).offset(6)
            make.height.equalTo(20)
        }

        bubbleView.snp.makeConstraints { make in
            make.top.equalTo(speakerLabel.snp.bottom).offset(4)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-8)
        }

        textStackView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalToSuperview().offset(12)
            make.right.equalToSuperview().offset(-12)
            make.bottom.equalToSuperview().offset(-8)
        }
    }

    func configure(with model: AIRecordDialogCellModel) {
        speakerDotView.backgroundColor = model.speakerColor
        speakerLabel.text = model.speakerTitle
        speakerLabel.textColor = model.speakerColor
        originalLabel.text = model.original
        translateLabel.text = model.translate
        translateLabel.isHidden = !model.hasTranslation

        if model.isHighlighted {
            bubbleView.backgroundColor = UIColor.eHex("#F89514", alpha: 0.10)
            originalLabel.textColor = UIColor.eHex("#F89514")
            translateLabel.textColor = UIColor.eHex("#F89514")
        } else {
            bubbleView.backgroundColor = UIColor.eHex("#F3F4F6")
            originalLabel.textColor = UIColor.eHex("#000000", alpha: 0.9)
            translateLabel.textColor = UIColor.eHex("#000000", alpha: 0.5)
        }
    }
}
