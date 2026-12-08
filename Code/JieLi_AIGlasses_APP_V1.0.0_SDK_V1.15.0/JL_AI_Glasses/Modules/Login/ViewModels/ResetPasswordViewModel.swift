//
//  ResetPasswordViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxCocoa
import RxSwift
import RswiftResources

final class ResetPasswordViewModel {

    // MARK: Input

    struct Input {
        /// 验证码输入流
        let code: Observable<String>
        /// 新密码输入流
        let password: Observable<String>
        /// 确认密码输入流
        let confirmPassword: Observable<String>
        /// 发送验证码按钮点击
        let sendCodeTap: Observable<Void>
        /// 确定按钮点击
        let confirmTap: Observable<Void>
    }

    // MARK: Output

    struct Output {
        /// 确定按钮是否可用
        let confirmEnabled: Driver<Bool>
        /// 是否加载中
        let isLoading: Driver<Bool>
        /// 倒计时文字（如 "60S" / "重新发送"）
        let countdownText: Driver<String>
        /// 是否倒计时中（控制按钮可点击）
        let isCountingDown: Driver<Bool>
        /// 重置结果
        let resetResult: Signal<Bool>
        /// 错误提示文字（所有错误统一走这里，空字符串时隐藏 errorLabel）
        let errorMessage: Signal<String>
        /// 弹出图片验证码
        let showCaptcha: Signal<CaptchaData>
    }

    // MARK: Properties

    let mobile: String

    private let countdownRelay = BehaviorRelay<Int>(value: 0)
    private let loadingRelay = BehaviorRelay<Bool>(value: false)
    private let resetResultRelay = PublishRelay<Bool>()
    private let errorRelay = PublishRelay<String>()
    private let captchaRelay = PublishRelay<CaptchaData>()

    private var timer: Disposable?
    var cachedCaptchaKey: String { get { cachedCaptchaCode } set { cachedCaptchaCode = newValue } }
    private var cachedCaptchaCode: String = ""
    private let disposeBag = DisposeBag()

    init(mobile: String) {
        self.mobile = mobile
    }

    // MARK: Transform

    func transform(input: Input) -> Output {
        // 确定按钮启用条件：验证码 6 位 + 两次密码均 >= 6 位且一致 + 非加载中
        let codeValid = input.code.map { $0.count == 6 }
        let passwordValid = Observable.combineLatest(input.password, input.confirmPassword)
            .map { $0.count >= 6 && $1.count >= 6 && $0 == $1 }
        let confirmEnabled = Observable.combineLatest(codeValid, passwordValid, loadingRelay.asObservable()) {
            $0 && $1 && !$2
        }

        // 发送验证码
        input.sendCodeTap.subscribe(onNext: { [weak self] in
            self?.fetchCaptchaThenSendSms()
        }).disposed(by: disposeBag)

        // 点击确认
        input.confirmTap.withLatestFrom(Observable.combineLatest(input.code, input.password, input.confirmPassword))
            .subscribe(onNext: { [weak self] code, password, confirmPassword in
                self?.submitResetPassword(code: code, password: password, confirmPassword: confirmPassword)
            }).disposed(by: disposeBag)

        // 输入变化时清除错误提示
        Observable.merge(input.code.map { _ in }, input.password.map { _ in }, input.confirmPassword.map { _ in })
            .subscribe(onNext: { [weak self] _ in
                self?.errorRelay.accept("")
            }).disposed(by: disposeBag)

        return Output(
            confirmEnabled: confirmEnabled.asDriver(onErrorJustReturn: false),
            isLoading: loadingRelay.asDriver(),
            countdownText: countdownRelay.map {
                $0 > 0 ? "\(R.string.localizable.resend())(\($0)s)" : R.string.localizable.sendVerificationCode()
            }.asDriver(onErrorJustReturn: ""),
            isCountingDown: countdownRelay.map { $0 > 0 }.asDriver(onErrorJustReturn: false),
            resetResult: resetResultRelay.asSignal(),
            errorMessage: errorRelay.asSignal(),
            showCaptcha: captchaRelay.asSignal()
        )
    }

    // MARK: Captcha → Send SMS

    func fetchCaptchaThenSendSms() {
        loadingRelay.accept(true)
        AuthService.shared.getCaptcha(mobile: mobile) { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success(let c):
                    self?.cachedCaptchaCode = c.key
                    self?.captchaRelay.accept(CaptchaData(from: c))
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    /// 用户输入图片验证码后回调
    func sendSmsAfterCaptcha(captchaValue: String) {
        guard !cachedCaptchaCode.isEmpty else { return }
        loadingRelay.accept(true)
        AuthService.shared.sendSmsCaptcha(mobile: mobile, code: cachedCaptchaCode, value: captchaValue) { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success:
                    self?.startCountdown()
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    // MARK: Submit

    private func submitResetPassword(code: String, password: String, confirmPassword: String) {
        guard !code.isEmpty else {
            errorRelay.accept(R.string.localizable.pleaseEnterSMSCodeFirst())
            return
        }
        guard !password.isEmpty else {
            errorRelay.accept(R.string.localizable.pleaseEnterNewPasswordFirst())
            return
        }
        guard password.count >= 6 else {
            errorRelay.accept(R.string.localizable.passwordMustBeAtLeast6Characters())
            return
        }
        guard password == confirmPassword else {
            errorRelay.accept(R.string.localizable.passwordsDoNotMatch())
            return
        }

        loadingRelay.accept(true)
        errorRelay.accept("")

        AuthService.shared.forgetPassword(mobile: mobile, password: password, code: code) { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success:
                    self?.resetResultRelay.accept(true)
                case .failure(let err):
                    if case .smsCodeError = err {
                        self?.errorRelay.accept(R.string.localizable.incorrectVerificationCodePleaseTryAgain())
                    } else {
                        self?.errorRelay.accept(err.localizedDescription)
                    }
                }
            }
        }
    }

    // MARK: Countdown

    private func startCountdown() {
        countdownRelay.accept(60)
        timer?.dispose()
        timer = Observable<Int>.interval(.seconds(1), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self, self.countdownRelay.value > 0 else { return }
                self.countdownRelay.accept(self.countdownRelay.value - 1)
            })
    }

    deinit { timer?.dispose() }
}
