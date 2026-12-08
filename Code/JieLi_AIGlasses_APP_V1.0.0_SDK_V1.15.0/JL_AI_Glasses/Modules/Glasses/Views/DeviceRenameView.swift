//
//  DeviceRenameView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import Toast_Swift
import JL_BLEKit

final class DeviceRenameView: BaseView {
    private let maxNameLength = 15
    private var currentName = ""
    private var deviceUUID: String?
    private var confirmObserver: NSObjectProtocol?

    var onRenameSuccess: (() -> Void)?

    private let overlayView: UIControl = {
        let view = UIControl()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let dialogView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 16)
            ?? UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        label.text = R.string.localizable.changeGlassesName()
        return label
    }()

    private let inputContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F3F3F3")
        view.layer.cornerRadius = 4
        return view
    }()

    private let nameTextField: UITextField = {
        let field = UITextField()
        field.font = UIFont(name: "PingFangSC-Medium", size: 14)
            ?? UIFont.systemFont(ofSize: 14, weight: .medium)
        field.textColor = .eHex("#000000", alpha: 0.9)
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        field.autocorrectionType = .no
        return field
    }()

    private let countLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
            ?? UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.5)
        label.textAlignment = .center
        return label
    }()

    private let confirmButton: UIButton = {
        let button = UIButton(type: .system)
        button.backgroundColor = .eHex("#3D9AFF")
        button.layer.cornerRadius = 22
        button.setTitle(R.string.localizable.confirm(), for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont(
            name: "PingFangSC-Medium", size: 16
        ) ?? UIFont.systemFont(ofSize: 16, weight: .medium)
        return button
    }()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        addSubview(overlayView)
        addSubview(dialogView)
        dialogView.addSubview(titleLabel)
        dialogView.addSubview(inputContainer)
        inputContainer.addSubview(nameTextField)
        inputContainer.addSubview(countLabel)
        dialogView.addSubview(confirmButton)
        overlayView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }
        dialogView.snp.makeConstraints {
            $0.centerY.equalToSuperview().offset(-60)
            $0.left.right.equalToSuperview().inset(32)
        }
        titleLabel.snp.makeConstraints {
            $0.top.equalToSuperview().offset(26)
            $0.centerX.equalToSuperview()
        }
        inputContainer.snp.makeConstraints {
            $0.top.equalTo(titleLabel.snp.bottom).offset(24)
            $0.left.right.equalToSuperview().inset(16)
            $0.height.equalTo(44)
        }
        nameTextField.snp.makeConstraints {
            $0.left.equalToSuperview().offset(12)
            $0.centerY.equalToSuperview()
            $0.right.equalTo(countLabel.snp.left).offset(-8)
        }
        countLabel.snp.makeConstraints {
            $0.right.equalToSuperview().offset(-12)
            $0.centerY.equalToSuperview()
        }
        confirmButton.snp.makeConstraints {
            $0.top.equalTo(inputContainer.snp.bottom).offset(24)
            $0.centerX.equalToSuperview()
            $0.left.right.equalToSuperview().inset(32)
            $0.height.equalTo(44)
            $0.bottom.equalToSuperview().offset(-24)
        }
        overlayView.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        nameTextField.addTarget(
            self, action: #selector(textDidChange), for: .editingChanged
        )
        nameTextField.delegate = self
        confirmButton.addTarget(
            self, action: #selector(confirmTapped), for: .touchUpInside
        )
    }

    func configure(name: String) {
        currentName = name
        nameTextField.text = name
        updateCountLabel()
        deviceUUID = BleManager.shared.activeDeviceUUID
    }

    func show() {
        guard let window = UIWindowHelper.currentWindow else { return }
        frame = window.bounds
        window.addSubview(self)
        layoutIfNeeded()
        nameTextField.becomeFirstResponder()
    }

    @objc private func dismiss() {
        nameTextField.resignFirstResponder()
        UIView.animate(
            withDuration: 0.25,
            animations: { self.alpha = 0 },
            completion: { _ in
            self.removeFromSuperview()
            self.removeConfirmObserver()
        })
    }

    @objc private func textDidChange() {
        let text = nameTextField.text ?? ""
        if text.count > maxNameLength {
            nameTextField.text = String(text.prefix(maxNameLength))
        }
        updateCountLabel()
    }

    private func updateCountLabel() {
        let count = nameTextField.text?.count ?? 0
        countLabel.text = "\(count)/\(maxNameLength)"
    }

    @objc private func confirmTapped() {
        guard let name = nameTextField.text?.trimmingCharacters(in: .whitespaces),
              !name.isEmpty,
              let manager = BleManager.shared.currentDevice?.mCmdManager
        else { return }
        guard let nameData = name.data(using: .utf8) else { return }
        nameTextField.resignFirstResponder()
        addConfirmObserver()
        manager.mTwsManager.cmdHeadsetEdrName(nameData)
    }

    private func addConfirmObserver() {
        removeConfirmObserver()
        confirmObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name("JL_MANAGER_HEADSET_SET_ERR"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            let errorCode = (notification.object as? NSNumber)?.intValue ?? -1
            self.removeConfirmObserver()
            if errorCode == 0 {
                self.handleRenameSuccess()
            } else {
                self.handleRenameFailure()
            }
        }
    }

    private func handleRenameFailure() {
        dismiss()
        window?.makeToast(
            R.string.localizable.renameFailed(),
            duration: 2.0,
            position: .center
        )
    }

    private func removeConfirmObserver() {
        if let observer = confirmObserver {
            NotificationCenter.default.removeObserver(observer)
            confirmObserver = nil
        }
    }

    private func handleRenameSuccess() {
        guard let newName = nameTextField.text?.trimmingCharacters(
            in: .whitespaces
        ), let uuid = deviceUUID else { return }
        let multiple = JL_BLEMultiple()
        multiple.updateHistoryRename(newName, withUuid: uuid)
        dismiss()
        onRenameSuccess?()
    }
}

extension DeviceRenameView: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        confirmTapped()
        return true
    }

    func textField(
        _ textField: UITextField,
        shouldChangeCharactersIn range: NSRange,
        replacementString string: String
    ) -> Bool {
        let currentText = textField.text ?? ""
        guard let range = Range(range, in: currentText) else { return true }
        let newText = currentText.replacingCharacters(in: range, with: string)
        return newText.count <= maxNameLength
    }
}
