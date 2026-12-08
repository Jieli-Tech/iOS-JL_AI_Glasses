//
//  IdentityVerifyPopView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxSwift
import SnapKit
import UIKit
import RswiftResources

/// 身份验证自定义弹窗 — 白色圆角面板，标题 + 描述 + 脱敏手机号 + SmsCodeFieldView + 取消/确定按钮
final class IdentityVerifyPopView: BaseView {

    // MARK: UI

    private let overlay = UIView()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let descLabel = UILabel()
    private let maskedMobileLabel = UILabel()
    private let smsCodeView = SmsCodeFieldView()
    private let separator = UIView()
    private let cancelBtn = UIButton(type: .custom)
    private let confirmBtn = UIButton(type: .custom)

    // MARK: State

    private let confirmRelay = PublishSubject<String>()
    private let cancelRelay = PublishSubject<Void>()

    /// 用户点击确定（携带验证码）
    var onConfirm: ((String) -> Void)?
    /// 用户点击取消
    var onCancel: (() -> Void)?

    // MARK: Init

    override func initUI() {
        super.initUI()

        // 半透明遮罩
        overlay.backgroundColor = UIColor.eHex("#000000", alpha: 0.2)
        let tap = UITapGestureRecognizer(target: self, action: #selector(cancelTapped))
        overlay.addGestureRecognizer(tap)
        addSubview(overlay)
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }

        // 白色面板
        panel.backgroundColor = .white
        panel.layer.cornerRadius = 16
        panel.clipsToBounds = true
        addSubview(panel)
        panel.snp.makeConstraints { mk in
            mk.centerY.equalToSuperview()
            mk.left.right.equalToSuperview().inset(16)
        }

        // 标题 "身份验证"
        titleLabel.font = UIFont(name: "PingFangSC-Medium", size: 18) ?? .systemFont(ofSize: 18, weight: .medium)
        titleLabel.textColor = UIColor.eHex("#242424")
        titleLabel.textAlignment = .center
        panel.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { mk in
            mk.top.equalToSuperview().offset(33)
            mk.centerX.equalToSuperview()
        }

        // 描述文字
        descLabel.font = UIFont(name: "PingFangSC-Regular", size: 15) ?? .systemFont(ofSize: 15)
        descLabel.textColor = UIColor.eHex("#4B4B4B")
        descLabel.textAlignment = .center
        descLabel.numberOfLines = 2
        panel.addSubview(descLabel)
        descLabel.snp.makeConstraints { mk in
            mk.top.equalTo(titleLabel.snp.bottom).offset(20)
            mk.left.right.equalToSuperview().inset(36)
        }

        // 脱敏手机号
        maskedMobileLabel.font = UIFont(name: "PingFangSC-Regular", size: 15) ?? .systemFont(ofSize: 15)
        maskedMobileLabel.textColor = UIColor.eHex("#4B4B4B")
        maskedMobileLabel.textAlignment = .center
        panel.addSubview(maskedMobileLabel)
        maskedMobileLabel.snp.makeConstraints { mk in
            mk.top.equalTo(descLabel.snp.bottom).offset(8)
            mk.centerX.equalToSuperview()
        }

        // SmsCodeFieldView（不显示手机号行，仅 SMS 输入行）
        smsCodeView.showMobileDisplay = false
        smsCodeView.placeholderText = R.string.localizable.pleaseEnterVerificationCode()
        panel.addSubview(smsCodeView)
        smsCodeView.snp.makeConstraints { mk in
            mk.top.equalTo(maskedMobileLabel.snp.bottom).offset(23)
            mk.left.right.equalToSuperview().inset(24)
            mk.height.equalTo(60)
        }

        // 分隔线
        separator.backgroundColor = UIColor.eHex("#F7F7F7")
        panel.addSubview(separator)
        separator.snp.makeConstraints { mk in
            mk.top.equalTo(smsCodeView.snp.bottom).offset(32)
            mk.left.right.equalToSuperview()
            mk.height.equalTo(1)
        }

        // 取消按钮
        cancelBtn.titleLabel?.font = UIFont(name: "PingFangSC-Regular", size: 18) ?? .systemFont(ofSize: 18)
        cancelBtn.setTitleColor(UIColor.eHex("#558CFF"), for: .normal)
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        panel.addSubview(cancelBtn)
        cancelBtn.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(68)
            mk.top.equalTo(separator.snp.bottom).offset(13)
            mk.bottom.equalToSuperview().offset(-12)
        }

        // 确定按钮
        confirmBtn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 18) ?? .systemFont(ofSize: 18, weight: .medium)
        confirmBtn.setTitleColor(UIColor.eHex("#558CFF"), for: .normal)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        panel.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-68)
            mk.top.equalTo(separator.snp.bottom).offset(13)
            mk.bottom.equalToSuperview().offset(-12)
        }

        bindLocalizedText()
    }

    private func bindLocalizedText() {
        cancelBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
    }

    // MARK: Public

    /// 显示弹窗
    func show(in parent: UIView, mobile: String, descriptionText: String,
              onConfirm: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.onConfirm = onConfirm
        self.onCancel = onCancel

        frame = parent.bounds
        parent.addSubview(self)

        titleLabel.text = R.string.localizable.identityVerification()
        descLabel.text = descriptionText
        maskedMobileLabel.text = mobile.maskedMobile()
        smsCodeView.mobileNumber = mobile

        transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        alpha = 0
        UIView.animate(withDuration: 0.25) {
            self.transform = .identity
            self.alpha = 1
        }
    }

    func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            self.alpha = 0
        }) { _ in
            self.removeFromSuperview()
        }
    }

    // MARK: 事件

    @objc private func confirmTapped() {
        let code = smsCodeView.currentCode
        guard !code.isEmpty else { return }
        onConfirm?(code)
        dismiss()
    }

    @objc private func cancelTapped() {
        onCancel?()
        dismiss()
    }
}

// MARK: - 手机号脱敏扩展

extension String {
    func maskedMobile() -> String {
        guard count == 11 else { return self }
        let start = prefix(3)
        let end = suffix(2)
        return "\(start)******\(end)"
    }
}
