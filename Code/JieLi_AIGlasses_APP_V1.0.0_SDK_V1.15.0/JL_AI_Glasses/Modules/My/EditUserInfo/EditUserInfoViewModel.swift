//
//  EditUserInfoViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxCocoa
import RxSwift
import UIKit
import RswiftResources

final class EditUserInfoViewModel {

    // MARK: - Input

    struct Input {
        let avatarTap: Observable<Void>
        let usernameTap: Observable<Void>
        let genderTap: Observable<Void>
        let birthdayTap: Observable<Void>
    }

    // MARK: - Output

    struct Output {
        /// 头像 URL
        let avatarURL: Driver<String?>
        /// 头像展示图（本地已保存头像或本次新选头像）
        let avatarDisplayImage: Driver<UIImage?>
        /// 用户名
        let username: Driver<String>
        /// 性别文字
        let genderText: Driver<String>
        /// 生日文字
        let birthdayText: Driver<String>
        /// 加载中
        let isLoading: Driver<Bool>
        /// 错误提示
        let errorMessage: Signal<String>
        /// 导航：头像编辑
        let navigateToAvatarEdit: Signal<Void>
        /// 导航：用户名编辑
        let navigateToUsernameEdit: Signal<String>
        /// 导航：性别编辑
        let navigateToGenderEdit: Signal<Gender?>
        /// 导航：生日编辑
        let navigateToBirthdayEdit: Signal<Date?>
    }

    // MARK: - Properties

    private let loadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorRelay = PublishRelay<String>()
    private let avatarURLRelay = BehaviorRelay<String?>(value: nil)
    private let avatarDisplayRelay = BehaviorRelay<UIImage?>(value: nil)
    private let usernameRelay = BehaviorRelay<String>(value: "")
    private let genderRelay = BehaviorRelay<Gender?>(value: nil)
    private let birthdayRelay = BehaviorRelay<String?>(value: nil)
    private let birthdayDateRelay = BehaviorRelay<Date?>(value: nil)

    private let avatarEditRelay = PublishRelay<Void>()
    private let usernameEditRelay = PublishRelay<String>()
    private let genderEditRelay = PublishRelay<Gender?>()
    private let birthdayEditRelay = PublishRelay<Date?>()

    private let disposeBag = DisposeBag()

    /// 初始数据快照，用于 dirty 检测
    private var initialUsername: String?
    private var initialGender: Gender?
    private var initialBirthday: String?
    /// 本次会话是否重新选择过头像
    private var hasPickedNewAvatar = false

    /// 界面展示格式 "yyyy/MM/dd"
    private let displayDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy/MM/dd"
        return f
    }()

    /// 本地库与服务端统一格式 "yyyy-MM-dd"
    private let serverDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    // MARK: - Public

    /// 是否有未提交的修改
    var isDirty: Bool {
        let nameChanged = usernameRelay.value != initialUsername
        let genderChanged = genderRelay.value != initialGender
        let bdChanged = birthdayRelay.value != initialBirthday
        return nameChanged || genderChanged || bdChanged || hasPickedNewAvatar
    }

    /// 收集当前所有字段用于提交
    func collectSubmitData() -> (username: String?, gender: Int?, birthday: String?) {
        return (
            username: usernameRelay.value.isEmpty ? nil : usernameRelay.value,
            gender: genderRelay.value?.rawValue,
            birthday: birthdayRelay.value.flatMap(toServerBirthday)
        )
    }

    // MARK: - Load

    /// 从本地 DB 读取用户信息填充 UI
    func loadUserInfo() {
        if let cached = UserDatabaseManager.shared.query() {
            applyUserInfo(cached, cacheSnapshot: true)
        }
    }

    /// 全量应用 UserInfoVo 到 UI relays（DB 载入 / 首次无缓存时使用）
    private func applyUserInfo(_ info: UserInfoVo, cacheSnapshot: Bool) {
        // 本地头像优先：本地已存在头像文件时不再使用服务端 URL，避免被网络值覆盖
        if let localAvatar = UserDatabaseManager.shared.localAvatarImage(userId: info.id) {
            avatarDisplayRelay.accept(localAvatar)
            avatarURLRelay.accept(nil)
        } else {
            avatarDisplayRelay.accept(nil)
            avatarURLRelay.accept(info.avatar)
        }
        usernameRelay.accept(info.username ?? "")
        if let g = info.gender, let gender = Gender(rawValue: g) {
            genderRelay.accept(gender)
        }
        if let bd = info.birthday, !bd.isEmpty {
            birthdayRelay.accept(formatBirthdayDisplay(bd))
            if let date = parseBirthday(bd) {
                birthdayDateRelay.accept(date)
            }
        }
        if cacheSnapshot {
            initialUsername = info.username ?? ""
            initialGender = genderRelay.value
            initialBirthday = birthdayRelay.value
            hasPickedNewAvatar = false
        }
    }

    // MARK: - Update avatar

    func updateAvatar(_ image: UIImage) {
        // 头像在本地按用户持久化，服务端接口暂不支持头像字段
        UserDatabaseManager.shared.saveLocalAvatar(image)
        avatarDisplayRelay.accept(image)
        hasPickedNewAvatar = true
    }

    // MARK: - Update username

    func updateUsername(_ name: String) {
        UserDatabaseManager.shared.updateUsername(name)
        usernameRelay.accept(name)
    }

    // MARK: - Update gender

    func updateGender(_ gender: Gender) {
        UserDatabaseManager.shared.updateGender(gender.rawValue)
        genderRelay.accept(gender)
    }

    // MARK: - Update birthday

    func updateBirthday(_ date: Date) {
        let display = displayDateFormatter.string(from: date)
        let serverValue = serverDateFormatter.string(from: date)
        UserDatabaseManager.shared.updateBirthday(serverValue)
        birthdayDateRelay.accept(date)
        birthdayRelay.accept(display)
    }

    // MARK: - Transform

    func transform(input: Input) -> Output {
        input.avatarTap
            .subscribe(onNext: { [weak self] in self?.avatarEditRelay.accept(()) })
            .disposed(by: disposeBag)

        input.usernameTap
            .withLatestFrom(usernameRelay)
            .subscribe(onNext: { [weak self] name in
                self?.usernameEditRelay.accept(name)
            })
            .disposed(by: disposeBag)

        input.genderTap
            .withLatestFrom(genderRelay)
            .subscribe(onNext: { [weak self] gender in
                self?.genderEditRelay.accept(gender)
            })
            .disposed(by: disposeBag)

        input.birthdayTap
            .withLatestFrom(birthdayDateRelay)
            .subscribe(onNext: { [weak self] date in
                self?.birthdayEditRelay.accept(date)
            })
            .disposed(by: disposeBag)

        return Output(
            avatarURL: avatarURLRelay.asDriver(),
            avatarDisplayImage: avatarDisplayRelay.asDriver(),
            username: usernameRelay.map { $0.isEmpty ? R.string.localizable.pleaseEnterUsername() : $0 }.asDriver(onErrorJustReturn: ""),
            genderText: genderRelay.map { g in
                guard let g = g else { return R.string.localizable.pleaseSelect() }
                return g == .male ? R.string.localizable.male() : R.string.localizable.female()
            }.asDriver(onErrorJustReturn: ""),
            birthdayText: birthdayRelay.map { $0 ?? R.string.localizable.pleaseSelect() }.asDriver(onErrorJustReturn: ""),
            isLoading: loadingRelay.asDriver(),
            errorMessage: errorRelay.asSignal(),
            navigateToAvatarEdit: avatarEditRelay.asSignal(),
            navigateToUsernameEdit: usernameEditRelay.asSignal(),
            navigateToGenderEdit: genderEditRelay.asSignal(),
            navigateToBirthdayEdit: birthdayEditRelay.asSignal()
        )
    }

    // MARK: - Helpers

    /// 服务端/本地生日 "1998-03-17" → 展示格式 "1998/03/17"，同时兼容已有的斜杠格式
    private func formatBirthdayDisplay(_ rawFormat: String) -> String {
        let parts = rawFormat
            .replacingOccurrences(of: "/", with: "-")
            .components(separatedBy: "-")
        guard parts.count == 3 else { return rawFormat }
        return "\(parts[0])/\(parts[1])/\(parts[2])"
    }

    /// 生日字符串 → Date，兼容 "yyyy-MM-dd" 与 "yyyy/MM/dd"
    private func parseBirthday(_ rawFormat: String) -> Date? {
        return serverDateFormatter.date(from: normalizeBirthday(rawFormat))
    }

    /// 展示格式 "yyyy/MM/dd" → 服务端格式 "yyyy-MM-dd"，已经是规范格式时原样返回
    private func toServerBirthday(_ rawFormat: String) -> String? {
        guard let date = parseBirthday(rawFormat) else { return rawFormat }
        return serverDateFormatter.string(from: date)
    }

    private func normalizeBirthday(_ rawFormat: String) -> String {
        return rawFormat.replacingOccurrences(of: "/", with: "-")
    }
}
