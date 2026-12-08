//
//  AuthValidator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// Token 有效性验证器
///
/// 不依赖客户端本地时间戳判断 token 是否过期。
/// 正确做法：直接拿现有 token 去调用 refreshToken 接口：
///   - 刷新成功 → token 有效，存储新 token
///   - 刷新失败 → token 已失效
final class AuthValidator {
    static let shared = AuthValidator()
    private init() {}

    func validate(completion: @escaping (TokenValidationResult) -> Void) {
        let tm = TokenManager.shared
        guard tm.accessToken != nil else {
            completion(.invalid)
            return
        }

        // 直接尝试刷新，由服务端判断 token 是否有效
        AuthService.shared.refreshToken { result in
            switch result {
            case .success(let r):
                TokenManager.shared.refreshToken(r)
                UserService.shared.getUserInfo { infoResult in
                    if case .failure(let error) = infoResult {
                        JLLogManager.logLevel(.ERROR, content: "[AuthValidator] 获取用户信息失败: \(error.localizedDescription)")
                    }
                    completion(.refreshed)
                }
            case .failure:
                completion(.invalid)
            }
        }
    }
}
