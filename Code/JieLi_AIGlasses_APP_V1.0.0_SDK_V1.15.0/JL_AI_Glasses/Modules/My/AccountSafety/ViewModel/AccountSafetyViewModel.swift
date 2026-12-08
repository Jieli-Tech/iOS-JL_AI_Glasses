//
//  AccountSafetyViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift
import RxRelay
import RswiftResources

final class AccountSafetyViewModel {

    // MARK: Output

    /// 手机号文本
    let mobileText = BehaviorRelay<String>(value: "")

    /// 当前手机号
    var currentMobile: String {
        mobileText.value
    }

    private let disposeBag = DisposeBag()

    // MARK: Methods

    func fetchUserMobile() {
        // 先从本地 DB 读取，立即显示
        if let cached = UserDatabaseManager.shared.query(), let mobile = cached.mobile {
            mobileText.accept(mobile)
        }

        UserService.shared.getUserInfo { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let info):
                    self?.mobileText.accept(info.mobile ?? "")
                case .failure:
                    // 网络失败时保持 DB 缓存值（已在上方设置）
                    break
                }
            }
        }
    }
}
