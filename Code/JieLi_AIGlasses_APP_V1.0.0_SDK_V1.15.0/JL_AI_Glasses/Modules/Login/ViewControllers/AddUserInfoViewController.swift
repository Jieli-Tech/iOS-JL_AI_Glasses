//
//  AddUserInfoViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit
import RswiftResources

final class AddUserInfoViewController: BaseViewController {

    // MARK: ViewModel

    private var vm: AddUserInfoViewModel!

    // MARK: Rx

    private let genderTapRelay = PublishRelay<Gender>()
    private let birthdayRelay = BehaviorRelay<Date>(value: Date())
    private let submitTapRelay = PublishRelay<Void>()
    private let skipTapRelay = PublishRelay<Void>()

    // MARK: UI - Header

    private let skipBtn = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    // MARK: UI - Username

    private let usernameLabel = UILabel()
    private let usernameBg = UIView()
    private let usernameField = UITextField()

    // MARK: UI - Gender

    private let genderLabel = UILabel()
    private let genderBoyBtn = InsetButton(type: .custom)
    private let genderGirlBtn = InsetButton(type: .custom)

    // MARK: UI - Birthday

    private let birthdayLabel = UILabel()
    private let birthdayBg = UIView()
    private let birthdayTextLabel = UILabel()
    private let birthdayArrow = UIImageView()

    // MARK: UI - Submit

    private let submitBtn = UIButton(type: .custom)
    private let errorLabel = UILabel()

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.backgroundColor = .white

        let dismissTap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        dismissTap.cancelsTouchesInView = false
        view.addGestureRecognizer(dismissTap)

        setupViews()
        bind()
    }

    // MARK: Layout

    private func setupViews() {
        // 跳过按钮
        skipBtn.setTitle(R.string.localizable.skip(), for: .normal)
        skipBtn.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        skipBtn.setTitleColor(UIColor.eHex("#000000", alpha: 0.6), for: .normal)
        view.addSubview(skipBtn)
        skipBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-13)
            mk.top.equalTo(view.safeAreaLayoutGuide).offset(14)
        }

        // 标题 "完善资料"
        titleLabel.text = R.string.localizable.completeProfile()
        titleLabel.font = .systemFont(ofSize: 22, weight: .medium)
        titleLabel.textColor = UIColor.eHex("#000000", alpha: 0.9)
        titleLabel.textAlignment = .center
        view.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { mk in
            mk.centerX.equalToSuperview()
            mk.top.equalTo(view.safeAreaLayoutGuide).offset(54)
        }

        // 副标题
        subtitleLabel.text = R.string.localizable.completeBasicInfoBringYouAMoreCaringAndCompleteExperience()
        subtitleLabel.font = .systemFont(ofSize: 14)
        subtitleLabel.textColor = UIColor.eHex("#000000", alpha: 0.4)
        subtitleLabel.textAlignment = .center
        view.addSubview(subtitleLabel)
        subtitleLabel.snp.makeConstraints { mk in
            mk.centerX.equalToSuperview()
            mk.top.equalTo(titleLabel.snp.bottom).offset(7)
            mk.left.right.equalToSuperview().inset(35)
        }

        // "用户名" 标签
        usernameLabel.text = R.string.localizable.username()
        usernameLabel.font = .systemFont(ofSize: 14, weight: .medium)
        usernameLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(usernameLabel)
        usernameLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(32)
            mk.top.equalTo(subtitleLabel.snp.bottom).offset(37)
        }

        // 用户名输入框背景
        usernameBg.backgroundColor = UIColor.eHex("#F5F6FB")
        usernameBg.layer.cornerRadius = 8
        usernameBg.clipsToBounds = true
        view.addSubview(usernameBg)
        usernameBg.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(20)
            mk.top.equalTo(usernameLabel.snp.bottom).offset(10)
        }

        let placeholderColor = UIColor.eHex("#000000", alpha: 0.3)
        usernameField.font = .systemFont(ofSize: 16, weight: .medium)
        usernameField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        usernameField.attributedPlaceholder = NSAttributedString(
            string: R.string.localizable.pleaseEnterUsername(),
            attributes: [.foregroundColor: placeholderColor]
        )
        usernameField.borderStyle = .none
        usernameField.autocorrectionType = .no
        usernameBg.addSubview(usernameField)
        usernameField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.right.equalToSuperview().offset(-16)
            mk.top.equalToSuperview().offset(16)
            mk.height.equalTo(22)
            mk.bottom.equalToSuperview().offset(-18)
        }

        // "性别" 标签
        genderLabel.text = R.string.localizable.gender()
        genderLabel.font = .systemFont(ofSize: 14, weight: .medium)
        genderLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(genderLabel)
        genderLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(32)
            mk.top.equalTo(usernameBg.snp.bottom).offset(32)
        }

        // 性别按钮
        setupGenderButton(genderBoyBtn, image: R.image.icon_boy_sel(), title: R.string.localizable.male())
        setupGenderButton(genderGirlBtn, image: R.image.icon_girl_nor(), title: R.string.localizable.female())
        view.addSubview(genderBoyBtn)
        view.addSubview(genderGirlBtn)
        genderBoyBtn.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(20)
            mk.top.equalTo(genderLabel.snp.bottom).offset(10)
            mk.width.equalTo(92)
            mk.height.equalTo(42)
        }
        genderGirlBtn.snp.makeConstraints { mk in
            mk.left.equalTo(genderBoyBtn.snp.right).offset(16)
            mk.top.equalTo(genderLabel.snp.bottom).offset(10)
            mk.width.equalTo(92)
            mk.height.equalTo(42)
        }

        // "生日" 标签
        birthdayLabel.text = R.string.localizable.birthday()
        birthdayLabel.font = .systemFont(ofSize: 14, weight: .medium)
        birthdayLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        view.addSubview(birthdayLabel)
        birthdayLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(32)
            mk.top.equalTo(genderBoyBtn.snp.bottom).offset(32)
        }

        // 生日选择行
        birthdayBg.backgroundColor = UIColor.eHex("#F5F6FB")
        birthdayBg.layer.cornerRadius = 8
        birthdayBg.clipsToBounds = true
        let birthdayTap = UITapGestureRecognizer(target: self, action: #selector(showBirthdayPicker))
        birthdayBg.addGestureRecognizer(birthdayTap)
        view.addSubview(birthdayBg)
        birthdayBg.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(20)
            mk.top.equalTo(birthdayLabel.snp.bottom).offset(10)
        }

        birthdayTextLabel.text = R.string.localizable.pleaseSelect()
        birthdayTextLabel.font = .systemFont(ofSize: 15, weight: .medium)
        birthdayTextLabel.textColor = UIColor.eHex("#000000", alpha: 0.4)
        birthdayBg.addSubview(birthdayTextLabel)
        birthdayTextLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.top.equalToSuperview().offset(17)
            mk.height.equalTo(21)
            mk.bottom.equalToSuperview().offset(-18)
        }

        birthdayArrow.image = R.image.icon_next()
        birthdayArrow.contentMode = .scaleAspectFit
        birthdayBg.addSubview(birthdayArrow)
        birthdayArrow.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-20)
            mk.centerY.equalTo(birthdayTextLabel)
            mk.width.height.equalTo(16)
        }

        // 错误提示
        errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.textColor = UIColor.eHex("#DB5252")
        errorLabel.isHidden = true
        view.addSubview(errorLabel)
        errorLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(36)
            mk.top.equalTo(birthdayBg.snp.bottom).offset(8)
        }

        // 提交按钮
        submitBtn.setTitle(R.string.localizable.complete(), for: .normal)
        submitBtn.setTitleColor(.white, for: .normal)
        submitBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        submitBtn.layer.cornerRadius = 22
        submitBtn.clipsToBounds = true
        view.addSubview(submitBtn)
        submitBtn.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(20)
            mk.top.equalTo(birthdayBg.snp.bottom).offset(47)
            mk.height.equalTo(44)
        }

        updateSubmitButton(enabled: false)
    }

    private func setupGenderButton(_ btn: InsetButton, image: UIImage?, title: String) {
        btn.setImage(image, for: .normal)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        btn.layer.cornerRadius = 8
        btn.clipsToBounds = true
        btn.imageTitleSpacing = 4
    }

    // MARK: Bind

    private func bind() {
        vm = AddUserInfoViewModel()

        let input = AddUserInfoViewModel.Input(
            username: usernameField.rx.text.orEmpty.asObservable(),
            genderTap: genderTapRelay.asObservable(),
            birthday: birthdayRelay.asObservable(),
            skipTap: skipTapRelay.asObservable(),
            submitTap: submitTapRelay.asObservable()
        )
        let output = vm.transform(input: input)

        // 跳过 → 进入主页
        output.skipResult.emit(onNext: { [weak self] in self?.goMain() }).disposed(by: disposeBag)

        // 提交结果 → 进入主页
        output.submitResult.emit(onNext: { [weak self] success in
            if success { self?.goMain() }
        }).disposed(by: disposeBag)

        // 性别选中态
        output.isMaleSelected.drive(onNext: { [weak self] isMale in
            self?.updateGenderSelection(isMale: isMale)
        }).disposed(by: disposeBag)

        // 生日展示
        output.birthdayText.drive(onNext: { [weak self] text in
            self?.birthdayTextLabel.text = text
            self?.birthdayTextLabel.textColor = UIColor.eHex("#000000", alpha: 0.9)
        }).disposed(by: disposeBag)

        // 提交按钮
        output.submitEnabled.drive(onNext: { [weak self] enabled in
            self?.updateSubmitButton(enabled: enabled)
        }).disposed(by: disposeBag)

        // 错误提示
        output.errorMessage.emit(onNext: { [weak self] msg in
            self?.errorLabel.isHidden = msg.isEmpty
            self?.errorLabel.text = msg
        }).disposed(by: disposeBag)

        skipBtn.rx.tap.bind(to: skipTapRelay).disposed(by: disposeBag)
        submitBtn.rx.tap.bind(to: submitTapRelay).disposed(by: disposeBag)

        genderBoyBtn.rx.tap.map { Gender.male }.bind(to: genderTapRelay).disposed(by: disposeBag)
        genderGirlBtn.rx.tap.map { Gender.female }.bind(to: genderTapRelay).disposed(by: disposeBag)
    }

    // MARK: Actions

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func showBirthdayPicker() {
        dismissKeyboard()
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: Date())
        let picker = BirthdayPickerView(minYear: 1940, maxYear: currentYear) { [weak self] date in
            self?.birthdayRelay.accept(date)
        }
        picker.show()
    }

    // MARK: Gender

    private func updateGenderSelection(isMale: Bool) {
        let selBg = UIColor.eHex("#3D9AFF")
        let norBg = UIColor.eHex("#F5F6FB")
        let selColor = UIColor.white
        let norColor = UIColor.eHex("#000000", alpha: 0.5)

        genderBoyBtn.backgroundColor = isMale ? selBg : norBg
        genderBoyBtn.setTitleColor(isMale ? selColor : norColor, for: .normal)
        genderBoyBtn.setImage(isMale ? R.image.icon_boy_sel() : R.image.icon_boy_nor(), for: .normal)
        genderGirlBtn.backgroundColor = isMale ? norBg : selBg
        genderGirlBtn.setTitleColor(isMale ? norColor : selColor, for: .normal)
        genderGirlBtn.setImage(isMale ? R.image.icon_girl_nor() : R.image.icon_girl_sel(), for: .normal)
    }

    // MARK: Submit Button

    private func updateSubmitButton(enabled: Bool) {
        submitBtn.isEnabled = enabled
        submitBtn.backgroundColor = UIColor.eHex("#3D9AFF", alpha: enabled ? 1.0 : 0.3)
    }

    // MARK: Navigation

    private func goMain() {
        guard let w = view.window else { return }
        UIView.transition(with: w, duration: 0.3, options: .transitionCrossDissolve) {
            w.rootViewController = MainViewController()
        }
        BleManager.shared.startAutoConnect()
    }
}
