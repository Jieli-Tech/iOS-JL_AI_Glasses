//
//  DeviceService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/14.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 设备绑定相关接口服务（仅主用户）
final class DeviceService {

    static let shared = DeviceService()
    private let net = NetworkManager.shared
    private init() {}

    // MARK: 主用户绑定

    func masterBind(deviceUuid: String, deviceName: String, info: String, completion: @escaping (Result<Bool, APIError>) -> Void) {
        net.request(route: .masterBind(deviceUuid: deviceUuid, deviceName: deviceName, info: info)) { (r: Result<BoolResponse, APIError>) in
            completion(r.map(\.value))
        }
    }

    // MARK: 主用户解绑

    func masterUnbind(relateId: Int64, completion: @escaping (Result<Bool, APIError>) -> Void) {
        net.request(route: .masterUnbind(relateId: relateId)) { (r: Result<BoolResponse, APIError>) in
            completion(r.map(\.value))
        }
    }

    // MARK: 获取设备准许证

    func getLicense(deviceId: Int64, completion: @escaping (Result<LicenseVo, APIError>) -> Void) {
        net.request(route: .license(deviceId: deviceId), completion: completion)
    }

    // MARK: 更新设备准许证

    func updateLicense(deviceId: Int64, completion: @escaping (Result<LicenseVo, APIError>) -> Void) {
        net.request(route: .updateLicense(deviceId: deviceId), completion: completion)
    }
}
