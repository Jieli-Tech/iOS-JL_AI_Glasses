//
//  LoginViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import Toast_Swift
import UIKit
import RswiftResources

final class LoginViewController: BaseViewController {
    private let bgImg = UIImageView()
    private let illusImg = UIImageView()
    private let greetingLbl = UILabel()
    private let subtitleLbl = UILabel()
    private let mobileInput = LoginInputField(type: .mobile)
    private let passwordInput = LoginInputField(type: .password)
    private let agreementView = AgreementView()
    private let actionBtn = UIButton(type: .custom)
    private let bottomLeftLbl = UILabel()
    private let bottomRightLbl = UILabel()
    
    let vm: LoginViewModel = {
        let initial: LoginMode = TokenManager.shared.isLoggedIn ? .password : .sms
        return LoginViewModel(initialMode: initial)
    }()
    private let passwordRelay = BehaviorRelay<String>(value: "")
    private var captchaView: CaptchaVerifyView?
    
    /// 键盘弹出时的 view 偏移量
    private var keyboardOffset: CGFloat = 0

    private let scrollView = UIScrollView()
    private let contentView = UIView()

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.backgroundColor = UIColor.eHex("#F5F9FE")

        // 点击空白区域收起键盘
        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        view.addGestureRecognizer(dismissTap)

        setupViews()
        setupKeyboardObservers()

        // 加载上次成功登录的手机号，若该号码曾勾选过协议则自动勾选
        if let cachedMobile = AccountInfoCache.shared.lastLoginMobile {
            mobileInput.textField.text = cachedMobile
            mobileInput.textField.sendActions(for: .editingChanged)
            if AccountInfoCache.shared.hasAgreedPolicy(for: cachedMobile) {
                agreementView.setChecked(true)
            }
        }

        bind()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    // MARK: - 键盘处理

    private func setupKeyboardObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func keyboardWillShow(_ notification: Notification) {
        guard let kbFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval else { return }

        // 找到当前焦点的输入控件
        let activeField: UIView? = {
            if mobileInput.textField.isFirstResponder { return mobileInput }
            if passwordInput.textField.isFirstResponder { return passwordInput }
            return nil
        }()

        guard let field = activeField else { return }

        let fieldBottom = field.convert(field.bounds, to: nil).maxY
        let overlap = fieldBottom - kbFrame.minY
        guard overlap > 0 else { return }

        let extraPadding: CGFloat = 20
        keyboardOffset = overlap + extraPadding

        UIView.animate(withDuration: duration) {
            self.view.transform = CGAffineTransform(translationX: 0, y: -self.keyboardOffset)
        }
    }

    @objc private func keyboardWillHide(_ notification: Notification) {
        guard let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval else { return }
        keyboardOffset = 0
        UIView.animate(withDuration: duration) {
            self.view.transform = .identity
        }
    }
    
    private func setupViews() {
        bgImg.contentMode = .scaleAspectFill; bgImg.image = R.image.login_img_bg()
        view.addSubview(bgImg); bgImg.snp.makeConstraints { $0.edges.equalToSuperview() }

        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .onDrag
        view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }

        contentView.backgroundColor = UIColor.clear
        scrollView.addSubview(contentView)
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }

        illusImg.contentMode = .scaleAspectFill
        illusImg.image = R.image.login_img_glasses()
        
        contentView.addSubview(illusImg)
        contentView.addSubview(subtitleLbl)
        illusImg.snp.makeConstraints {
            $0.top.equalTo(subtitleLbl.snp.bottom).offset(45)
            $0.left.right.equalToSuperview()
        }
        
        greetingLbl.font = .systemFont(ofSize: 23, weight: .semibold); greetingLbl.textColor = UIColor.eHex("#000000"); greetingLbl.numberOfLines = 2
        greetingLbl.text = R.string.localizable.hello() + "\n" + R.string.localizable.welcomeToJLAIGlasses()
        contentView.addSubview(greetingLbl)
        greetingLbl.snp.makeConstraints { $0.left.equalToSuperview().offset(36); $0.top.equalTo(contentView).offset(50) }
        
        subtitleLbl.font = .systemFont(ofSize: 13, weight: .medium)
        subtitleLbl.textColor = UIColor.eHex("#000000", alpha: 0.33)
        subtitleLbl.text = R.string.localizable.unregisteredMobileNumberWillAutomaticallyCreateAnAccount()
        subtitleLbl.snp.makeConstraints { $0.left.equalToSuperview().offset(36); $0.top.equalTo(greetingLbl.snp.bottom).offset(4) }
        
        contentView.addSubview(mobileInput)
        mobileInput.snp.makeConstraints { $0.left.right.equalToSuperview().inset(24); $0.top.equalTo(illusImg.snp.bottom).offset(12) }
        
        contentView.addSubview(passwordInput)
        passwordInput.snp.makeConstraints { $0.left.right.equalToSuperview().inset(24); $0.top.equalTo(mobileInput.snp.bottom).offset(16) }
        
        contentView.addSubview(agreementView)
        agreementView.snp.makeConstraints { $0.left.equalToSuperview().offset(30); $0.top.equalTo(passwordInput.snp.bottom).offset(16); $0.height.equalTo(20) }
        
        actionBtn.backgroundColor = UIColor.eHex("#3D9AFF"); actionBtn.layer.cornerRadius = 22
        actionBtn.setTitleColor(.white, for: .normal); actionBtn.titleLabel?.font = .systemFont(ofSize: 15)
        contentView.addSubview(actionBtn)
        actionBtn.snp.makeConstraints { $0.left.right.equalToSuperview().inset(24); $0.top.equalTo(agreementView.snp.bottom).offset(54); $0.height.equalTo(44) }
        
        bottomLeftLbl.font = .systemFont(ofSize: 15); bottomLeftLbl.textColor = UIColor.eHex("#000000", alpha: 0.7)
        bottomLeftLbl.isUserInteractionEnabled = true
        contentView.addSubview(bottomLeftLbl)
        bottomLeftLbl.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(39)
            make.top.equalTo(actionBtn.snp.bottom).offset(20)
            make.bottom.equalToSuperview().offset(-30)
        }
        
        bottomRightLbl.font = .systemFont(ofSize: 15); bottomRightLbl.textColor = UIColor.eHex("#000000", alpha: 0.7)
        bottomRightLbl.text = R.string.localizable.forgotPassword(); bottomRightLbl.isUserInteractionEnabled = true
        contentView.addSubview(bottomRightLbl)
        bottomRightLbl.snp.makeConstraints { $0.right.equalToSuperview().offset(-35); $0.top.equalTo(actionBtn.snp.bottom).offset(20) }
        
        agreementView.onUserAgreementTap = { [weak self] in self?.openPolicy(.userAgreement) }
        agreementView.onPrivacyPolicyTap = { [weak self] in self?.openPolicy(.privacyPolicy) }
    }
    
    private func bind() {
        let modeTap = UITapGestureRecognizer(); bottomLeftLbl.addGestureRecognizer(modeTap)
        let forgotTap = UITapGestureRecognizer(); bottomRightLbl.addGestureRecognizer(forgotTap)
        
        let input = LoginViewModel.Input(
            mobile: mobileInput.text.orEmpty.asObservable(),
            password: passwordRelay.asObservable(),
            agreementAccepted: agreementView.isChecked,
            actionTap: actionBtn.rx.tap.asObservable(),
            modeToggleTap: modeTap.rx.event.map { _ in }.asObservable(),
            forgotPasswordTap: forgotTap.rx.event.map { _ in }.asObservable()
        )
        
        let output = vm.transform(input: input)
        
        output.loginMode.drive(onNext: { [weak self] m in self?.updateUI(mode: m) }).disposed(by: disposeBag)
        output.actionButtonEnabled.drive(actionBtn.rx.isEnabled).disposed(by: disposeBag)
        output.actionButtonEnabled.map {
            if $0 {
                return UIColor.eHex("#3D9AFF")
            } else {
                return UIColor.eHex("#3D9AFF", alpha: 0.4)
            }
        }.drive(onNext: { [weak self] in self?.actionBtn.backgroundColor = $0 }).disposed(by: disposeBag)
        output.actionButtonTitle.drive(actionBtn.rx.title(for: .normal)).disposed(by: disposeBag)
        output.passwordFieldHidden.drive(passwordInput.rx.isHidden).disposed(by: disposeBag)
        output.forgotPasswordHidden.drive(bottomRightLbl.rx.isHidden).disposed(by: disposeBag)
        output.subtitleHidden.drive(subtitleLbl.rx.isHidden).disposed(by: disposeBag)
        output.bottomLeftText.drive(onNext: { [weak self] in self?.bottomLeftLbl.text = $0 }).disposed(by: disposeBag)
        output.showCaptcha.emit(onNext: { [weak self] d in self?.showCaptcha(data: d) }).disposed(by: disposeBag)
        output.navigateToVerifyCode.emit(onNext: { [weak self] m in self?.goVerifyCode(mobile: m) }).disposed(by: disposeBag)
        output.loginResult.emit(onNext: { [weak self] (result: LoginResult) in
            switch result {
            case .success:
                let mobile = self?.mobileInput.textField.text ?? ""
                if self?.agreementView.isAgreed == true {
                    AccountInfoCache.shared.markAgreedPolicy(for: mobile)
                }
                self?.goMain()
            case .failure(let error):
                self?.showToast(error.localizedDescription)
            }
        }).disposed(by: disposeBag)
        output.errorMessage.emit(onNext: { [weak self] msg in self?.showToast(msg) }).disposed(by: disposeBag)
        output.navigateToResetPassword.emit(onNext: { [weak self] mobile in
            self?.navigationController?.pushViewController(ResetPasswordViewController(mobile: mobile), animated: true)
        }).disposed(by: disposeBag)
        output.agreementRequired.emit(onNext: { [weak self] in
            self?.showAgreementAlert()
        }).disposed(by: disposeBag)

        passwordInput.text.orEmpty.bind(to: passwordRelay).disposed(by: disposeBag)
        
        // 用户勾选协议时，立即记录当前手机号已同意（下次同号自动勾选）
        agreementView.isChecked
            .skip(1) // 跳过初始值，避免重复记录
            .filter { $0 }
            .withLatestFrom(mobileInput.text.orEmpty)
            .subscribe(onNext: { mobile in
                AccountInfoCache.shared.markAgreedPolicy(for: mobile)
            }).disposed(by: disposeBag)
    }
    
    private func updateUI(mode: LoginMode) {
        let isPwd = mode == .password
        passwordInput.isHidden = !isPwd; bottomRightLbl.isHidden = !isPwd

        bottomLeftLbl.textAlignment = isPwd ? .left : .center
        bottomLeftLbl.snp.remakeConstraints { mk in
            mk.top.equalTo(actionBtn.snp.bottom).offset(20)
            mk.bottom.equalToSuperview().offset(-30)
            if isPwd {
                mk.left.equalToSuperview().offset(39)
            } else {
                mk.centerX.equalToSuperview()
            }
        }

        agreementView.snp.remakeConstraints { mk in
            mk.left.equalToSuperview().offset(30); mk.height.equalTo(20)
            if isPwd { mk.top.equalTo(self.passwordInput.snp.bottom).offset(16) } else { mk.top.equalTo(self.mobileInput.snp.bottom).offset(16) }
        }
        UIView.animate(withDuration: 0.25) { self.view.layoutIfNeeded() }
    }
    
    private func showCaptcha(data: CaptchaData) {
        if let cv = captchaView {
            // 已存在弹窗 → 原地刷新图片，不重建
            cv.refreshImage(base64: data.base64Image)
            return
        }
        let cv = CaptchaVerifyView()
        captchaView = cv
        cv.setImage(base64: data.base64Image)
        cv.onConfirm = { [weak self] v in
            guard let self = self else { return }
            self.captchaView = nil
            self.vm.sendSmsAfterCaptcha(mobile: self.mobileInput.textField.text ?? "", captchaCode: data.code, captchaValue: v)
        }
        cv.onCancel = { [weak self] in self?.captchaView = nil }
        cv.onRefreshCaptcha = { [weak self] in self?.vm.fetchCaptcha() }
        cv.show(in: view)
    }
    
    private func goVerifyCode(mobile: String) {
        captchaView?.dismiss()
        navigationController?.pushViewController(VerifyCodeViewController(mobile: mobile), animated: true)
    }
    
    private func goMain() {
        guard let w = view.window else { return }
        UIView.transition(with: w, duration: 0.3, options: .transitionCrossDissolve) { w.rootViewController = MainViewController() }
        BleManager.shared.startAutoConnect()
    }
    
    private func openPolicy(_ type: PolicyType) {
        navigationController?.pushViewController(WebPolicyViewController(policyType: type), animated: true)
    }

    private func showAgreementAlert() {
        guard presentedViewController == nil else { return }

        let alert = UIAlertController(
            title: R.string.localizable.tip(),
            message: R.string.localizable.pleaseAgreeToTheUserAgreementAndPrivacyPolicy(),
            preferredStyle: .alert
        )
        alert.view.tintColor = UIColor.eHex("#204DFD")
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.oK(), style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.agreementView.setChecked(true)
            DispatchQueue.main.async {
                self.actionBtn.sendActions(for: .touchUpInside)
            }
        })
        present(alert, animated: true)
    }

    private func showToast(_ msg: String) {
        view.makeToast(msg, duration: 2.0, position: .center)
    }
}
