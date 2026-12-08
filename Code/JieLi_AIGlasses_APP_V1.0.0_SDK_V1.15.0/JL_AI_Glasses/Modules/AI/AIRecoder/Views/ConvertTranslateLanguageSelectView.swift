//
//  ConvertTranslateLanguageSelectView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import SnapKit
import UIKit

/// 翻译语言选择弹窗
final class ConvertTranslateLanguageSelectView: BaseView {

    var sourceLanguage: ConvertAudioLanguage = .chinese
    var selectedLanguage: ConvertTranslateLanguage = .english
    var onSelectLanguage: ((ConvertTranslateLanguage) -> Void)?
    var onDismiss: (() -> Void)?

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let containerView: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 16
        v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        v.layer.masksToBounds = true
        return v
    }()

    private let backButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_return(), for: .normal)
        return btn
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.translationLanguage()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    private let optionsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.distribution = .fill
        return stack
    }()

    private let confirmButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.confirm(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 22
        btn.layer.masksToBounds = true
        return btn
    }()

    private var optionRows: [LanguageOptionRow] = []

    override func initUI() {
        backgroundColor = .clear
        setupViews()
        setupConstraints()
        setupActions()
    }

    private func setupViews() {
        addSubview(bgView)
        addSubview(containerView)

        containerView.addSubview(backButton)
        containerView.addSubview(titleLabel)
        containerView.addSubview(optionsStack)
        containerView.addSubview(confirmButton)
    }

    private func rebuildOptions() {
        for view in optionsStack.arrangedSubviews {
            optionsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        optionRows.removeAll()

        let languages = ConvertTranslateLanguage.allCases.filter { language in
            language != excludedTargetLanguage(for: sourceLanguage)
        }

        for language in languages {
            let row = LanguageOptionRow(sourceTitle: sourceLanguage.title, targetLanguage: language)
            row.onTap = { [weak self] in
                self?.selectLanguage(language)
            }
            optionsStack.addArrangedSubview(row)
            row.snp.makeConstraints { make in
                make.height.equalTo(34)
            }
            optionRows.append(row)
        }
    }

    private func excludedTargetLanguage(for source: ConvertAudioLanguage) -> ConvertTranslateLanguage? {
        switch source {
        case .chinese:
            return .chinese
        case .english:
            return .english
        case .japanese:
            return .japanese
        case .korean:
            return .korean
        case .cantonese, .auto:
            return nil
        }
    }

    private func setupConstraints() {
        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        backButton.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(20)
            make.centerY.equalTo(titleLabel)
            make.width.height.equalTo(24)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(23)
            make.centerX.equalToSuperview()
        }

        optionsStack.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(31)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-12)
        }

        confirmButton.snp.makeConstraints { make in
            make.top.equalTo(optionsStack.snp.bottom).offset(41)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(44)
            make.bottom.equalTo(containerView.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }
    }

    private func setupActions() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        bgView.addGestureRecognizer(tap)
        bgView.isUserInteractionEnabled = true

        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
    }

    private func selectLanguage(_ language: ConvertTranslateLanguage) {
        selectedLanguage = language
        refreshSelection()
    }

    private func refreshSelection() {
        for row in optionRows {
            row.isSelected = row.targetLanguage == selectedLanguage
        }
    }

    // MARK: - 事件

    @objc private func backgroundTapped() {
        dismiss()
        onDismiss?()
    }

    @objc private func backTapped() {
        dismiss()
        onDismiss?()
    }

    @objc private func confirmTapped() {
        JLLogManager.logLevel(.DEBUG, content: "[ConvertTranslateLanguageSelectView] 选择翻译语言: \(sourceLanguage.title) -> \(selectedLanguage.title)")
        dismiss()
        onSelectLanguage?(selectedLanguage)
    }

    // MARK: - 公开方法

    func show() {
        rebuildOptions()
        refreshSelection()

        guard let window = AppDelegate.getKeyWindow() else {
            JLLogManager.logLevel(.DEBUG, content: "ConvertTranslateLanguageSelectView: keyWindow 不可用")
            return
        }
        window.addSubview(self)
        snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        layoutIfNeeded()
        let height = containerView.frame.height
        containerView.transform = CGAffineTransform(translationX: 0, y: height)
        bgView.alpha = 0

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.bgView.alpha = 1
            self.containerView.transform = .identity
        }
    }

    private func dismiss() {
        let height = containerView.frame.height
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseIn) {
            self.bgView.alpha = 0
            self.containerView.transform = CGAffineTransform(translationX: 0, y: height)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}

private final class LanguageOptionRow: UIControl {

    let targetLanguage: ConvertTranslateLanguage
    var onTap: (() -> Void)?

    private let sourceLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let arrowImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let targetLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let checkImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_choose()
        imgv.contentMode = .scaleAspectFit
        imgv.isHidden = true
        return imgv
    }()

    override var isSelected: Bool {
        didSet {
            updateStyle()
        }
    }

    init(sourceTitle: String, targetLanguage: ConvertTranslateLanguage) {
        self.targetLanguage = targetLanguage
        super.init(frame: .zero)
        sourceLabel.text = sourceTitle
        targetLabel.text = targetLanguage.title
        setupUI()
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        updateStyle()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear

        addSubview(sourceLabel)
        addSubview(arrowImageView)
        addSubview(targetLabel)
        addSubview(checkImageView)

        sourceLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
        }

        arrowImageView.snp.makeConstraints { make in
            make.left.equalTo(sourceLabel.snp.right)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        targetLabel.snp.makeConstraints { make in
            make.left.equalTo(arrowImageView.snp.right)
            make.centerY.equalToSuperview()
            make.right.lessThanOrEqualTo(checkImageView.snp.left).offset(-8)
        }

        checkImageView.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }
    }

    private func updateStyle() {
        let textColor = isSelected ? UIColor.eHex("#3D9AFF") : UIColor.eHex("#000000", alpha: 0.9)
        sourceLabel.textColor = textColor
        targetLabel.textColor = textColor
        arrowImageView.image = isSelected ? R.image.icon_arrow_blue() : R.image.icon_arrow_black()
        checkImageView.isHidden = !isSelected
    }

    @objc private func handleTap() {
        onTap?()
    }
}
