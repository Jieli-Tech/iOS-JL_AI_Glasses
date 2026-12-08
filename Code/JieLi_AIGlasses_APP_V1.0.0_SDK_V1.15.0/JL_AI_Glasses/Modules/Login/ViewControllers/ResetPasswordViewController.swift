//
//  ResetPasswordViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit
import RswiftResources

final class ResetPasswordViewController: BaseViewController {

    private let mobile: String

    // MARK: ViewModel

    private var vm: ResetPasswordViewModel!

    // MARK: UI

    private let mobileLabel = UILabel()
    private let smsCodeView = SmsCodeFieldView()
    private let infoCard = UIView()
    private let passwordLabel = UILabel()
    private let passwordContainer = UIView()
    private let passwordField = UITextField()
    private let confirmPasswordField = UITextField()
    private let passwordToggleBtn = UIButton(type: .custom)
    private let confirmToggleBtn = UIButton(type: .custom)
    private var passwordVisible = false
    private var confirmVisible = false
    private let errorLabel = UILabel()
    private let confirmBtn = UIButton(type: .custom)

    // MARK: Init

    init(mobile: String) {
        self.mobile = mobile
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.isHidden = false
        navigationView.title = R.string.localizable.resetPassword()
        view.backgroundColor = UIColor.eHex("#F4F8FB")

        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        view.addGestureRecognizer(dismissTap)

        setupViews()
        bind()
    }

    // MARK: Layout

    private func setupViews() {
        // "手机号" 标签
        mobileLabel.text = R.string.localizable.mobileNumber()
        mobileLabel.font = .systemFont(ofSize: 13, weight: .medium)
        mobileLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(mobileLabel)
        mobileLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.top.equalTo(navigationView.snp.bottom).offset(8)
        }

        // 信息卡片（手机号 + 验证码 — 使用 SmsCodeFieldView）
        infoCard.backgroundColor = .white
        infoCard.layer.cornerRadius = 8
        infoCard.clipsToBounds = true
        view.addSubview(infoCard)
        infoCard.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(mobileLabel.snp.bottom).offset(8)
        }

        // SmsCodeFieldView
        smsCodeView.mobileNumber = mobile
        infoCard.addSubview(smsCodeView)
        smsCodeView.snp.makeConstraints { mk in
            mk.edges.equalToSuperview()
        }

        let placeholderColor = UIColor.eHex("#000000", alpha: 0.2)

        // "新密码" 标签
        passwordLabel.text = R.string.localizable.newPassword()
        passwordLabel.font = .systemFont(ofSize: 13, weight: .medium)
        passwordLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(passwordLabel)
        passwordLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.top.equalTo(infoCard.snp.bottom).offset(16)
        }

        // 密码容器（白色圆角）
        passwordContainer.backgroundColor = .white
        passwordContainer.layer.cornerRadius = 8
        passwordContainer.clipsToBounds = true
        view.addSubview(passwordContainer)
        passwordContainer.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(passwordLabel.snp.bottom).offset(8)
        }

        // 新密码输入框
        passwordField.isSecureTextEntry = true
        passwordField.font = .systemFont(ofSize: 15, weight: .medium)
        passwordField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        passwordField.attributedPlaceholder = NSAttributedString(
            string: R.string.localizable.setANewPasswordWith612LettersAndNumbers(),
            attributes: [.foregroundColor: placeholderColor]
        )
        passwordField.borderStyle = .none
        passwordField.keyboardType = .asciiCapable
        passwordField.autocorrectionType = .no
        passwordField.clearButtonMode = .whileEditing
        passwordContainer.addSubview(passwordField)
        passwordField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.right.equalToSuperview().offset(-44)
            mk.top.equalToSuperview().offset(17)
            mk.height.equalTo(21)
        }

        // 密码可见切换按钮
        passwordToggleBtn.setImage(R.image.login_icon_close_nor(), for: .normal)
        passwordToggleBtn.addTarget(self, action: #selector(togglePasswordVisible), for: .touchUpInside)
        passwordContainer.addSubview(passwordToggleBtn)
        passwordToggleBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-16)
            mk.centerY.equalTo(passwordField)
            mk.width.height.equalTo(20)
        }

        // 确认密码输入框
        confirmPasswordField.isSecureTextEntry = true
        confirmPasswordField.font = .systemFont(ofSize: 15, weight: .medium)
        confirmPasswordField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        confirmPasswordField.attributedPlaceholder = NSAttributedString(
            string: R.string.localizable.enterNewPasswordAgain(),
            attributes: [.foregroundColor: placeholderColor]
        )
        confirmPasswordField.borderStyle = .none
        confirmPasswordField.keyboardType = .asciiCapable
        confirmPasswordField.autocorrectionType = .no
        confirmPasswordField.clearButtonMode = .whileEditing
        passwordContainer.addSubview(confirmPasswordField)
        confirmPasswordField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.right.equalToSuperview().offset(-44)
            mk.top.equalTo(passwordField.snp.bottom).offset(17)
            mk.height.equalTo(21)
            mk.bottom.equalToSuperview().offset(-18)
        }

        // 确认密码可见切换按钮
        confirmToggleBtn.setImage(R.image.login_icon_close_nor(), for: .normal)
        confirmToggleBtn.addTarget(self, action: #selector(toggleConfirmVisible), for: .touchUpInside)
        passwordContainer.addSubview(confirmToggleBtn)
        confirmToggleBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-16)
            mk.centerY.equalTo(confirmPasswordField)
            mk.width.height.equalTo(20)
        }

        // 验证码错误提示
        errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.textColor = UIColor.eHex("#DB5252")
        errorLabel.isHidden = true
        view.addSubview(errorLabel)
        errorLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.top.equalTo(passwordContainer.snp.bottom).offset(8)
        }

        // 确定按钮
        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
        confirmBtn.setTitleColor(.white, for: .normal)
        confirmBtn.titleLabel?.font = .systemFont(ofSize: 15)
        confirmBtn.layer.cornerRadius = 24
        confirmBtn.clipsToBounds = true
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        view.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(24)
            mk.height.equalTo(44)
            mk.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-40)
        }

        updateConfirmButton(enabled: false)
    }

    // MARK: Bind

    private func bind() {
        vm = ResetPasswordViewModel(mobile: mobile)

        let sendTapRelay = PublishRelay<Void>()
        let confirmTapRelay = PublishRelay<Void>()

        let input = ResetPasswordViewModel.Input(
            code: smsCodeView.codeText,
            password: passwordField.rx.text.orEmpty.asObservable(),
            confirmPassword: confirmPasswordField.rx.text.orEmpty.asObservable(),
            sendCodeTap: sendTapRelay.asObservable(),
            confirmTap: confirmTapRelay.asObservable()
       )
        let output = vm.transform(input: input)

        // 倒计时同步到 SmsCodeFieldView（ViewModel 的 countdown 启动 → 触发 SmsCodeFieldView 的倒计时 UI）
        output.isCountingDown
            .distinctUntilChanged()
            .filter { $0 }
            .drive(onNext: { [weak self] _ in
                self?.smsCodeView.startCountdown()
            }).disposed(by: disposeBag)

        // 确定按钮
        output.confirmEnabled.drive(onNext: { [weak self] enabled in
            self?.updateConfirmButton(enabled: enabled)
        }).disposed(by: disposeBag)

        // 错误提示
        output.errorMessage.emit(onNext: { [weak self] msg in
            self?.errorLabel.isHidden = msg.isEmpty
            self?.errorLabel.text = msg
        }).disposed(by: disposeBag)

        // 弹出 captcha → 传递给 SmsCodeFieldView
        output.showCaptcha.emit(onNext: { [weak self] data in
            self?.smsCodeView.showCaptcha(base64Image: data.base64Image, captchaKey: data.captchaKey)
        }).disposed(by: disposeBag)

        // 重置成功 → 返回登录页
        output.resetResult.emit(onNext: { [weak self] _ in
            self?.goBackToLogin()
        }).disposed(by: disposeBag)

        confirmBtn.rx.tap.bind(to: confirmTapRelay).disposed(by: disposeBag)

        // SmsCodeFieldView 的发送和 SMS 回调桥接
        smsCodeView.onFetchCaptcha = { [weak self] _ in
            sendTapRelay.accept(())
        }
        smsCodeView.onSendSms = { [weak self] _, captchaKey, captchaValue in
            self?.vm.sendSmsAfterCaptcha(captchaValue: captchaValue)
            self?.vm.cachedCaptchaKey = captchaKey
        }
    }

    // MARK: Actions

    @objc private func back() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func confirmTapped() {}

    @objc private func togglePasswordVisible() {
        passwordVisible.toggle()
        passwordField.isSecureTextEntry = !passwordVisible
        passwordToggleBtn.setImage(passwordVisible ? R.image.login_icon_open_nor() : R.image.login_icon_close_nor(), for: .normal)
    }

    @objc private func toggleConfirmVisible() {
        confirmVisible.toggle()
        confirmPasswordField.isSecureTextEntry = !confirmVisible
        confirmToggleBtn.setImage(confirmVisible ? R.image.login_icon_open_nor() : R.image.login_icon_close_nor(), for: .normal)
    }

    // MARK: Helpers

    private func updateConfirmButton(enabled: Bool) {
        confirmBtn.isEnabled = enabled
        confirmBtn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: enabled ? 1.0 : 0.3)
    }

    /// 重置成功后：替换 window.rootViewController，回到 LoginViewController（密码模式）
    private func goBackToLogin() {
        BleManager.shared.disconnectAll()
        BleManager.shared.stopAutoConnect()
        TokenManager.shared.clearToken()
        guard let window = AppDelegate.getKeyWindow() else { return }
        let loginVC = LoginViewController()
        loginVC.vm.setMode(.password)
        let nav = NavViewController(rootViewController: loginVC)
        UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve) {
            window.rootViewController = nav
        }
    }
}
