//
//  TranslateSimuCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

class TranslateSimuCell: UITableViewCell {

    // MARK: - 颜色常量

    private static let originalColor = UIColor.eHex("#000000", alpha: 0.9)
    private static let translateCompletedColor = UIColor.eHex("#000000", alpha: 0.5)
    private static let translateInProgressColor = UIColor.eHex("#F38450")

    // MARK: - 子视图

    private let mainView = UIView()
    private let originalLab = UILabel()
    private let translateLab = UILabel()

    // MARK: - Init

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

        originalLab.numberOfLines = 0
        originalLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)

        translateLab.numberOfLines = 0
        translateLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)

        contentView.addSubview(mainView)
        mainView.addSubview(originalLab)
        mainView.addSubview(translateLab)

        mainView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview().inset(16)
            make.top.equalToSuperview().inset(8)
        }

        originalLab.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(8)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalTo(translateLab.snp.top).offset(-8)
        }

        translateLab.snp.makeConstraints { make in
            make.top.equalTo(originalLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().inset(8)
        }
    }

    // MARK: - 配置

    /// 配置 Cell 显示内容（拼接已确定 + 正在识别）
    /// - Parameters:
    ///   - completedOriginal: 已完成句子的原文拼接
    ///   - completedTranslate: 已完成句子的译文拼接
    ///   - currentOriginal: 当前正在识别的原文
    ///   - currentTranslate: 当前正在识别的译文
    ///   - isDefinite: 当前句是否已确定
    func configContent(
        completedOriginal: String,
        completedTranslate: String,
        currentOriginal: String,
        currentTranslate: String,
        isDefinite: Bool
    ) {
        // 原文：全部用同一颜色
        let fullOriginal = completedOriginal + currentOriginal
        originalLab.text = fullOriginal
        originalLab.textColor = Self.originalColor

        // 译文：已完成 + 正在识别（拼接，颜色区分）
        let fullTranslate = NSMutableAttributedString()
        if !completedTranslate.isEmpty {
            fullTranslate.append(NSAttributedString(
                string: completedTranslate,
                attributes: [.foregroundColor: Self.translateCompletedColor]
            ))
        }
        if !currentTranslate.isEmpty {
            let color = isDefinite ? Self.translateCompletedColor : Self.translateInProgressColor
            fullTranslate.append(NSAttributedString(
                string: currentTranslate,
                attributes: [.foregroundColor: color]
            ))
        }
        translateLab.attributedText = fullTranslate
    }

}
