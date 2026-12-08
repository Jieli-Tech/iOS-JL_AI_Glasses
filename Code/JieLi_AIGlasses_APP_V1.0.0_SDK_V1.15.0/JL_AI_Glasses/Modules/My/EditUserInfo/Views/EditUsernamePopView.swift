//
//  EditUsernamePopView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit
import RswiftResources

/// 用户名编辑自定义弹窗（page_edit_username / page_edit_username_empty）
final class EditUsernamePopView: BaseView {

    // MARK: - Properties

    private let maxLength = 20
    private var onConfirm: ((String) -> Void)?

    // MARK: - UI

    private let overlay = UIView()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let inputContainer = UIView()
    private let inputField = UITextField()
    private let clearBtn = UIButton(type: .custom)
    private let countLabel = UILabel()
    private let confirmBtn = UIButton(type: .custom)

    // MARK: - Init

    override func initUI() {
        backgroundColor = .clear

        // 半透明遮罩
        overlay.backgroundColor = UIColor.eHex("#000000", alpha: 0.5)
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismiss))
        overlay.addGestureRecognizer(tap)
        addSubview(overlay)
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }

        // 白色面板
        panel.backgroundColor = .white
        panel.layer.cornerRadius = 16
        panel.clipsToBounds = true
        addSubview(panel)
        panel.snp.makeConstraints { mk in
            mk.center.equalToSuperview()
            mk.left.right.equalToSuperview().inset(36)
        }

        // 标题 "用户名"
        titleLabel.text = R.string.localizable.username()
        titleLabel.font = .systemFont(ofSize: 16, weight: .medium)
        titleLabel.textColor = UIColor.eHex("#242424")
        titleLabel.textAlignment = .center
        panel.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { mk in
            mk.top.equalToSuperview().offset(24)
            mk.centerX.equalToSuperview()
        }

        // 输入容器
        inputContainer.backgroundColor = UIColor.eHex("#F5F6FB")
        inputContainer.layer.cornerRadius = 8
        inputContainer.clipsToBounds = true
        panel.addSubview(inputContainer)
        inputContainer.snp.makeConstraints { mk in
            mk.top.equalTo(titleLabel.snp.bottom).offset(16)
            mk.left.right.equalToSuperview().inset(16)
            mk.height.equalTo(46)
        }

        // 输入框
        inputField.font = .systemFont(ofSize: 15, weight: .medium)
        inputField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        inputField.borderStyle = .none
        inputField.autocorrectionType = .no
        inputField.delegate = self
        inputContainer.addSubview(inputField)
        inputField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(12)
            mk.centerY.equalToSuperview()
        }

        // 清除按钮
        clearBtn.setImage(R.image.login_icon_delete_nol(), for: .normal)
        clearBtn.addTarget(self, action: #selector(clearInput), for: .touchUpInside)
        clearBtn.isHidden = true
        inputContainer.addSubview(clearBtn)
        clearBtn.snp.makeConstraints { mk in
            mk.left.equalTo(inputField.snp.right).offset(8)
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(20)
        }

        // 字数统计 "x/20"
        countLabel.font = .systemFont(ofSize: 12)
        countLabel.textColor = UIColor.eHex("#000000", alpha: 0.4)
        countLabel.text = "0/\(maxLength)"
        countLabel.textAlignment = .right
        inputContainer.addSubview(countLabel)
        countLabel.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-12)
            mk.centerY.equalToSuperview()
            mk.left.equalTo(clearBtn.snp.right).offset(4)
        }

        // 确定按钮
        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
        confirmBtn.setTitleColor(.white, for: .normal)
        confirmBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        confirmBtn.layer.cornerRadius = 22
        confirmBtn.clipsToBounds = true
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        panel.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.top.equalTo(inputContainer.snp.bottom).offset(20)
            mk.left.right.equalToSuperview().inset(16)
            mk.height.equalTo(44)
            mk.bottom.equalToSuperview().offset(-20)
        }

        updateConfirmButton(enabled: false)
    }

    // MARK: - Public

    func show(in parent: UIView, currentName: String, onConfirm: @escaping (String) -> Void) {
        self.onConfirm = onConfirm
        frame = parent.bounds

        if !currentName.isEmpty {
            inputField.text = currentName
            countLabel.text = "\(currentName.count)/\(maxLength)"
            updateConfirmButton(enabled: true)
        } else {
            inputField.attributedPlaceholder = NSAttributedString(
                string: R.string.localizable.pleaseEnterUsername(),
                attributes: [.foregroundColor: UIColor.eHex("#000000", alpha: 0.3)]
            )
            countLabel.text = "0/\(maxLength)"
        }

        parent.addSubview(self)
        alpha = 0
        UIView.animate(withDuration: 0.25) { self.alpha = 1 }
        inputField.becomeFirstResponder()
    }

    @objc func dismiss() {
        inputField.resignFirstResponder()
        UIView.animate(withDuration: 0.2, animations: {
            self.alpha = 0
        }) { _ in self.removeFromSuperview() }
    }

    // MARK: - Actions

    @objc private func confirmTapped() {
        guard let text = inputField.text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return }
        dismiss()
        onConfirm?(text)
    }

    @objc private func clearInput() {
        inputField.text = ""
        countLabel.text = "0/\(maxLength)"
        clearBtn.isHidden = true
        updateConfirmButton(enabled: false)
    }

    // MARK: - Helpers

    private func updateConfirmButton(enabled: Bool) {
        confirmBtn.isEnabled = enabled
        confirmBtn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: enabled ? 1.0 : 0.3)
    }
}

// MARK: - UITextFieldDelegate

extension EditUsernamePopView: UITextFieldDelegate {
    func textField(_ textField: UITextField,
                   shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        let current = (textField.text ?? "") as NSString
        let new = current.replacingCharacters(in: range, with: string)
        guard new.count <= maxLength else { return false }

        let final = new.trimmingCharacters(in: .whitespaces)
        countLabel.text = "\(new.count)/\(maxLength)"
        clearBtn.isHidden = new.isEmpty
        updateConfirmButton(enabled: !final.isEmpty)
        return true
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        confirmTapped()
        return true
    }
}
