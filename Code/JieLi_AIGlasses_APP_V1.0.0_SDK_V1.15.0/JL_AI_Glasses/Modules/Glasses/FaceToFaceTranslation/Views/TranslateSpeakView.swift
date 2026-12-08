//
//  TranslateSpeakView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import SwiftyAttributes

class TranslateSpeakView: UITableViewCell {
    private let titleLab = UILabel()
    private let pointImgv = UIImageView()
    private let mainView = UIView()
    private let originalLab = UILabel()
    private let translateLab = UILabel()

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
        mainView.backgroundColor = .eHex("#F3F4F6")
        mainView.layer.cornerRadius = 8
        mainView.layer.masksToBounds = true

        pointImgv.layer.cornerRadius = 3
        pointImgv.layer.masksToBounds = true

        titleLab.textColor = .eHex("#000000", alpha: 0.8)
        titleLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)

        originalLab.textColor = .eHex("#000000", alpha: 0.9)
        originalLab.numberOfLines = 0
        originalLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)

        translateLab.textColor = .eHex("#000000", alpha: 0.5)
        translateLab.numberOfLines = 0
        translateLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)

        contentView.addSubview(pointImgv)
        contentView.addSubview(titleLab)
        contentView.addSubview(mainView)
        mainView.addSubview(originalLab)
        mainView.addSubview(translateLab)

        pointImgv.snp.makeConstraints { make in
            make.centerY.equalTo(titleLab)
            make.left.equalToSuperview().inset(16)
            make.width.height.equalTo(6)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.right.lessThanOrEqualToSuperview().inset(16)
            make.left.equalTo(pointImgv.snp.right).offset(6)
            make.height.equalTo(20)
        }

        // 灰色气泡固定宽度，左右保留 16pt 边距，圆角 8
        mainView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(16)
            make.top.equalTo(titleLab.snp.bottom).offset(4)
            make.bottom.equalToSuperview().offset(-8)
        }

        originalLab.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(8)
            make.left.right.equalToSuperview().inset(12)
        }

        translateLab.snp.makeConstraints { make in
            make.top.equalTo(originalLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().inset(8)
        }

        updatePreferredMaxLayoutWidth()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePreferredMaxLayoutWidth()
    }

    private func updatePreferredMaxLayoutWidth() {
        let contentWidth = max(0, mainView.bounds.width - 24)
        if originalLab.preferredMaxLayoutWidth != contentWidth {
            originalLab.preferredMaxLayoutWidth = contentWidth
        }
        if translateLab.preferredMaxLayoutWidth != contentWidth {
            translateLab.preferredMaxLayoutWidth = contentWidth
        }
    }

    func configTitle(title: String, color: UIColor) {
        let att = title.withFont(UIFont.systemFont(ofSize: 13, weight: .medium)).withTextColor(.eHex("#000000", alpha: 0.8))
        titleLab.attributedText = att
        pointImgv.backgroundColor = color
    }

    func configContent(original: String, originalColor: UIColor, translate: String, translateColor: UIColor) {
        originalLab.text = original
        originalLab.textColor = originalColor
        translateLab.text = translate
        translateLab.textColor = translateColor
    }
}
