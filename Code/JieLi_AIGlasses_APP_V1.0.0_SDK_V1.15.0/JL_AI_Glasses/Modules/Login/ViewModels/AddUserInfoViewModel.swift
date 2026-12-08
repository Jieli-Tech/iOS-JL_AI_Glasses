//
//  AddUserInfoViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxCocoa
import RxSwift
import RswiftResources

final class AddUserInfoViewModel {

    // MARK: Input

    struct Input {
        let username: Observable<String>
        let genderTap: Observable<Gender>
        let birthday: Observable<Date>
        let skipTap: Observable<Void>
        let submitTap: Observable<Void>
    }

    // MARK: Output

    struct Output {
        /// 提交按钮是否可用（用户名不为空即可）
        let submitEnabled: Driver<Bool>
        let isLoading: Driver<Bool>
        /// 错误提示（空字符串时 errorLabel 隐藏）
        let errorMessage: Signal<String>
        /// 提交结果
        let submitResult: Signal<Bool>
        /// 跳过 → 进入主页
        let skipResult: Signal<Void>
        /// 性别选中态 (男 = true, 女 = false)
        let isMaleSelected: Driver<Bool>
        /// 生日展示文字
        let birthdayText: Driver<String>
    }

    // MARK: Properties

    private let loadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorRelay = PublishRelay<String>()
    private let submitResultRelay = PublishRelay<Bool>()
    private let skipRelay = PublishRelay<Void>()
    private let isMaleRelay = BehaviorRelay<Bool>(value: true)
    private let birthdayRelay = BehaviorRelay<Date>(value: Date())
    private let disposeBag = DisposeBag()

    // MARK: Transform

    func transform(input: Input) -> Output {
        // 用户名输入
        let username = BehaviorRelay<String>(value: "")
        input.username.subscribe(onNext: { v in
            let trimmed = String(v.prefix(20))
            if trimmed != v { username.accept(trimmed) }
            username.accept(trimmed)
        }).disposed(by: disposeBag)

        // 性别选择
        input.genderTap.subscribe(onNext: { [weak self] g in
            self?.isMaleRelay.accept(g == .male)
        }).disposed(by: disposeBag)

        // 生日
        input.birthday.subscribe(onNext: { [weak self] d in
            self?.birthdayRelay.accept(d)
        }).disposed(by: disposeBag)

        // 跳过
        input.skipTap.subscribe(onNext: { [weak self] in
            self?.skipRelay.accept(())
        }).disposed(by: disposeBag)

        // 提交按钮启用条件：用户名非空 + 非加载中
        let submitEnabled = Observable.combineLatest(username.asObservable(), loadingRelay.asObservable()) { !$0.isEmpty && !$1 }

        // 生日展示文字
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let birthdayText = birthdayRelay.map { dateFormatter.string(from: $0) }.asDriver(onErrorJustReturn: "")

        // 提交
        input.submitTap.withLatestFrom(Observable.combineLatest(
            username.asObservable(),
            isMaleRelay.asObservable(),
            birthdayRelay.asObservable()
        )).subscribe(onNext: { [weak self] username, isMale, birthday in
            self?.submit(username: username, gender: isMale ? 1 : 0, birthday: birthday)
        }).disposed(by: disposeBag)

        // 输入变化时清除错误
        username.asObservable().subscribe(onNext: { [weak self] _ in
            self?.errorRelay.accept("")
        }).disposed(by: disposeBag)

        return Output(
            submitEnabled: submitEnabled.asDriver(onErrorJustReturn: false),
            isLoading: loadingRelay.asDriver(),
            errorMessage: errorRelay.asSignal(),
            submitResult: submitResultRelay.asSignal(),
            skipResult: skipRelay.asSignal(),
            isMaleSelected: isMaleRelay.asDriver(),
            birthdayText: birthdayText
        )
    }

    // MARK: Submit

    private func submit(username: String, gender: Int, birthday: Date) {
        guard !username.isEmpty else {
            errorRelay.accept(R.string.localizable.pleaseEnterUsername())
            return
        }
        guard username.count <= 20 else {
            errorRelay.accept(R.string.localizable.usernameCannotExceed20Characters())
            return
        }

        loadingRelay.accept(true)
        errorRelay.accept("")

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let birthdayStr = formatter.string(from: birthday)

        UserService.shared.updateUserInfo(username: username, gender: gender, birthday: birthdayStr) { [weak self] result in
            DispatchQueue.main.async {
                self?.loadingRelay.accept(false)
                switch result {
                case .success(let info):
                    UserDatabaseManager.shared.merge(info)
                    JLLogManager.logLevel(.DEBUG, content: "AddUserInfo 提交成功，已写入本地数据库")
                    self?.submitResultRelay.accept(true)
                case .failure(let e):
                    self?.errorRelay.accept(e.localizedDescription)
                }
            }
        }
    }
}
