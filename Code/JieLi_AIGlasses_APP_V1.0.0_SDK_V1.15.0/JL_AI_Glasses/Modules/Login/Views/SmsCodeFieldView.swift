//
//  SmsCodeFieldView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit
import RswiftResources

/// 可复用的"手机号显示 + 验证码输入 + 发送按钮 + 倒计时 + CaptchaVerifyView"组件
final class SmsCodeFieldView: BaseView {

    // MARK: 配置

    /// 手机号（用于显示和发送验证码）
    var mobileNumber: String = "" {
        didSet { mobileText.text = mobileNumber }
    }

    /// 验证码输入框 placeholder
    var placeholderText: String = R.string.localizable.pleaseEnterVerificationCode() {
        didSet {
            let color = UIColor.eHex("#000000", alpha: 0.2)
            codeField.attributedPlaceholder = NSAttributedString(
                string: placeholderText,
                attributes: [.foregroundColor: color]
            )
        }
    }

    /// 是否显示手机号行（默认 true）
    var showMobileDisplay: Bool = true {
        didSet {
            mobileText.isHidden = !showMobileDisplay
            updateMobileDisplayConstraints()
        }
    }

    /// 验证码输入框
    var codeField: UITextField { _codeField }

    // MARK: 输出

    /// 验证码文本流
    var codeText: Observable<String> {
        _codeField.rx.text.orEmpty.asObservable()
    }

    /// 发送按钮点击（内部已处理 Captcha 流程）
    var sendTap: Observable<Void> {
        sendTapRelay.asObservable()
    }

    // MARK: 回调

    /// 获取 Captcha 回调，传入 mobile
    var onFetchCaptcha: ((String) -> Void)?
    /// 发送 SMS 验证码回调，传入 mobile, captchaKey, captchaValue
    var onSendSms: ((String, String, String) -> Void)?

    // MARK: UI

    private let mobileText = UILabel()
    private let _codeField = UITextField()
    private let codeClearBtn = UIButton(type: .custom)
    private let codeDivider = UIView()
    private let sendCodeBtn = UIButton(type: .custom)

    // MARK: 内部状态

    private let sendTapRelay = PublishRelay<Void>()
    private let countdownRelay = BehaviorRelay<Int>(value: 0)
    private var captchaView: CaptchaVerifyView?
    private var cachedCaptchaKey: String = ""
    private var timer: Disposable?

    // MARK: Init

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        let placeholderColor = UIColor.eHex("#000000", alpha: 0.2)

        // 手机号显示
       mobileText.font = .systemFont(ofSize: 15, weight: .medium)
       mobileText.textColor = UIColor.eHex("#000000", alpha: 0.9)
       addSubview(mobileText)
        mobileText.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.right.equalToSuperview().offset(-16)
            mk.top.equalToSuperview().offset(17)
            mk.height.equalTo(21)
        }

        // 验证码输入框
        _codeField.keyboardType = .numberPad
        _codeField.font = .systemFont(ofSize: 15, weight: .medium)
        _codeField.textColor = UIColor.eHex("#000000", alpha: 0.9)
        _codeField.attributedPlaceholder = NSAttributedString(
            string: placeholderText,
            attributes: [.foregroundColor: placeholderColor]
        )
        _codeField.borderStyle = .none
        _codeField.autocorrectionType = .no
        addSubview(_codeField)
        _codeField.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
        }

        // 验证码清除按钮
        codeClearBtn.setImage(R.image.login_icon_delete_nol(), for: .normal)
        codeClearBtn.isHidden = true
        addSubview(codeClearBtn)
        codeClearBtn.snp.makeConstraints { mk in
            mk.left.equalTo(_codeField.snp.right).offset(8)
            mk.centerY.equalTo(_codeField)
            mk.width.height.equalTo(20)
        }

        // 分割线
        codeDivider.backgroundColor = UIColor.eHex("#EFEFEF")
        addSubview(codeDivider)
        codeDivider.snp.makeConstraints { mk in
            mk.left.equalTo(codeClearBtn.snp.right).offset(14)
            mk.centerY.equalTo(_codeField)
            mk.width.equalTo(1)
            mk.height.equalTo(12)
        }

        // 发送验证码按钮
        sendCodeBtn.titleLabel?.font = .systemFont(ofSize: 14)
        sendCodeBtn.setTitleColor(UIColor.eHex("#204DFD"), for: .normal)
        sendCodeBtn.setTitleColor(UIColor.eHex("#000000", alpha: 0.3), for: .disabled)
        sendCodeBtn.setTitle(R.string.localizable.sendVerificationCode(), for: .normal)
        addSubview(sendCodeBtn)
        sendCodeBtn.snp.makeConstraints { mk in
            mk.left.equalTo(codeDivider.snp.right).offset(8)
            mk.right.equalToSuperview().offset(-16)
            mk.centerY.equalTo(_codeField)
        }

        // 初始化时立即设置 codeField 剩余约束（showMobileDisplay 默认值不会触发 didSet）
        updateMobileDisplayConstraints()
    }

    override func initData() {
        super.initData()
        bindInternalLogic()
    }

    // MARK: 布局切换

    private func updateMobileDisplayConstraints() {
        mobileText.snp.remakeConstraints { mk in
            if showMobileDisplay {
                mk.left.equalToSuperview().offset(16)
                mk.right.equalToSuperview().offset(-16)
                mk.top.equalToSuperview().offset(17)
                mk.height.equalTo(21)
            } else {
                mk.top.equalToSuperview()
                mk.height.equalTo(0)
            }
        }

        _codeField.snp.remakeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            if showMobileDisplay {
                mk.top.equalTo(mobileText.snp.bottom).offset(35)
            } else {
                mk.top.equalTo(mobileText.snp.bottom).offset(17)
            }
            mk.height.equalTo(21)
            mk.bottom.equalToSuperview().offset(-18)
        }
    }

    // MARK: 内部绑定

    private func bindInternalLogic() {
        // 验证码输入 → 控制清除按钮
        _codeField.rx.text.orEmpty
            .map { $0.isEmpty }
            .bind(to: codeClearBtn.rx.isHidden)
            .disposed(by: disposeBag)

        // 清除按钮
        codeClearBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?._codeField.text = ""
                self?._codeField.sendActions(for: .editingChanged)
            }).disposed(by: disposeBag)

        // 发送按钮 → 触发 Captcha 流程
        sendCodeBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.handleSendCodeTap()
            }).disposed(by: disposeBag)

        // 倒计时
        countdownRelay
            .map { [weak self] val -> String in
                if val > 0 {
                    return "\(R.string.localizable.resend())(\(val)s)"
                }
                return self?.sendCodeBtn.title(for: .normal) ?? R.string.localizable.sendVerificationCode()
            }
            .bind(to: sendCodeBtn.rx.title(for: .normal))
            .disposed(by: disposeBag)

        countdownRelay
            .map { $0 == 0 }
            .bind(to: sendCodeBtn.rx.isEnabled)
            .disposed(by: disposeBag)

        countdownRelay
            .map { $0 > 0 }
            .subscribe(onNext: { [weak self] counting in
                let color = counting ? UIColor.eHex("#000000", alpha: 0.3) : UIColor.eHex("#204DFD")
                self?.sendCodeBtn.setTitleColor(color, for: .normal)
            }).disposed(by: disposeBag)
    }

    // MARK: Captcha → Send SMS

    private func handleSendCodeTap() {
        sendTapRelay.accept(())
        onFetchCaptcha?(mobileNumber)
    }

    /// 外部传入 Captcha 数据，内部弹出 CaptchaVerifyView
    func showCaptcha(base64Image: String, captchaKey: String) {
        cachedCaptchaKey = captchaKey
        if let cv = captchaView {
            cv.refreshImage(base64: base64Image)
            return
        }
        let cv = CaptchaVerifyView()
        captchaView = cv
        cv.setImage(base64: base64Image)
        cv.onConfirm = { [weak self] value in
            self?.captchaView = nil
            self?.onSendSms?(self?.mobileNumber ?? "", self?.cachedCaptchaKey ?? "", value)
        }
        cv.onCancel = { [weak self] in
            self?.captchaView = nil
        }
        cv.onRefreshCaptcha = { [weak self] in
            self?.onFetchCaptcha?(self?.mobileNumber ?? "")
        }
        // 在 window 上显示
        if let window = AppDelegate.getKeyWindow() {
            cv.show(in: window)
        }
    }

    // MARK: 倒计时控制

    func startCountdown() {
        countdownRelay.accept(60)
        timer = Observable<Int>.interval(.seconds(1), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self, self.countdownRelay.value > 0 else { return }
                self.countdownRelay.accept(self.countdownRelay.value - 1)
            })
    }

    func resetCountdown() {
        timer = nil
        countdownRelay.accept(0)
    }

    /// 获取当前验证码文本
    var currentCode: String {
        _codeField.text ?? ""
    }

    /// 清空验证码
    func clearCode() {
        _codeField.text = ""
        _codeField.sendActions(for: .editingChanged)
    }

    }
