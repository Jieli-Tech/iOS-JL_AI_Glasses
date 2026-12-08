//
//  DeleteAccountStep1ViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit
import Toast_Swift
import RswiftResources

/// 注销账号 — 身份验证页
final class DeleteAccountStep1ViewController: BaseViewController {

    private let vm = DeleteAccountStep1ViewModel()

    // MARK: UI

    private let descLabel = UILabel()
    private let mobileBgView = UIView()
    private let mobileLabel = UILabel()
    private let smsCodeView = SmsCodeFieldView()
    private let destroyBtn = UIButton(type: .custom)

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.identityVerification()
        view.backgroundColor = UIColor.eHex("#F5F9FC")
        setupViews()
        bind()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        vm.fetchCurrentMobile()
    }

    // MARK: Layout

    private func setupViews() {
        // 提示文字
        descLabel.text = R.string.localizable.toConfirmThisIsYourOperationPleaseVerifyYourIdentity()
        descLabel.font = .systemFont(ofSize: 13, weight: .medium)
        descLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(descLabel)
        descLabel.snp.makeConstraints { mk in
            mk.top.equalTo(navigationView.snp.bottom).offset(16)
            mk.left.equalToSuperview().offset(16)
        }

        // 手机号显示
        mobileBgView.backgroundColor = .white
        mobileBgView.layer.cornerRadius = 8
        mobileBgView.clipsToBounds = true
        view.addSubview(mobileBgView)
        mobileBgView.snp.makeConstraints { mk in
            mk.top.equalTo(descLabel.snp.bottom).offset(10)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        mobileLabel.font = .systemFont(ofSize: 15, weight: .medium)
        mobileLabel.textColor = UIColor.eHex("#242424")
        mobileBgView.addSubview(mobileLabel)
        mobileLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(12)
            mk.centerY.equalToSuperview()
        }

        // SmsCodeFieldView
        smsCodeView.showMobileDisplay = false
        smsCodeView.placeholderText = R.string.localizable.pleaseEnterVerificationCode()
        smsCodeView.backgroundColor = .white
        smsCodeView.layer.cornerRadius = 8
        smsCodeView.clipsToBounds = true
        view.addSubview(smsCodeView)
        smsCodeView.snp.makeConstraints { mk in
            mk.top.equalTo(mobileBgView.snp.bottom).offset(12)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        // 确认注销按钮
        destroyBtn.setTitle(R.string.localizable.confirmDelete(), for: .normal)
        destroyBtn.setTitleColor(.white, for: .normal)
        destroyBtn.titleLabel?.font = .systemFont(ofSize: 15)
        destroyBtn.backgroundColor = UIColor.eHex("#3D9AFF")
        destroyBtn.layer.cornerRadius = 24
        destroyBtn.clipsToBounds = true
        view.addSubview(destroyBtn)
        destroyBtn.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(24)
            mk.height.equalTo(46)
            mk.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-40)
        }
    }

    // MARK: Bind

    private func bind() {
        // 手机号显示
        vm.mobileText
            .map { "+86 \($0.maskedMobile())" }
            .bind(to: mobileLabel.rx.text)
            .disposed(by: disposeBag)

        // 同步真实手机号给验证码组件，供发送验证码使用
        vm.mobileText
            .subscribe(onNext: { [weak self] mobile in
                self?.smsCodeView.mobileNumber = mobile
            })
            .disposed(by: disposeBag)

        // 确认注销按钮状态
        smsCodeView.codeText
            .map { $0.count >= 4 }
            .subscribe(onNext: { [weak self] enabled in
                self?.updateDestroyButton(enabled: enabled)
            }).disposed(by: disposeBag)

        // 确认注销
        destroyBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.destroyAccount()
            }).disposed(by: disposeBag)

        // Captcha 回调
        smsCodeView.onFetchCaptcha = { [weak self] mobile in
            self?.vm.fetchCaptcha(mobile: mobile)
        }
        smsCodeView.onSendSms = { [weak self] mobile, key, value in
            self?.vm.sendSmsAfterCaptcha(mobile: mobile, captchaKey: key, captchaValue: value)
        }

        vm.captchaSignal
            .asSignal().emit(onNext: { [weak self] data in
                self?.smsCodeView.showCaptcha(base64Image: data.base64Image, captchaKey: data.captchaKey)
            }).disposed(by: disposeBag)

        vm.didSendSms
            .asSignal().emit(onNext: { [weak self] in
                self?.smsCodeView.startCountdown()
            }).disposed(by: disposeBag)

        // 注销成功
        vm.deleteSuccess
            .asSignal().emit(onNext: { [weak self] in
                self?.goToLogin()
            }).disposed(by: disposeBag)

        // 错误
        vm.errorMessage
            .asSignal().emit(onNext: { [weak self] msg in
                guard !msg.isEmpty else { return }
                self?.view.makeToast(msg, duration: 2.0, position: .center)
            }).disposed(by: disposeBag)
    }

    private func destroyAccount() {
        vm.destroyAccount(code: smsCodeView.currentCode)
    }

    private func updateDestroyButton(enabled: Bool) {
        destroyBtn.isEnabled = enabled
        destroyBtn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: enabled ? 1.0 : 0.3)
    }

    private func goToLogin() {
        BleManager.shared.disconnectAll()
        BleManager.shared.stopAutoConnect()
        // 先删设备记录（依赖 currentUserId），再删用户信息，最后清 token
        DeviceDatabaseManager.shared.deleteAll()
        UserDatabaseManager.shared.deleteAll()
        TokenManager.shared.clearToken()
        guard let window = AppDelegate.getKeyWindow() else { return }
        let loginVC = LoginViewController()
        let nav = NavViewController(rootViewController: loginVC)
        UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve) {
            window.rootViewController = nav
        }
    }
}
