//
//  VerifyCodeViewModel.swift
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
import UIKit

final class VerifyCodeViewModel {
    struct Input {
        let code: Observable<String>
        let resendTap: Observable<Void>
    }

    struct Output {
        let mobileTail: String
        let countdownText: Driver<String>
        let isCountingDown: Driver<Bool>
        let loginResult: Signal<LoginResult>
        let codeError: Signal<Void>
        let isLoading: Driver<Bool>
        let showCaptchaForResend: Signal<CaptchaData>
        let errorMessage: Signal<String>
    }

    private let mobile: String
    private let countdownRelay = BehaviorRelay<Int>(value: 120)
    private let loginResultRelay = PublishRelay<LoginResult>()
    private let codeErrorRelay = PublishRelay<Void>()
    private let loadingRelay = BehaviorRelay<Bool>(value: false)
    private let captchaResendRelay = PublishRelay<CaptchaData>()
    private let errorRelay = PublishRelay<String>()
    private var timer: Disposable?
    private var countdownEndDate: Date?
    private var cachedCaptchaCode: String = ""
    private let disposeBag = DisposeBag()

    /// 手机号是否已注册（nil = 检查中）
    private var isRegistered: Bool?

    var mobileTail: String { String(mobile.suffix(4)) }

    init(mobile: String) {
        self.mobile = mobile
        checkRegistrationStatus()
    }

    // MARK: - 注册状态检查

    private func checkRegistrationStatus() {
        AuthService.shared.checkMobileStatus(mobile) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let vo):
                    self?.isRegistered = vo.registered
                    JLLogManager.logLevel(.INFO, content: "[CodeVM] 手机号注册状态: \(vo.registered ? "已注册" : "未注册")")
                case .failure(let e):
                    JLLogManager.logLevel(.ERROR, content: "[CodeVM] 查询注册状态失败: \(e.localizedDescription)")
                    self?.isRegistered = nil // 未知时走登录流程
                }
            }
        }
    }

    func transform(input: Input) -> Output {
        startCountdown()

        input.code.filter { $0.count == 6 }.subscribe(onNext: { [weak self] code in
            self?.performLoginOrRegister(code: code)
        }).disposed(by: disposeBag)

        input.resendTap.subscribe(onNext: { [weak self] in
            self?.fetchCaptchaForResend()
        }).disposed(by: disposeBag)

        NotificationCenter.default.rx
            .notification(UIApplication.didBecomeActiveNotification)
            .subscribe(onNext: { [weak self] _ in
                self?.updateCountdown()
            })
            .disposed(by: disposeBag)

        return Output(
            mobileTail: mobileTail,
            countdownText: countdownRelay.map { $0 > 0 ? "\($0)S" : R.string.localizable.resendVerificationCode() }.asDriver(onErrorJustReturn: ""),
            isCountingDown: countdownRelay.map { $0 > 0 }.asDriver(onErrorJustReturn: false),
            loginResult: loginResultRelay.asSignal(),
            codeError: codeErrorRelay.asSignal(),
            isLoading: loadingRelay.asDriver(),
            showCaptchaForResend: captchaResendRelay.asSignal(),
            errorMessage: errorRelay.asSignal()
        )
    }

    // MARK: - 登录 / 注册

    private func performLoginOrRegister(code: String) {
        loadingRelay.accept(true)

        if isRegistered == true {
            // 已注册 → 直接登录
            performSmsLogin(code: code)
        } else {
            // 未注册（或未知） → 先注册再走登录
            performSmsRegister(code: code)
        }
    }

    private func performSmsLogin(code: String) {
        AuthService.shared.smsLogin(mobile: mobile, code: code) { [weak self] (result: Result<AppTokenVo, APIError>) in
            DispatchQueue.main.async {
                switch result {
                case .success(let resp):
                    self?.completeLogin(response: resp)
                case .failure(let err):
                    self?.loadingRelay.accept(false)
                    if case .smsCodeError = err {
                        self?.handleCodeError()
                    } else {
                        self?.loginResultRelay.accept(.failure(err))
                    }
                }
            }
        }
    }

    /// 未注册 → 随机密码注册，注册成功即返回 token
    private func performSmsRegister(code: String) {
        let password = generateRandomPassword()
        JLLogManager.logLevel(.INFO, content: "[CodeVM] 自动注册 mobile=\(mobile)")
        AuthService.shared.register(mobile: mobile, password: password, code: code) { [weak self] (result: Result<AppTokenVo, APIError>) in
            DispatchQueue.main.async {
                switch result {
                case .success(let resp):
                    self?.completeLogin(response: resp)
                case .failure(let err):
                    self?.loadingRelay.accept(false)
                    if case .smsCodeError = err {
                        self?.handleCodeError()
                    } else {
                        self?.loginResultRelay.accept(.failure(err))
                    }
                }
            }
        }
    }

    private func completeLogin(response: AppTokenVo) {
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

    /// 生成 8 位随机密码（大小写字母 + 数字）
    private func generateRandomPassword() -> String {
        let chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        return String((0..<8).map { _ in chars.randomElement()! })
    }

    // MARK: - 验证码错误

    private func handleCodeError() {
        timer?.dispose()
        timer = nil
        countdownEndDate = nil
        countdownRelay.accept(0)
        codeErrorRelay.accept(())
    }

    // MARK: - 重新发送

    func fetchCaptchaForResend() {
        loadingRelay.accept(true)
        AuthService.shared.getCaptcha(mobile: mobile) { [weak self] (result: Result<CaptchaResponse, APIError>) in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success(let c):
                    self?.cachedCaptchaCode = c.key
                    self?.captchaResendRelay.accept(CaptchaData(from: c))
                case .failure(let e):
                    JLLogManager.logLevel(.ERROR, content: "[CodeVM] captcha failed: \(e.localizedDescription)")
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    func confirmCaptchaAndResend(value: String) {
        guard !cachedCaptchaCode.isEmpty else { return }
        loadingRelay.accept(true)
        AuthService.shared.checkCaptcha(code: cachedCaptchaCode, value: value) { [weak self] (checkResult: Result<Bool, APIError>) in
            guard let self = self else { return }
            switch checkResult {
            case .success:
                AuthService.shared.sendSmsCaptcha(mobile: self.mobile, code: self.cachedCaptchaCode, value: value) { (sendResult: Result<Bool, APIError>) in
                    DispatchQueue.main.async {
                        self.loadingRelay.accept(false)
                        switch sendResult {
                        case .success:
                            self.startCountdown()
                            self.errorRelay.accept(R.string.localizable.verificationCodeSent())
                        case .failure(let e):
                            JLLogManager.logLevel(.ERROR, content: "[CodeVM] resend failed: \(e.localizedDescription)")
                            self.errorRelay.accept(e.localizedDescription)
                        }
                    }
                }
            case .failure(let e):
                DispatchQueue.main.async {
                    self.loadingRelay.accept(false)
                    JLLogManager.logLevel(.ERROR, content: "[CodeVM] captcha check failed: \(e.localizedDescription)")
                    self.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    // MARK: - 倒计时

    func startCountdown() {
        countdownEndDate = Date().addingTimeInterval(120)
        timer?.dispose()
        timer = Observable<Int>.interval(.seconds(1), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.updateCountdown()
            })
        updateCountdown()
    }

    private func updateCountdown() {
        guard let endDate = countdownEndDate else { return }
        let remaining = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
        if countdownRelay.value != remaining {
            countdownRelay.accept(remaining)
        }
        if remaining == 0 {
            countdownEndDate = nil
            timer?.dispose()
            timer = nil
        }
    }

    deinit { timer?.dispose() }
}
