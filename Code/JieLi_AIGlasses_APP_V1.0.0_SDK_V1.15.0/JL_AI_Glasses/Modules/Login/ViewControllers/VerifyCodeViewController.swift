//
//  VerifyCodeViewController.swift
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

final class VerifyCodeViewController: BaseViewController {
    private let mobile: String
    private var vm: VerifyCodeViewModel!
    private var captchaView: CaptchaVerifyView?

    private let backBtn = UIButton(type: .custom)
    private let titleLbl = UILabel()
    private let descLbl = UILabel()
    private let countdownLbl = UILabel()
    private let codeInput = VerifyCodeInputView()
    private let loginBtn = UIButton(type: .custom)
    private lazy var errorToast: UIView = {
        let v = UIView(); v.backgroundColor = UIColor.eHex("#000000", alpha: 0.75)
        v.layer.cornerRadius = 8; v.clipsToBounds = true; v.isHidden = true
        let lbl = UILabel(); lbl.text = R.string.localizable.incorrectVerificationCodePleaseTryAgain()
        lbl.font = .systemFont(ofSize: 16); lbl.textColor = .white; lbl.textAlignment = .center
        v.addSubview(lbl); lbl.snp.makeConstraints { $0.left.right.equalToSuperview().inset(16); $0.top.bottom.equalToSuperview().inset(8) }
        return v
    }()

    init(mobile: String) { self.mobile = mobile; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.backgroundColor = UIColor.eHex("#F5F9FE")

        // 点击空白区域收起键盘（数字键盘无收起按钮）
        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        view.addGestureRecognizer(dismissTap)

        setupUI()
        bind()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        codeInput.beginInput()
    }

    private func setupUI() {
        backBtn.setImage(R.image.nav_icon_back(), for: .normal)
        backBtn.addTarget(self, action: #selector(back), for: .touchUpInside)
        view.addSubview(backBtn)
        backBtn.snp.makeConstraints { $0.left.equalToSuperview().offset(16); $0.top.equalTo(view.safeAreaLayoutGuide).offset(14); $0.width.height.equalTo(20) }

        titleLbl.text = R.string.localizable.pleaseEnterVerificationCode()
        titleLbl.font = .systemFont(ofSize: 23, weight: .semibold)
        titleLbl.textColor = UIColor.eHex("#000000"); titleLbl.textAlignment = .center
        view.addSubview(titleLbl)
        titleLbl.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.equalTo(backBtn.snp.bottom).offset(22) }

        descLbl.text = R.string.localizable.weHaveSentAVerificationCodeToYourPhoneEndingWith(String(mobile.suffix(4)))
        descLbl.font = .systemFont(ofSize: 13, weight: .medium)
        descLbl.textColor = UIColor.eHex("#000000", alpha: 0.33); descLbl.textAlignment = .center
        view.addSubview(descLbl)
        descLbl.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.equalTo(titleLbl.snp.bottom).offset(8); $0.left.right.equalToSuperview().inset(42) }

        countdownLbl.font = .systemFont(ofSize: 15, weight: .medium)
        countdownLbl.textColor = UIColor.eHex("#3D9AFF"); countdownLbl.textAlignment = .center
        countdownLbl.isUserInteractionEnabled = true
        view.addSubview(countdownLbl)
        countdownLbl.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.equalTo(descLbl.snp.bottom).offset(10) }

        view.addSubview(codeInput)
        codeInput.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.equalTo(countdownLbl.snp.bottom).offset(24); $0.width.equalTo(340); $0.height.equalTo(46) }

        loginBtn.setTitle(R.string.localizable.login(), for: .normal)
        loginBtn.setTitleColor(.white, for: .normal); loginBtn.titleLabel?.font = .systemFont(ofSize: 15)
        loginBtn.backgroundColor = UIColor.eHex("#3D9AFF"); loginBtn.layer.cornerRadius = 22; loginBtn.isHidden = true
        view.addSubview(loginBtn)
        loginBtn.snp.makeConstraints { $0.left.right.equalToSuperview().inset(24); $0.top.equalTo(codeInput.snp.bottom).offset(57); $0.height.equalTo(44) }

        view.addSubview(errorToast)
        errorToast.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.equalTo(codeInput.snp.bottom).offset(57); $0.width.equalTo(176) }
    }

    private func bind() {
        vm = VerifyCodeViewModel(mobile: mobile)
        let resendRelay = PublishRelay<Void>()
        let resendTap = UITapGestureRecognizer()
        countdownLbl.addGestureRecognizer(resendTap)

        let input = VerifyCodeViewModel.Input(code: codeInput.code, resendTap: resendRelay.asObservable())
        let output = vm.transform(input: input)

        output.countdownText.drive(onNext: { [weak self] in self?.countdownLbl.text = $0 }).disposed(by: disposeBag)
        output.isCountingDown.drive(onNext: { [weak self] c in self?.countdownLbl.isUserInteractionEnabled = !c }).disposed(by: disposeBag)
        output.loginResult.emit(onNext: { [weak self] (result: LoginResult) in if case .success = result { self?.goAddUserInfo() } }).disposed(by: disposeBag)
        output.codeError.emit(onNext: { [weak self] in self?.showError() }).disposed(by: disposeBag)
        output.showCaptchaForResend.emit(onNext: { [weak self] d in self?.showResendCaptcha(data: d) }).disposed(by: disposeBag)
        output.errorMessage.emit(onNext: { [weak self] msg in self?.view.makeToast(msg, duration: 2.0, position: .center) }).disposed(by: disposeBag)

        resendTap.rx.event.map { _ in }.bind(to: resendRelay).disposed(by: disposeBag)
    }

    private func showError() {
        codeInput.showErrorState()
        errorToast.isHidden = false; errorToast.alpha = 0; errorToast.transform = CGAffineTransform(translationX: 0, y: 10)
        UIView.animate(withDuration: 0.3) { self.errorToast.alpha = 1; self.errorToast.transform = .identity }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            UIView.animate(withDuration: 0.3, animations: { self.errorToast.alpha = 0; self.errorToast.transform = CGAffineTransform(translationX: 0, y: 10) }) { _ in self.errorToast.isHidden = true }
        }
    }

    private func showResendCaptcha(data: CaptchaData) {
        if let cv = captchaView {
            cv.refreshImage(base64: data.base64Image)
            return
        }
        let cv = CaptchaVerifyView()
        captchaView = cv
        cv.setImage(base64: data.base64Image)
        cv.onConfirm = { [weak self] v in
            self?.captchaView = nil
            self?.vm.confirmCaptchaAndResend(value: v)
        }
        cv.onCancel = { [weak self] in self?.captchaView = nil }
        cv.onRefreshCaptcha = { [weak self] in self?.vm.fetchCaptchaForResend() }
        cv.show(in: view)
    }

    @objc private func back() { navigationController?.popViewController(animated: true) }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    private func goMain() {
        guard let w = view.window else { return }
        UIView.transition(with: w, duration: 0.3, options: .transitionCrossDissolve) { w.rootViewController = MainViewController() }
        BleManager.shared.startAutoConnect()
    }

    private func goAddUserInfo() {
        navigationController?.pushViewController(AddUserInfoViewController(), animated: true)
    }
}
