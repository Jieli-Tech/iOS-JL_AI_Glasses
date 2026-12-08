//
//  ChangePhoneStep2ViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxCocoa
import RxSwift
import RswiftResources

final class ChangePhoneStep2ViewModel {

    struct Input {
        let newMobile: Observable<String>
        let code: Observable<String>
        let confirmTap: Observable<Void>
    }

    struct Output {
        let confirmEnabled: Driver<Bool>
        let bindSuccess: Signal<Bool>
        let errorMessage: Signal<String>
    }

    private let changeKey: String

    private let bindSuccessRelay = PublishRelay<Bool>()
    private let errorRelay = PublishRelay<String>()

    private let captchaRelay = PublishRelay<CaptchaData>()
    private let didSendSmsRelay = PublishRelay<Void>()

    var captchaSignal: Signal<CaptchaData> { captchaRelay.asSignal() }
    var didSendSms: Signal<Void> { didSendSmsRelay.asSignal() }

    private var cachedCaptchaKey: String = ""
    private let disposeBag = DisposeBag()

    init(changeKey: String) {
        self.changeKey = changeKey
    }

    func transform(input: Input) -> Output {
        let mobileValid = input.newMobile.map { MobileNumberValidator.isValid($0) }
        let codeValid = input.code.map { $0.count >= 4 }
        let confirmEnabled = Observable.combineLatest(mobileValid, codeValid) { $0 && $1 }

        input.confirmTap
            .withLatestFrom(Observable.combineLatest(input.newMobile, input.code))
            .subscribe(onNext: { [weak self] mobile, code in
                self?.submitChangeMobile(mobile: mobile, code: code)
            }).disposed(by: disposeBag)

        return Output(
            confirmEnabled: confirmEnabled.asDriver(onErrorJustReturn: false),
            bindSuccess: bindSuccessRelay.asSignal(),
            errorMessage: errorRelay.asSignal()
        )
    }

    // MARK: Captcha

    func fetchCaptcha(mobile: String) {
        guard MobileNumberValidator.isValid(mobile) else { return }
        AuthService.shared.getCaptcha(mobile: mobile) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let c):
                    self?.cachedCaptchaKey = c.key
                    self?.captchaRelay.accept(CaptchaData(from: c))
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    func sendSmsAfterCaptcha(mobile: String, captchaKey: String, captchaValue: String) {
        AuthService.shared.sendSmsCaptcha(mobile: mobile, code: captchaKey, value: captchaValue) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.didSendSmsRelay.accept(())
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }

    // MARK: Submit

    private func submitChangeMobile(mobile: String, code: String) {
        guard !mobile.isEmpty else {
            errorRelay.accept(R.string.localizable.pleaseEnterMobileNumberFirst())
            return
        }
        guard MobileNumberValidator.isValid(mobile) else {
            errorRelay.accept(R.string.localizable.invalidMobileNumberFormat())
            return
        }
        guard !code.isEmpty else {
            errorRelay.accept(R.string.localizable.verificationCodeCannotBeEmpty())
            return
        }

        UserService.shared.changeMobile(key: changeKey, mobile: mobile, code: code) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.bindSuccessRelay.accept(true)
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }
}
