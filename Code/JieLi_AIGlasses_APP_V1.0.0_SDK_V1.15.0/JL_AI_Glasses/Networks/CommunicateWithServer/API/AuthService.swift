//
//  AuthService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RswiftResources

// MARK: - Protocol (保持兼容)

protocol AuthServiceProtocol {
    func sendSmsCode(mobile: String, key: String?, captcha: String?, completion: @escaping (Result<Bool, APIError>) -> Void)
    func checkMobileStatus(_ mobile: String, completion: @escaping (Result<CheckMobileStatusVo, APIError>) -> Void)
    func register(mobile: String, password: String, code: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void)
    func passwordLogin(mobile: String, password: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void)
    func smsLogin(mobile: String, code: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void)
    func forgetPassword(mobile: String, password: String, code: String, completion: @escaping (Result<Bool, APIError>) -> Void)
    func refreshToken(completion: @escaping (Result<AppTokenVo, APIError>) -> Void)
}

// MARK: - AuthService

final class AuthService: AuthServiceProtocol {

    static let shared = AuthService()
    private let net = NetworkManager.shared
    private init() {}

    // MARK: 发送短信验证码

    func sendSmsCode(mobile: String, key: String?, captcha: String?, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        guard MobileNumberValidator.isValid(mobile) else { completion(.failure(.invalidParameters(R.string.localizable.invalidMobileNumberFormat()))); return }

        net.request(route: .sendCode(mobile: mobile, key: key, captcha: captcha)) { (result: Result<BoolResponse, APIError>) in
            completion(result.map { $0.value })
        }
    }

    // MARK: 检查手机号状态

    func checkMobileStatus(_ mobile: String, completion: @escaping (Result<CheckMobileStatusVo, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        net.request(route: .checkMobileRegistered(mobile: mobile), completion: completion)
    }

    // MARK: 手机注册

    func register(mobile: String, password: String, code: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        guard MobileNumberValidator.isValid(mobile) else { completion(.failure(.invalidParameters(R.string.localizable.invalidMobileNumberFormat()))); return }
        guard !password.isEmpty else { completion(.failure(.newPasswordRequired)); return }
        guard password.count >= 6 else { completion(.failure(.invalidParameters(R.string.localizable.passwordMustBeAtLeast6Characters()))); return }
        guard !code.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.verificationCodeCannotBeEmpty()))); return }

        JLLogManager.logLevel(.DEBUG,content: "[register] mobile: \(mobile), password: \(password), code: \(code)")

        net.request(route: .registerByMobile(mobile: mobile, password: password, code: code)) { [weak self] (result: Result<AppTokenVo, APIError>) in
            if case .success(let vo) = result {
                JLLogManager.logLevel(.DEBUG,content: "[register] token: \(vo.accessToken)")
                self?.storeToken(vo)
            }
            completion(result)
        }
    }

    // MARK: 账号密码登录

    func passwordLogin(mobile: String, password: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        guard MobileNumberValidator.isValid(mobile) else { completion(.failure(.invalidParameters(R.string.localizable.invalidMobileNumberFormat()))); return }
        guard !password.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.passwordCannotBeEmpty()))); return }

        JLLogManager.logLevel(.DEBUG,content: "[passwordLogin] mobile: \(mobile), password: \(password)")

        net.request(route: .loginByPassword(mobile: mobile, password: password)) { [weak self] (result: Result<AppTokenVo, APIError>) in
            if case .success(let vo) = result {
                JLLogManager.logLevel(.DEBUG,content: "[passwordLogin] token: \(vo.accessToken)")
                self?.storeToken(vo)
            }
            completion(result)
        }
    }

    // MARK: 手机验证码登录

    func smsLogin(mobile: String, code: String, completion: @escaping (Result<AppTokenVo, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        guard MobileNumberValidator.isValid(mobile) else { completion(.failure(.invalidParameters(R.string.localizable.invalidMobileNumberFormat()))); return }
        guard !code.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.verificationCodeCannotBeEmpty()))); return }

        JLLogManager.logLevel(.DEBUG,content: "[smsLogin] mobile: \(mobile), code: \(code)")

        net.request(route: .loginByMobile(mobile: mobile, code: code)) { [weak self] (result: Result<AppTokenVo, APIError>) in
            if case .success(let vo) = result {
                JLLogManager.logLevel(.DEBUG,content: "[smsLogin] token: \(vo.accessToken)")
                self?.storeToken(vo)
            }
            completion(result)
        }
    }

    // MARK: 忘记密码

    func forgetPassword(mobile: String, password: String, code: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        guard !password.isEmpty else { completion(.failure(.newPasswordRequired)); return }
        guard !code.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.verificationCodeCannotBeEmpty()))); return }

        net.request(route: .forgetPassword(mobile: mobile, password: password, code: code)) { (result: Result<BoolResponse, APIError>) in
            completion(result.map { $0.value })
        }
    }

    // MARK: 刷新 Token

    func refreshToken(completion: @escaping (Result<AppTokenVo, APIError>) -> Void) {
        JLLogManager.logLevel(.DEBUG,content:"[refreshToken] requesting...")
        net.request(route: .refreshToken) { [weak self] (result: Result<AppTokenVo, APIError>) in
            if case .success(let vo) = result {
                self?.storeToken(vo)
            }
            completion(result)
        }
    }

    // MARK: Captcha

    /// 获取图片验证码
    /// - Parameter mobile: 手机号
    /// - Parameter completion: 返回 key（后续发送短信时回传）和 base64 图片
    func getCaptcha(mobile: String, completion: @escaping (Result<CaptchaResponse, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        net.request(route: .captcha(mobile: mobile), completion: completion)
    }

    /// 图片验证码本地校验（非服务端校验，服务端在发送短信时验证 captcha）
    func checkCaptcha(code: String, value: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        // 验证码的正确性由服务端在 sendSmsCode 时通过 key + captcha 参数校验
        completion(.success(true))
    }

    func sendSmsCaptcha(mobile: String, code: String, value: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        sendSmsCode(mobile: mobile, key: code, captcha: value, completion: completion)
    }

    // MARK: - Private

    private func storeToken(_ vo: AppTokenVo) {
        JLLogManager.logLevel(.DEBUG,content: "[storeToken] token: \(vo.accessToken)")
        JWTStorage.shared.accessToken = vo.accessToken
    }
}
