//
//  LoginViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxCocoa
import RxSwift
import RswiftResources

final class LoginViewModel {
    struct Input {
        let mobile: Observable<String>
        let password: Observable<String>
        let agreementAccepted: Observable<Bool>
        let actionTap: Observable<Void>
        let modeToggleTap: Observable<Void>
        let forgotPasswordTap: Observable<Void>
    }

    struct Output {
        let loginMode: Driver<LoginMode>
        let actionButtonEnabled: Driver<Bool>
        let actionButtonTitle: Driver<String>
        let isLoading: Driver<Bool>
        let loginResult: Signal<LoginResult>
        let errorMessage: Signal<String>
        let showCaptcha: Signal<CaptchaData>
        let navigateToVerifyCode: Signal<String>
        let passwordFieldHidden: Driver<Bool>
        let forgotPasswordHidden: Driver<Bool>
        let subtitleHidden: Driver<Bool>
        let bottomLeftText: Driver<String>
        let bottomRightHidden: Driver<Bool>
        let navigateToResetPassword: Signal<String>
        let agreementRequired: Signal<Void>
    }

    private let modeRelay: BehaviorRelay<LoginMode>

    init(initialMode: LoginMode = .password) {
        modeRelay = BehaviorRelay<LoginMode>(value: initialMode)
    }
    private let loadingRelay = BehaviorRelay<Bool>(value: false)
    private let loginResultRelay = PublishRelay<LoginResult>()
    private let errorRelay = PublishRelay<String>()
    private let captchaRelay = PublishRelay<CaptchaData>()
    private let verifyCodeRelay = PublishRelay<String>()
    private let resetPasswordRelay = PublishRelay<String>()
    private let agreementRequiredRelay = PublishRelay<Void>()
    private let disposeBag = DisposeBag()

    private var cachedMobile: String = ""
    private var isAgreementAccepted = false

    func transform(input: Input) -> Output {
        input.mobile.subscribe(onNext: { [weak self] in self?.cachedMobile = $0 }).disposed(by: disposeBag)
        input.agreementAccepted.subscribe(onNext: { [weak self] in self?.isAgreementAccepted = $0 }).disposed(by: disposeBag)

        input.modeToggleTap.subscribe(onNext: { [weak self] in
            self?.modeRelay.accept(self?.modeRelay.value == .password ? .sms : .password)
        }).disposed(by: disposeBag)

        let mobileValid = input.mobile.map { MobileNumberValidator.isValid($0) }
        let passwordValid = input.password.map { $0.count >= 6 && $0.count <= LoginInputField.passwordMaxLength }

        let btnEnabled = Observable.combineLatest(mobileValid, passwordValid, modeRelay.asObservable()) { m, p, mode in
            guard m else { return false }
            return mode == .sms ? true : p
        }

        let btnTitle = modeRelay.map { $0 == .password ? R.string.localizable.login() : R.string.localizable.getVerificationCode() }

        input.actionTap.withLatestFrom(Observable.combineLatest(modeRelay, input.password)).subscribe(onNext: { [weak self] (mode, password) in
            guard let self = self else { return }
            let mobile = self.cachedMobile
            guard self.isAgreementAccepted else {
                self.agreementRequiredRelay.accept(())
                return
            }
            guard !mobile.isEmpty else { self.errorRelay.accept(R.string.localizable.pleaseEnterMobileNumberFirst()); return }
            guard MobileNumberValidator.isValid(mobile) else {
                self.errorRelay.accept(R.string.localizable.invalidMobileNumberFormat())
                return
            }
            switch mode {
            case .password:
                guard !password.isEmpty else { self.errorRelay.accept(R.string.localizable.pleaseEnterPassword()); return }
                guard password.count <= LoginInputField.passwordMaxLength else {
                    self.errorRelay.accept(R.string.localizable.passwordCannotExceed13Characters())
                    return
                }
                self.performPasswordLogin(mobile: mobile, password: password)
            case .sms: self.fetchCaptcha()
            }
        }).disposed(by: disposeBag)

        input.forgotPasswordTap.withLatestFrom(input.mobile).subscribe(onNext: { [weak self] mobile in
            guard let self = self else { return }
            guard !mobile.isEmpty else {
                self.errorRelay.accept(R.string.localizable.pleaseEnterMobileNumberFirst())
                return
            }
            guard MobileNumberValidator.isValid(mobile) else {
                self.errorRelay.accept(R.string.localizable.invalidMobileNumberFormat())
                return
            }
            self.checkMobileAndNavigate(mobile: mobile)
        }).disposed(by: disposeBag)

        return Output(
            loginMode: modeRelay.asDriver(),
            actionButtonEnabled: btnEnabled.asDriver(onErrorJustReturn: false),
            actionButtonTitle: btnTitle.asDriver(onErrorJustReturn: ""),
            isLoading: loadingRelay.asDriver(),
            loginResult: loginResultRelay.asSignal(),
            errorMessage: errorRelay.asSignal(),
            showCaptcha: captchaRelay.asSignal(),
            navigateToVerifyCode: verifyCodeRelay.asSignal(),
            passwordFieldHidden: modeRelay.map { $0 == .sms }.asDriver(onErrorJustReturn: false),
            forgotPasswordHidden: modeRelay.map { $0 == .sms }.asDriver(onErrorJustReturn: false),
            subtitleHidden: modeRelay.map { $0 == .password }.asDriver(onErrorJustReturn: false),
            bottomLeftText: modeRelay.map { $0 == .password ? R.string.localizable.smsLoginRegister() : R.string.localizable.passwordLogin() }.asDriver(onErrorJustReturn: ""),
            bottomRightHidden: modeRelay.map { $0 == .sms }.asDriver(onErrorJustReturn: false),
            navigateToResetPassword: resetPasswordRelay.asSignal(),
            agreementRequired: agreementRequiredRelay.asSignal()
        )
    }

    // MARK: - Forgot Password Check

    private func checkMobileAndNavigate(mobile: String) {
        loadingRelay.accept(true)
        AuthService.shared.checkMobileStatus(mobile) { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success(let vo):
                    if vo.registered {
                        self?.resetPasswordRelay.accept(mobile)
                    } else {
                        self?.modeRelay.accept(.sms)
                        self?.errorRelay.accept(R.string.localizable.thisAccountIsNotRegistered())
                    }
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    func performPasswordLogin(mobile: String, password: String) {
        guard isAgreementAccepted else {
            agreementRequiredRelay.accept(())
            return
        }
        guard password.count <= LoginInputField.passwordMaxLength else {
            errorRelay.accept(R.string.localizable.passwordCannotExceed13Characters())
            return
        }
        loadingRelay.accept(true)
        AuthService.shared.passwordLogin(mobile: mobile, password: password) { [weak self] (result: Result<AppTokenVo, APIError>) in
            DispatchQueue.main.async {
                switch result {
                case .success(let resp):
                    self?.completeLogin(response: resp, mobile: mobile)
                case .failure(let err):
                    self?.loadingRelay.accept(false)
                    self?.loginResultRelay.accept(.failure(self?.fuzzyPasswordLoginError(err) ?? err))
                }
            }
        }
    }

    private func fuzzyPasswordLoginError(_ error: APIError) -> APIError {
        switch error {
        case .networkError, .timeout, .noNetwork:
            return error
        default:
            return .invalidPassword
        }
    }

    private func completeLogin(response: AppTokenVo, mobile: String) {
        TokenManager.shared.saveToken(response)
        AccountInfoCache.shared.lastLoginMobile = mobile
        UserService.shared.getUserInfo { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success:
                    self?.loginResultRelay.accept(.success(response))
                case .failure(let error):
                    self?.loginResultRelay.accept(.failure(error))
                }
            }
        }
    }

    func fetchCaptcha() {
        guard isAgreementAccepted else {
            agreementRequiredRelay.accept(())
            return
        }
        let mobile = cachedMobile
        guard !mobile.isEmpty else {
            errorRelay.accept(R.string.localizable.pleaseEnterMobileNumberFirst())
            return
        }
        loadingRelay.accept(true)
        AuthService.shared.getCaptcha(mobile: mobile) { [weak self] (result: Result<CaptchaResponse, APIError>) in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success(let c): self?.captchaRelay.accept(CaptchaData(from: c))
                case .failure(let e): self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    func sendSmsAfterCaptcha(mobile: String, captchaCode: String, captchaValue: String) {
        guard isAgreementAccepted else {
            agreementRequiredRelay.accept(())
            return
        }
        loadingRelay.accept(true)
        AuthService.shared.sendSmsCaptcha(mobile: mobile, code: captchaCode, value: captchaValue) { [weak self] (result: Result<Bool, APIError>) in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success:
                    self?.errorRelay.accept(R.string.localizable.verificationCodeSent())
                    self?.verifyCodeRelay.accept(mobile)
                case .failure(let e): self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    /// 设置登录模式（供外部调用，如重置密码后返回）
    func setMode(_ mode: LoginMode) {
        modeRelay.accept(mode)
    }
}
