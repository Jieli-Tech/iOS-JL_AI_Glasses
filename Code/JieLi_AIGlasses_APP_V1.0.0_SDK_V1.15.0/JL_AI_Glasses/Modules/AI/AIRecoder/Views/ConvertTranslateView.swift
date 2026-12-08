//
//  ConvertTranslateView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import SnapKit
import UIKit

/// 音频转写源语言
enum ConvertAudioLanguage: Int, CaseIterable {
    case chinese
    case english
    case cantonese
    case japanese
    case korean
    case auto

    var title: String {
        switch self {
        case .chinese:
            return R.string.localizable.chinese()
        case .english:
            return R.string.localizable.english()
        case .cantonese:
            return R.string.localizable.cantonese()
        case .japanese:
            return R.string.localizable.japanese()
        case .korean:
            return R.string.localizable.korean()
        case .auto:
            return R.string.localizable.auto()
        }
    }
}

/// 翻译目标语言
enum ConvertTranslateLanguage: Int, CaseIterable {
    case chinese
    case english
    case japanese
    case korean
    case german
    case french
    case russian

    var title: String {
        switch self {
        case .chinese:
            return R.string.localizable.chinese()
        case .english:
            return R.string.localizable.english()
        case .japanese:
            return R.string.localizable.japanese()
        case .korean:
            return R.string.localizable.korean()
        case .german:
            return R.string.localizable.german()
        case .french:
            return R.string.localizable.french()
        case .russian:
            return R.string.localizable.russian()
        }
    }
}

/// 转写并翻译配置
struct ConvertTranslateConfig {
    let audioLanguage: ConvertAudioLanguage
    let translateEnabled: Bool
    let targetLanguage: ConvertTranslateLanguage
}

/// 转文字选择弹窗
final class ConvertTranslateView: BaseView {

    var onClose: (() -> Void)?
    var onSubmit: ((ConvertTranslateConfig) -> Void)?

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

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.transcribe()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    private let closeButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        return btn
    }()

    private let audioLanguageTipLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.selectAudioLanguage()
        lab.font = UIFont(name: "PingFangSC-Regular", size: 11) ?? .systemFont(ofSize: 11)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        return lab
    }()

    private let languageGridStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.distribution = .fill
        return stack
    }()

    private let switchTitleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.translateTranscriptionContent()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let translateSwitch: UISwitch = {
        let sw = UISwitch()
        sw.onTintColor = UIColor.eHex("#3D9AFF")
        sw.thumbTintColor = .white
        sw.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        return sw
    }()

    private let translateRow: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()

    private let translateTitleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.translateAudioTo()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let translateSourceLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    private let translateTargetLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    private let translateArrowImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_arrow_gray()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let submitButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.submitTranscriptionAndTranslation(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 22
        btn.layer.masksToBounds = true
        return btn
    }()

    private var audioLanguageButtons: [UIButton] = []
    private var selectedAudioLanguage: ConvertAudioLanguage = .chinese
    private var selectedTargetLanguage: ConvertTranslateLanguage = .english
    private var isTranslateEnabled = false

    private var submitTopToTranslateConstraint: Constraint?
    private var submitTopToSwitchConstraint: Constraint?

    override func initUI() {
        backgroundColor = .clear
        setupViews()
        setupConstraints()
        setupActions()
        refreshAudioLanguageButtons()
        updateTranslateRowVisibility(animated: false)
        updateTranslateAvailability()
    }

    private func setupViews() {
        addSubview(bgView)
        addSubview(containerView)

        containerView.addSubview(titleLabel)
        containerView.addSubview(closeButton)
        containerView.addSubview(audioLanguageTipLabel)
        containerView.addSubview(languageGridStack)
        containerView.addSubview(switchTitleLabel)
        containerView.addSubview(translateSwitch)
        containerView.addSubview(translateRow)
        translateRow.addSubview(translateTitleLabel)
        translateRow.addSubview(translateSourceLabel)
        translateRow.addSubview(translateArrowImageView)
        translateRow.addSubview(translateTargetLabel)
        containerView.addSubview(submitButton)

        let languages = ConvertAudioLanguage.allCases
        let rows = stride(from: 0, to: languages.count, by: 3).map {
            Array(languages[$0 ..< min($0 + 3, languages.count)])
        }

        for rowLanguages in rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = 9
            rowStack.distribution = .fillEqually
            languageGridStack.addArrangedSubview(rowStack)

            for language in rowLanguages {
                let button = UIButton(type: .custom)
                button.setTitle(language.title, for: .normal)
                button.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
                button.layer.cornerRadius = 8
                button.layer.masksToBounds = true
                button.tag = language.rawValue
                button.addTarget(self, action: #selector(audioLanguageTapped(_:)), for: .touchUpInside)
                rowStack.addArrangedSubview(button)
                audioLanguageButtons.append(button)
            }
        }
    }

    private func setupConstraints() {
        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalTo(titleLabel)
            make.width.height.equalTo(16)
        }

        audioLanguageTipLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
            make.left.equalToSuperview().offset(20)
        }

        languageGridStack.snp.makeConstraints { make in
            make.top.equalTo(audioLanguageTipLabel.snp.bottom).offset(10)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-12)
        }

        for rowStack in languageGridStack.arrangedSubviews {
            guard let rowStack = rowStack as? UIStackView else { continue }
            rowStack.snp.makeConstraints { make in
                make.height.equalTo(38)
            }
        }

        switchTitleLabel.snp.makeConstraints { make in
            make.top.equalTo(languageGridStack.snp.bottom).offset(28)
            make.left.equalToSuperview().offset(20)
        }

        translateSwitch.snp.makeConstraints { make in
            make.centerY.equalTo(switchTitleLabel)
            make.right.equalToSuperview().offset(-12)
        }

        translateRow.snp.makeConstraints { make in
            make.top.equalTo(switchTitleLabel.snp.bottom).offset(30)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(21)
        }

        translateTitleLabel.snp.makeConstraints { make in
            make.left.centerY.equalToSuperview()
        }

        translateTargetLabel.snp.makeConstraints { make in
            make.right.centerY.equalToSuperview()
        }

        translateArrowImageView.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalTo(translateTargetLabel.snp.left)
            make.width.height.equalTo(16)
        }

        translateSourceLabel.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalTo(translateArrowImageView.snp.left)
            make.left.greaterThanOrEqualTo(translateTitleLabel.snp.right).offset(8)
        }

        submitButton.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(44)
            make.bottom.equalTo(containerView.safeAreaLayoutGuide.snp.bottom).offset(-8)
            submitTopToTranslateConstraint = make.top.equalTo(translateRow.snp.bottom).offset(43).constraint
            submitTopToSwitchConstraint = make.top.equalTo(switchTitleLabel.snp.bottom).offset(43).constraint
        }
    }

    private func setupActions() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        bgView.addGestureRecognizer(tap)
        bgView.isUserInteractionEnabled = true

        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        translateSwitch.addTarget(self, action: #selector(translateSwitchChanged(_:)), for: .valueChanged)
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)

        let translateRowTap = UITapGestureRecognizer(target: self, action: #selector(translateRowTapped))
        translateRow.addGestureRecognizer(translateRowTap)
        translateRow.isUserInteractionEnabled = true
    }

    // MARK: - 状态刷新

    private func refreshAudioLanguageButtons() {
        for button in audioLanguageButtons {
            let isSelected = button.tag == selectedAudioLanguage.rawValue
            button.backgroundColor = isSelected ? UIColor.eHex("#3D9AFF") : UIColor.eHex("#F3F4F6")
            button.setTitleColor(isSelected ? UIColor.eHex("#FFFFFF", alpha: 0.9) : UIColor.eHex("#000000", alpha: 0.9), for: .normal)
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

    private func defaultTargetLanguage(for source: ConvertAudioLanguage) -> ConvertTranslateLanguage {
        return source == .english ? .chinese : .english
    }

    private func updateTranslateValue() {
        translateSourceLabel.text = selectedAudioLanguage.title
        translateTargetLabel.text = selectedTargetLanguage.title
    }

    private func updateTranslateRowVisibility(animated: Bool) {
        translateRow.isHidden = !isTranslateEnabled

        if isTranslateEnabled {
            submitTopToSwitchConstraint?.deactivate()
            submitTopToTranslateConstraint?.activate()
            updateTranslateValue()
        } else {
            submitTopToTranslateConstraint?.deactivate()
            submitTopToSwitchConstraint?.activate()
        }

        guard animated else { return }
        UIView.animate(withDuration: 0.25) {
            self.layoutIfNeeded()
        }
    }

    /// auto 语言时禁用翻译开关（并关闭已开启的翻译）
    private func updateTranslateAvailability() {
        let isAuto = selectedAudioLanguage == .auto
        translateSwitch.isEnabled = !isAuto
        if isAuto && isTranslateEnabled {
            isTranslateEnabled = false
            translateSwitch.setOn(false, animated: true)
            updateTranslateRowVisibility(animated: true)
        }
    }

    // MARK: - 事件

    @objc private func backgroundTapped() {
        dismiss()
        onClose?()
    }

    @objc private func closeTapped() {
        dismiss()
        onClose?()
    }

    @objc private func audioLanguageTapped(_ sender: UIButton) {
        guard let language = ConvertAudioLanguage(rawValue: sender.tag) else { return }
        selectedAudioLanguage = language
        refreshAudioLanguageButtons()
        updateTranslateAvailability()

        if isTranslateEnabled {
            if selectedTargetLanguage == excludedTargetLanguage(for: language) {
                selectedTargetLanguage = defaultTargetLanguage(for: language)
            }
            updateTranslateValue()
        }

        JLLogManager.logLevel(.DEBUG, content: "[ConvertTranslateView] 选择音频语言: \(language.title)")
    }

    @objc private func translateSwitchChanged(_ sender: UISwitch) {
        isTranslateEnabled = sender.isOn
        if isTranslateEnabled {
            selectedTargetLanguage = defaultTargetLanguage(for: selectedAudioLanguage)
        }
        updateTranslateRowVisibility(animated: true)
    }

    @objc private func translateRowTapped() {
        let picker = ConvertTranslateLanguageSelectView()
        picker.sourceLanguage = selectedAudioLanguage
        picker.selectedLanguage = selectedTargetLanguage
        picker.onSelectLanguage = { [weak self] language in
            self?.selectedTargetLanguage = language
            self?.updateTranslateValue()
        }
        picker.show()
    }

    @objc private func submitTapped() {
        let config = ConvertTranslateConfig(
            audioLanguage: selectedAudioLanguage,
            translateEnabled: isTranslateEnabled,
            targetLanguage: selectedTargetLanguage
        )
        dismiss()
        onSubmit?(config)
    }

    // MARK: - 公开方法

    func show() {
        guard let window = AppDelegate.getKeyWindow() else {
            JLLogManager.logLevel(.DEBUG, content: "ConvertTranslateView: keyWindow 不可用")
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
