//
//  AccountSafetyViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxSwift
import RxCocoa
import SVProgressHUD
import SnapKit
import UIKit
import Toast_Swift
import RswiftResources

/// 账号与安全主页
final class AccountSafetyViewController: BaseViewController {

    private let vm = AccountSafetyViewModel()

    // MARK: UI

    /// 卡片一：修改手机号 + 分隔线 + 重置密码
    private let firstCard = UIView()
    private let modifyPhoneRow = UIView()
    private let modifyPhoneLabel = UILabel()
    private let phoneNumberLabel = UILabel()
    private let phoneArrowImg = UIImageView()
    private let cardDivider = UIView()
    private let resetPasswordRow = UIView()
    private let resetPasswordLabel = UILabel()
    private let resetPwdArrowImg = UIImageView()

    /// 卡片二：注销账号
    private let secondCard = UIView()
    private let deleteAccountRow = UIView()
    private let deleteAccountLabel = UILabel()
    private let deleteArrowImg = UIImageView()

    /// 退出登录按钮
    private let logoutBtn = UIButton(type: .custom)

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.accountSecurity()
        view.backgroundColor = UIColor.eHex("#F4F8FB")
        setupViews()
        bind()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        vm.fetchUserMobile()
    }

    // MARK: Layout

    private func setupViews() {
        // 卡片一
        firstCard.backgroundColor = .white
        firstCard.layer.cornerRadius = 8
        firstCard.clipsToBounds = true
        view.addSubview(firstCard)
        firstCard.snp.makeConstraints { mk in
            mk.top.equalTo(navigationView.snp.bottom).offset(12)
            mk.left.right.equalToSuperview().inset(12)
        }

        // 修改手机号行
        modifyPhoneLabel.text = R.string.localizable.modifyPhoneNumber()
        modifyPhoneLabel.font = .systemFont(ofSize: 15, weight: .medium)
        modifyPhoneLabel.textColor = UIColor.eHex("#242424", alpha: 0.9)
        modifyPhoneRow.addSubview(modifyPhoneLabel)

        phoneNumberLabel.font = .systemFont(ofSize: 14, weight: .medium)
        phoneNumberLabel.textColor = UIColor.eHex("#000000", alpha: 0.6)
        modifyPhoneRow.addSubview(phoneNumberLabel)

        phoneArrowImg.image = R.image.icon_next()
        phoneArrowImg.contentMode = .scaleAspectFit
        modifyPhoneRow.addSubview(phoneArrowImg)

        let phoneTap = UITapGestureRecognizer(target: self, action: #selector(modifyPhoneTapped))
        modifyPhoneRow.addGestureRecognizer(phoneTap)
        firstCard.addSubview(modifyPhoneRow)
        modifyPhoneRow.snp.makeConstraints { mk in
            mk.top.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        modifyPhoneLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview()
            mk.centerY.equalToSuperview()
        }
        phoneArrowImg.snp.makeConstraints { mk in
            mk.right.equalToSuperview()
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(16)
        }
        phoneNumberLabel.snp.makeConstraints { mk in
            mk.right.equalTo(phoneArrowImg.snp.left).offset(-4)
            mk.centerY.equalToSuperview()
        }

        // 分隔线
        cardDivider.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        firstCard.addSubview(cardDivider)
        cardDivider.snp.makeConstraints { mk in
            mk.top.equalTo(modifyPhoneRow.snp.bottom)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(1)
        }

        // 重置密码行
        resetPasswordLabel.text = R.string.localizable.loginPassword()
        resetPasswordLabel.font = .systemFont(ofSize: 15, weight: .medium)
        resetPasswordLabel.textColor = UIColor.eHex("#242424", alpha: 0.9)
        resetPasswordRow.addSubview(resetPasswordLabel)

        resetPwdArrowImg.image = R.image.icon_next()
        resetPwdArrowImg.contentMode = .scaleAspectFit
        resetPasswordRow.addSubview(resetPwdArrowImg)

        let resetTap = UITapGestureRecognizer(target: self, action: #selector(resetPasswordTapped))
        resetPasswordRow.addGestureRecognizer(resetTap)
        firstCard.addSubview(resetPasswordRow)
        resetPasswordRow.snp.makeConstraints { mk in
            mk.top.equalTo(cardDivider.snp.bottom)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
            mk.bottom.equalToSuperview()
        }

        resetPasswordLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview()
            mk.centerY.equalToSuperview()
        }
        resetPwdArrowImg.snp.makeConstraints { mk in
            mk.right.equalToSuperview()
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(16)
        }

        // 卡片二：注销账号
        secondCard.backgroundColor = .white
        secondCard.layer.cornerRadius = 8
        secondCard.clipsToBounds = true
        view.addSubview(secondCard)
        secondCard.snp.makeConstraints { mk in
            mk.top.equalTo(firstCard.snp.bottom).offset(10)
            mk.left.right.equalToSuperview().inset(12)
            mk.height.equalTo(56)
        }

        deleteAccountLabel.text = R.string.localizable.deleteAccount()
        deleteAccountLabel.font = .systemFont(ofSize: 15, weight: .medium)
        deleteAccountLabel.textColor = UIColor.eHex("#242424", alpha: 0.9)
        deleteAccountRow.addSubview(deleteAccountLabel)

        deleteArrowImg.image = R.image.icon_next()
        deleteArrowImg.contentMode = .scaleAspectFit
        deleteAccountRow.addSubview(deleteArrowImg)

        let deleteTap = UITapGestureRecognizer(target: self, action: #selector(deleteAccountTapped))
        deleteAccountRow.addGestureRecognizer(deleteTap)
        secondCard.addSubview(deleteAccountRow)
        deleteAccountRow.snp.makeConstraints { mk in
            mk.edges.equalToSuperview().inset(12)
        }

        deleteAccountLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview()
            mk.centerY.equalToSuperview()
        }
        deleteArrowImg.snp.makeConstraints { mk in
            mk.right.equalToSuperview()
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(16)
        }

        // 退出登录按钮（位于屏幕底部）
        logoutBtn.setTitle(R.string.localizable.logout(), for: .normal)
        logoutBtn.setTitleColor(UIColor.eHex("#FF3D4F"), for: .normal)
        logoutBtn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        logoutBtn.backgroundColor = .white
        logoutBtn.layer.cornerRadius = 22
        logoutBtn.clipsToBounds = true
        view.addSubview(logoutBtn)
        logoutBtn.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(20)
            mk.height.equalTo(44)
            mk.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-40)
        }
    }

    // MARK: Bind

    private func bind() {
        logoutBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.showLogoutAlert()
            }).disposed(by: disposeBag)

        vm.mobileText
            .subscribe(onNext: { [weak self] mobile in
                self?.phoneNumberLabel.text = mobile
            }).disposed(by: disposeBag)
    }

    // MARK: Actions — 修改手机号

    @objc private func modifyPhoneTapped() {
        let mobile = vm.currentMobile
        let alert = UIAlertController(
            title: R.string.localizable.changeBoundPhoneNumber(),
            message: "\(R.string.localizable.theCurrentlyBoundMobileNumberIs())\n+86 \(mobile)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.change(), style: .default) { [weak self] _ in
            self?.showIdentityVerifyPop(mobile: mobile)
        })
        present(alert, animated: true)
    }

    /// 弹出"身份验证"自定义弹窗
    private func showIdentityVerifyPop(mobile: String) {
        let popView = IdentityVerifyPopView()
        popView.show(in: view, mobile: mobile,
                     descriptionText: R.string.localizable.toConfirmThisIsYourOperationPleaseVerifyYourIdentity(),
                     onConfirm: { [weak self] code in
            self?.verifyIdentity(code: code, mobile: mobile)
        }, onCancel: {
            // do nothing
        })

        // 绑定 SmsCodeFieldView 的 Captcha 回调
        popView.subviews.forEach { sub in
            if let panel = sub as? UIView, panel.subviews.count > 0 {
                // 内嵌的 SmsCodeFieldView
            }
        }
    }

    private func verifyIdentity(code: String, mobile: String) {
        UserService.shared.authMobile(code: code) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let keyVo):
                    let vc = ChangePhoneStep2ViewController(changeKey: keyVo.key)
                    self?.navigationController?.pushViewController(vc, animated: true)
                case .failure(let error):
                    self?.showIdentityVerifyPop(mobile: mobile)
                    self?.view.makeToast(error.localizedDescription, duration: 2.0, position: .center)
                }
            }
        }
    }

    // MARK: Actions — 重置密码

    @objc private func resetPasswordTapped() {
        let vc = ResetPasswordViewController(mobile: vm.currentMobile)
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: Actions — 注销账号

    @objc private func deleteAccountTapped() {
        let alert = UIAlertController(
            title: R.string.localizable.deleteAccount(),
            message: R.string.localizable.accountCannotBeRecoveredAfterDeletionContinue(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.continue(), style: .destructive) { [weak self] _ in
            let vc = DeleteAccountStep1ViewController()
            self?.navigationController?.pushViewController(vc, animated: true)
        })
        present(alert, animated: true)
    }

    // MARK: Actions — 退出登录

    private func showLogoutAlert() {
        let alert = UIAlertController(
            title: R.string.localizable.tip(),
            message: R.string.localizable.confirmLogout(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.confirm(), style: .destructive) { [weak self] _ in
            self?.goToLogin()
        })
        present(alert, animated: true)
    }

    private func goToLogin() {
        BleManager.shared.disconnectAll()
        BleManager.shared.stopAutoConnect()
        TokenManager.shared.clearToken()
        guard let window = AppDelegate.getKeyWindow() else { return }
        SVProgressHUD.dismiss()
        let loginVC = LoginViewController()
        let nav = NavViewController(rootViewController: loginVC)
        UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve) {
            window.rootViewController = nav
        }
    }
}
