//
//  AIRecordRenameView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 录音重命名弹窗
final class AIRecordRenameView: BaseView {

    var onConfirm: ((String) -> Void)?

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let cardView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#FFFFFF")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.rename()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    private let textField: UITextField = {
        let field = UITextField()
        field.backgroundColor = UIColor.eHex("#F3F3F3")
        field.layer.cornerRadius = 4
        field.layer.masksToBounds = true
        field.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        field.textColor = UIColor.eHex("#000000", alpha: 0.9)
        field.clearButtonMode = .whileEditing
        field.returnKeyType = .done
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        return field
    }()

    private let confirmButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.confirm(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 20
        btn.layer.masksToBounds = true
        return btn
    }()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(bgView)
        addSubview(cardView)
        cardView.addSubview(titleLabel)
        cardView.addSubview(textField)
        cardView.addSubview(confirmButton)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(209)
            make.centerX.equalToSuperview()
            make.width.equalTo(311)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(26)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }

        textField.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.height.equalTo(46)
        }

        confirmButton.snp.makeConstraints { make in
            make.top.equalTo(textField.snp.bottom).offset(24)
            make.centerX.equalToSuperview()
            make.width.equalTo(247)
            make.height.equalTo(40)
            make.bottom.equalToSuperview().offset(-24)
        }

        let bgTap = UITapGestureRecognizer(target: self, action: #selector(bgTapped))
        bgView.addGestureRecognizer(bgTap)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        textField.delegate = self
    }

    func show(currentTitle: String) {
        guard let window = AppDelegate.getKeyWindow() else { return }
        frame = window.bounds
        window.addSubview(self)

        textField.text = currentTitle
        textField.placeholder = currentTitle

        alpha = 0
        cardView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.cardView.transform = .identity
        }
        textField.becomeFirstResponder()
    }

    private func dismiss() {
        textField.resignFirstResponder()
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.alpha = 0
            self.cardView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    @objc private func bgTapped() {
        dismiss()
    }

    @objc private func confirmTapped() {
        let newTitle = textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        dismiss()
        onConfirm?(newTitle)
    }
}

// MARK: - UITextFieldDelegate

extension AIRecordRenameView: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        confirmTapped()
        return true
    }
}
