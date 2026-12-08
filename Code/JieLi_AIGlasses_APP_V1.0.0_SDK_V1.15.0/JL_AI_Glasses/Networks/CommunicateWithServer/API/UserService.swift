//
//  UserService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RswiftResources

/// 用户相关接口服务
final class UserService {

    static let shared = UserService()
    private let net = NetworkManager.shared
    private init() {}

    // MARK: 绑定手机号

    func bindMobile(mobile: String, password: String, code: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        net.request(route: .bindMobile(mobile: mobile, password: password, code: code)) { (r: Result<BoolResponse, APIError>) in completion(r.map(\.value)) }
    }

    // MARK: 解绑手机号

    func unbindMobile(completion: @escaping (Result<Bool, APIError>) -> Void) {
        net.request(route: .unbindMobile) { (r: Result<BoolResponse, APIError>) in completion(r.map(\.value)) }
    }

    // MARK: 修改手机号（先验证原号）

    func authMobile(code: String, completion: @escaping (Result<ChangeMobileKeyVo, APIError>) -> Void) {
        guard !code.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.verificationCodeCannotBeEmpty()))); return }
        net.request(route: .authMobile(code: code), completion: completion)
    }

    func changeMobile(key: String, mobile: String, code: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !mobile.isEmpty else { completion(.failure(.mobileRequired)); return }
        net.request(route: .changeMobile(key: key, mobile: mobile, code: code)) { (r: Result<BoolResponse, APIError>) in completion(r.map(\.value)) }
    }

    // MARK: 修改密码

    func changePassword(oldPass: String, newPass: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !oldPass.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.oldPasswordIsIncorrect()))); return }
        guard !newPass.isEmpty else { completion(.failure(.newPasswordRequired)); return }
        net.request(route: .changePassword(oldPass: oldPass, newPass: newPass)) { (r: Result<BoolResponse, APIError>) in completion(r.map(\.value)) }
    }

    // MARK: 获取用户信息

    func getUserInfo(completion: @escaping (Result<UserInfoVo, APIError>) -> Void) {
        net.request(route: .userInfo) { (result: Result<UserInfoVo, APIError>) in
            if case .success(let info) = result {
                UserDatabaseManager.shared.merge(info)
                DeviceDatabaseManager.shared.currentUserId = info.id
                JLLogManager.logLevel(.DEBUG, content: "getUserInfo 已写入本地数据库, userId=\(info.id)")
            }
            completion(result)
        }
    }

    // MARK: 获取已绑定设备

    func getUserDevices(completion: @escaping (Result<[BindDeviceVo], APIError>) -> Void) {
        net.request(route: .userDevices, completion: completion)
    }

    // MARK: 注销账号

    func destroyAccount(code: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        guard !code.isEmpty else { completion(.failure(.invalidParameters(R.string.localizable.verificationCodeCannotBeEmpty()))); return }
        net.request(route: .destroyAccount(code: code)) { (r: Result<BoolResponse, APIError>) in completion(r.map(\.value)) }
    }

    // MARK: 更新用户信息

    func updateUserInfo(username: String?, gender: Int?, birthday: String?, completion: @escaping (Result<UserInfoVo, APIError>) -> Void) {
        let info = UpdateUserInfoRequest(username: username, gender: gender, birthday: birthday)
        net.request(route: .updateUserInfo(info: info)) { (result: Result<UserInfoVo, APIError>) in
            if case .success(let userInfo) = result {
                UserDatabaseManager.shared.merge(userInfo)
                JLLogManager.logLevel(.DEBUG, content: "updateUserInfo 已写入本地数据库")
            }
            completion(result)
        }
    }
}
