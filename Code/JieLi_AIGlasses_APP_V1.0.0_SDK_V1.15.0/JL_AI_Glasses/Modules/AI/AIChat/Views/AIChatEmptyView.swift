//
//  AIChatEmptyView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// AI 对话空状态视图
final class AIChatEmptyView: UIView {

    private let imageView = UIImageView()
    private let titleLab = UILabel()
    private let subtitleLab = UILabel()
    private let chipsStack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        imageView.image = R.image.aitalk_img_empty()
        imageView.contentMode = .scaleAspectFit

        titleLab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        titleLab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        titleLab.text = R.string.localizable.noChatHistoryYet()
        titleLab.textAlignment = .center

        subtitleLab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        subtitleLab.textColor = UIColor.eHex("#000000", alpha: 0.4)
        subtitleLab.text = R.string.localizable.putOnYourGlassesAndTalkToXiaojieAI()
        subtitleLab.textAlignment = .center

        chipsStack.axis = .vertical
        chipsStack.alignment = .center
        chipsStack.spacing = 8

        let suggestions: [(String, UIColor)] = [
            (R.string.localizable.howIsTheWeatherToday(), UIColor.eHex("#3D9AFF")),
            (R.string.localizable.whatPlantIsInFrontOfMe(), UIColor.eHex("#000000", alpha: 0.5)),
            (R.string.localizable.playASongByJJLin(), UIColor.eHex("#000000", alpha: 0.5)),
            (R.string.localizable.tellMeAJoke(), UIColor.eHex("#000000", alpha: 0.5)),
            (R.string.localizable.whatIsInTheForest(), UIColor.eHex("#000000", alpha: 0.5))
        ]
        suggestions.forEach { item in
            chipsStack.addArrangedSubview(makeChip(text: item.0, textColor: item.1))
        }

        addSubview(imageView)
        addSubview(titleLab)
        addSubview(subtitleLab)
        addSubview(chipsStack)

        imageView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(48)
            make.centerX.equalToSuperview()
            make.width.equalTo(144)
            make.height.equalTo(151)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(20)
            make.left.right.equalToSuperview().inset(40)
        }

        subtitleLab.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(40)
        }

        chipsStack.snp.makeConstraints { make in
            make.top.equalTo(subtitleLab.snp.bottom).offset(20)
            make.centerX.equalToSuperview()
            make.bottom.lessThanOrEqualToSuperview().offset(-20)
        }
    }

    private func makeChip(text: String, textColor: UIColor) -> UIView {
        let chip = AIChatSuggestionChip()
        chip.configure(text: text, textColor: textColor)
        return chip
    }
}

/// 空状态下的圆角建议标签
private final class AIChatSuggestionChip: UIView {

    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.eHex("#FFFFFF")
        layer.cornerRadius = 8
        layer.masksToBounds = true

        label.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center

        addSubview(label)
        label.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.bottom.equalToSuperview().offset(-8)
            make.left.equalToSuperview().offset(12)
            make.right.equalToSuperview().offset(-12)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(text: String, textColor: UIColor) {
        label.text = text
        label.textColor = textColor
    }

    override var intrinsicContentSize: CGSize {
        let labelSize = label.intrinsicContentSize
        return CGSize(width: labelSize.width + 24, height: labelSize.height + 16)
    }
}
