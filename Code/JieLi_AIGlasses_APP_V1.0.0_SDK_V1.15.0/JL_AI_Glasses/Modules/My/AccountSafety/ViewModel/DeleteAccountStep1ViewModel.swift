//
//  DeleteAccountStep1ViewModel.swift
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

final class DeleteAccountStep1ViewModel {

    // MARK: Output

    let mobileText = BehaviorRelay<String>(value: "")
    let deleteSuccess = PublishRelay<Void>()
    let errorMessage = PublishRelay<String>()

    // Captcha
    private let captchaRelay = PublishRelay<CaptchaData>()
    private let didSendSmsRelay = PublishRelay<Void>()

    var captchaSignal: Signal<CaptchaData> { captchaRelay.asSignal() }
    var didSendSms: Signal<Void> { didSendSmsRelay.asSignal() }

    private var cachedCaptchaKey: String = ""
    private let disposeBag = DisposeBag()

    // MARK: Methods

    func fetchCurrentMobile() {
        UserService.shared.getUserInfo { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let info):
                    self?.mobileText.accept(info.mobile ?? "")
                case .failure:
                    break
                }
            }
        }
    }

    func fetchCaptcha(mobile: String) {
        guard MobileNumberValidator.isValid(mobile) else { return }
        AuthService.shared.getCaptcha(mobile: mobile) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let c):
                    self?.cachedCaptchaKey = c.key
                    self?.captchaRelay.accept(CaptchaData(from: c))
                case .failure(let e):
                    self?.errorMessage.accept(e.localizedDescription)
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
                    self?.errorMessage.accept(e.localizedDescription)
                }
            }
        }
    }

    func destroyAccount(code: String) {
        guard !code.isEmpty else {
            errorMessage.accept(R.string.localizable.verificationCodeCannotBeEmpty())
            return
        }
        UserService.shared.destroyAccount(code: code) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.deleteSuccess.accept(())
                case .failure(let e):
                    self?.errorMessage.accept(e.localizedDescription)
                }
            }
        }
    }
}
