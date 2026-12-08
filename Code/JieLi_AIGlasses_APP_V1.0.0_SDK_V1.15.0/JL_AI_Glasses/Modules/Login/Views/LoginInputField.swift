//
//  LoginInputField.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RxCocoa
import RxSwift
import SnapKit
import UIKit
import RswiftResources

enum LoginInputType { case mobile; case password }

final class LoginInputField: BaseView {

    /// 密码最大长度限制
    static let passwordMaxLength = 13

    let textField = UITextField()
    private let leftLabel = UILabel()
    private let separatorLine = UIView()
    private let toggleBtn = UIButton(type: .custom)
    private let inputType: LoginInputType
    private var secureVisible = false

    var text: ControlProperty<String?> { textField.rx.text }

    init(type: LoginInputType) { self.inputType = type; super.init(frame: .zero) }
    override init() { self.inputType = .mobile; super.init(frame: .zero) }

    override func initUI() {
        let container = UIView()
        container.backgroundColor = UIColor.eHex("#F5F6FB")
        container.layer.cornerRadius = 10; container.clipsToBounds = true
        addSubview(container)
        container.snp.makeConstraints { $0.edges.equalToSuperview(); $0.height.equalTo(52) }

        leftLabel.font = .systemFont(ofSize: 15, weight: .medium)
        leftLabel.textColor = UIColor.eHex("#000000", alpha: 0.9)
        container.addSubview(leftLabel)

        separatorLine.backgroundColor = UIColor.eHex("#000000", alpha: 0.1)
        container.addSubview(separatorLine)

        textField.font = .systemFont(ofSize: 15, weight: .medium)
        textField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        textField.borderStyle = .none; textField.clearButtonMode = .whileEditing
        textField.autocorrectionType = .no
        textField.delegate = self
        let phColor = UIColor.eHex("#000000", alpha: 0.2)
        container.addSubview(textField)

        if inputType == .mobile {
            textField.keyboardType = .numberPad
            textField.attributedPlaceholder = NSAttributedString(string: R.string.localizable.pleaseEnterMobileNumber(), attributes: [.foregroundColor: phColor])
            leftLabel.text = "+86"
            separatorLine.isHidden = false
            leftLabel.snp.makeConstraints { $0.left.equalToSuperview().offset(12); $0.width.equalTo(36);
                $0.centerY.equalToSuperview() }
            separatorLine.snp.makeConstraints { $0.left.equalTo(leftLabel.snp.right).offset(12); $0.centerY.equalToSuperview(); $0.width.equalTo(1); $0.height.equalTo(21) }
            textField.snp.makeConstraints { $0.left.equalTo(separatorLine.snp.right).offset(12); $0.right.equalToSuperview().offset(-16); $0.top.bottom.equalToSuperview() }
        } else {
            textField.isSecureTextEntry = true; textField.keyboardType = .asciiCapable
            textField.attributedPlaceholder = NSAttributedString(string: R.string.localizable.pleaseEnterPassword(), attributes: [.foregroundColor: phColor])
            leftLabel.text = ""; separatorLine.isHidden = true
            toggleBtn.setImage(R.image.login_icon_close_nor(), for: .normal)
            toggleBtn.addTarget(self, action: #selector(toggleSecure), for: .touchUpInside)
            container.addSubview(toggleBtn)
            leftLabel.snp.makeConstraints { $0.left.equalToSuperview().offset(16); $0.width.equalTo(0); $0.centerY.equalToSuperview() }
            textField.snp.makeConstraints { $0.left.equalToSuperview().offset(16); $0.top.bottom.equalToSuperview() }
            toggleBtn.snp.makeConstraints { $0.left.equalTo(textField.snp.right).offset(8); $0.right.equalToSuperview().offset(-16); $0.centerY.equalToSuperview(); $0.width.height.equalTo(20) }
        }
    }

    @objc private func toggleSecure() {
        secureVisible.toggle()
        textField.isSecureTextEntry = !secureVisible
        toggleBtn.setImage(secureVisible ? R.image.login_icon_open_nor() : R.image.login_icon_close_nor(), for: .normal)
    }

    func clear() { textField.text = "" }
    func focus() { textField.becomeFirstResponder() }
}

// MARK: - UITextFieldDelegate

extension LoginInputField: UITextFieldDelegate {

    /// 手机号仅允许数字且最长 11 位，密码最长 13 位
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        let current = (textField.text ?? "") as NSString
        let newText = current.replacingCharacters(in: range, with: string)
        switch inputType {
        case .mobile:
            // 输入与粘贴的内容都必须为纯数字，避免出现非数字字符
            guard string.isEmpty || MobileNumberValidator.sanitize(string) == string else { return false }
            return newText.count <= MobileNumberValidator.length
        case .password:
            return newText.count <= Self.passwordMaxLength
        }
    }
}
