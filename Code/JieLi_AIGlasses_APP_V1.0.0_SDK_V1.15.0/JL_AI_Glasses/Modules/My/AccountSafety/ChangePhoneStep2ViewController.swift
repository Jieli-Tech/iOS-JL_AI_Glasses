//
//  ChangePhoneStep2ViewController.swift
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

/// 绑定新手机号页（修改手机号 Step2）
final class ChangePhoneStep2ViewController: BaseViewController {

    private let vm: ChangePhoneStep2ViewModel

    // MARK: UI

    private let phoneInputBg = UIView()
    private let phoneField = UITextField()
    private let smsCodeView = SmsCodeFieldView()
    private let confirmBtn = UIButton(type: .custom)

    // MARK: Init

    init(changeKey: String) {
        vm = ChangePhoneStep2ViewModel(changeKey: changeKey)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.bindNewPhoneNumber()
        view.backgroundColor = UIColor.eHex("#F4F8FB")
        setupViews()
        bind()
    }

    // MARK: Layout

    private func setupViews() {
        // 新手机号输入框
        phoneInputBg.backgroundColor = .white
        phoneInputBg.layer.cornerRadius = 8
        phoneInputBg.clipsToBounds = true
        view.addSubview(phoneInputBg)
        phoneInputBg.snp.makeConstraints { mk in
            mk.top.equalTo(navigationView.snp.bottom).offset(12)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        phoneField.font = .systemFont(ofSize: 14)
        phoneField.textColor = UIColor.eHex("#242424")
        phoneField.keyboardType = .numberPad
        phoneField.delegate = self
        phoneField.borderStyle = .none
        phoneField.attributedPlaceholder = NSAttributedString(
            string: R.string.localizable.pleaseEnterMobileNumber(),
            attributes: [.foregroundColor: UIColor.eHex("#B4B4B4")]
        )
        phoneInputBg.addSubview(phoneField)
        phoneField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(12)
            mk.right.equalToSuperview().offset(-12)
            mk.centerY.equalToSuperview()
        }

        // SmsCodeFieldView（验证码输入 + 发送按钮）
        smsCodeView.showMobileDisplay = false
        smsCodeView.placeholderText = R.string.localizable.enterVerificationCode()
        smsCodeView.backgroundColor = .white
        smsCodeView.layer.cornerRadius = 8
        smsCodeView.clipsToBounds = true
        view.addSubview(smsCodeView)
        smsCodeView.snp.makeConstraints { mk in
            mk.top.equalTo(phoneInputBg.snp.bottom).offset(12)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        // 确定按钮
        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
        confirmBtn.setTitleColor(.white, for: .normal)
        confirmBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        confirmBtn.backgroundColor = UIColor.eHex("#3D9AFF")
        confirmBtn.layer.cornerRadius = 22
        confirmBtn.clipsToBounds = true
        view.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(20)
            mk.height.equalTo(44)
            mk.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-40)
        }
    }

    // MARK: Bind

    private func bind() {
        let input = ChangePhoneStep2ViewModel.Input(
            newMobile: phoneField.rx.text.orEmpty.asObservable(),
            code: smsCodeView.codeText,
            confirmTap: confirmBtn.rx.tap.asObservable()
        )
        let output = vm.transform(input: input)

        // 确定按钮状态
        output.confirmEnabled.drive(onNext: { [weak self] enabled in
            self?.updateConfirmButton(enabled: enabled)
        }).disposed(by: disposeBag)

        // 成功提示
        output.bindSuccess.asSignal().emit(onNext: { [weak self] _ in
            self?.showSuccessAndPop()
        }).disposed(by: disposeBag)

        // 错误提示
        output.errorMessage.asSignal().emit(onNext: { [weak self] msg in
            guard !msg.isEmpty else { return }
            self?.view.makeToast(msg, duration: 2.0, position: .center)
        }).disposed(by: disposeBag)

        // SmsCodeFieldView captcha 回调桥接
        // 同步新手机号给验证码组件，供发送验证码使用
        phoneField.rx.text.orEmpty
            .subscribe(onNext: { [weak self] mobile in
                self?.smsCodeView.mobileNumber = MobileNumberValidator.sanitize(mobile)
            })
            .disposed(by: disposeBag)

        smsCodeView.onFetchCaptcha = { [weak self] mobile in
            self?.vm.fetchCaptcha(mobile: mobile)
        }
        smsCodeView.onSendSms = { [weak self] mobile, key, value in
            self?.vm.sendSmsAfterCaptcha(mobile: mobile, captchaKey: key, captchaValue: value)
        }

        // Captcha 数据绑定
        vm.captchaSignal
            .asSignal().emit(onNext: { [weak self] data in
                self?.smsCodeView.showCaptcha(base64Image: data.base64Image, captchaKey: data.captchaKey)
            }).disposed(by: disposeBag)

        // 倒计时
        vm.didSendSms
            .asSignal().emit(onNext: { [weak self] in
                self?.smsCodeView.startCountdown()
            }).disposed(by: disposeBag)
    }

    private func updateConfirmButton(enabled: Bool) {
        confirmBtn.isEnabled = enabled
        confirmBtn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: enabled ? 1.0 : 0.3)
    }

    private func showSuccessAndPop() {
        let toast = StatusToastView()
        toast.show(in: view, message: R.string.localizable.newMobileNumberBoundSuccessfully(), icon: nil, position: .center)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
}

// MARK: - UITextFieldDelegate

extension ChangePhoneStep2ViewController: UITextFieldDelegate {

    /// 新手机号仅允许数字且最长 11 位
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        let current = (textField.text ?? "") as NSString
        let newText = current.replacingCharacters(in: range, with: string)
        guard string.isEmpty || MobileNumberValidator.sanitize(string) == string else { return false }
        return newText.count <= MobileNumberValidator.length
    }
}
