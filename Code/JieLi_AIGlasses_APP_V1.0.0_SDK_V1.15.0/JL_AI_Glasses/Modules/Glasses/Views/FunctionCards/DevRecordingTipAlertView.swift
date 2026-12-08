//
//  DevRecordingTipAlertView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/22.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JLLogHelper

/// 录音模式提示弹窗（底部弹出）
/// 在用户首次启动录音时展示，说明"现场录音"与"通话录音"两种模式的区别，
/// 用户可选择勾选"不再提示"后确认进入录音。
final class DevRecordingTipAlertView: BaseView {

    // MARK: - 回调

    /// 点击"开始录音"时回调，参数 `shouldNotRemindAgain` 表示用户是否勾选了"不再提示"
    var onStartRecording: ((_ shouldNotRemindAgain: Bool) -> Void)?
    /// 关闭（X 按钮 / 背景点击）时回调
    var onDismiss: (() -> Void)?

    // MARK: - UI

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let containerView: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 16
        v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        v.layer.masksToBounds = true
        return v
    }()

    // MARK: 标题栏

    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.aiRecording()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        return lab
    }()

    private let closeBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        return btn
    }()

    private let titleBarView: UIView = {
        return UIView()
    }()

    // MARK: 卡片 1 — 现场录音

    private let liveCard: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#F3F4F6")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let liveIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_chuanyi()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let liveTitleLab: UILabel = {
        let lab = UILabel()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        return lab
    }()

    private let liveDescLab: UILabel = {
        let lab = UILabel()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.numberOfLines = 0
        return lab
    }()

    // MARK: 卡片 2 — 通话录音

    private let callCard: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#F3F4F6")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let callIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_call_translation()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let callTitleLab: UILabel = {
        let lab = UILabel()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        return lab
    }()

    private let callDescLab: UILabel = {
        let lab = UILabel()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.numberOfLines = 0
        return lab
    }()

    // MARK: "不再提示" 行

    private var isNotRemindChecked = false

    private let checkboxBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.login_choose_nor(), for: .normal)
        btn.setImage(R.image.login_icon_choose_sel(), for: .selected)
        btn.adjustsImageWhenHighlighted = false
        return btn
    }()

    private let notRemindLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.donTShowAgain()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.3)
        lab.font = UIFont(name: "PingFangSC-Regular", size: 12) ?? .systemFont(ofSize: 12)
        return lab
    }()

    private let checkboxRow: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 4
        stack.alignment = .center
        return stack
    }()

    // MARK: 开始录音按钮

    private let startBtn: UIButton = {
        let btn = UIButton(type: .system)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.layer.cornerRadius = 22
        btn.layer.masksToBounds = true
        return btn
    }()

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        setupViews()
        setupConstraints()
        setupActions()
    }

    private func setupViews() {
        addSubview(bgView)
        addSubview(containerView)

        containerView.addSubview(titleBarView)
        titleBarView.addSubview(titleLab)
        titleBarView.addSubview(closeBtn)

        containerView.addSubview(liveCard)
        liveCard.addSubview(liveIcon)
        liveCard.addSubview(liveTitleLab)
        liveCard.addSubview(liveDescLab)

        containerView.addSubview(callCard)
        callCard.addSubview(callIcon)
        callCard.addSubview(callTitleLab)
        callCard.addSubview(callDescLab)

        containerView.addSubview(checkboxRow)
        checkboxRow.addArrangedSubview(checkboxBtn)
        checkboxRow.addArrangedSubview(notRemindLab)

        containerView.addSubview(startBtn)
    }

    private func setupConstraints() {
        bgView.snp.makeConstraints { $0.edges.equalToSuperview() }

        containerView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        // 标题栏
        titleBarView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(34)
        }
        closeBtn.snp.makeConstraints { make in
            make.right.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }
        titleLab.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        // 卡片 1
        liveCard.snp.makeConstraints { make in
            make.top.equalTo(titleBarView.snp.bottom).offset(20)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }
        liveIcon.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(42)
        }
        liveTitleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalTo(liveIcon.snp.right).offset(12)
            make.right.equalToSuperview().offset(-10)
        }
        liveDescLab.snp.makeConstraints { make in
            make.top.equalTo(liveTitleLab.snp.bottom).offset(2)
            make.left.equalTo(liveTitleLab)
            make.right.equalToSuperview().offset(-10)
            make.bottom.equalToSuperview().offset(-16)
        }

        // 卡片 2
        callCard.snp.makeConstraints { make in
            make.top.equalTo(liveCard.snp.bottom).offset(12)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }
        callIcon.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(42)
        }
        callTitleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalTo(callIcon.snp.right).offset(12)
            make.right.equalToSuperview().offset(-14)
        }
        callDescLab.snp.makeConstraints { make in
            make.top.equalTo(callTitleLab.snp.bottom).offset(2)
            make.left.equalTo(callTitleLab)
            make.right.equalToSuperview().offset(-14)
            make.bottom.equalToSuperview().offset(-16)
        }

        // checkbox 行
        checkboxRow.snp.makeConstraints { make in
            make.top.equalTo(callCard.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
            make.height.equalTo(20)
        }
        checkboxBtn.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }

        // 开始按钮
        startBtn.snp.makeConstraints { make in
            make.top.equalTo(checkboxRow.snp.bottom).offset(12)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-20)
            make.height.equalTo(44)
            make.bottom.equalTo(safeAreaLayoutGuide.snp.bottom).offset(-8)
        }
    }

    private func setupActions() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        bgView.addGestureRecognizer(tap)
        bgView.isUserInteractionEnabled = true
        closeBtn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        checkboxBtn.addTarget(self, action: #selector(checkboxTapped), for: .touchUpInside)
        startBtn.addTarget(self, action: #selector(startTapped), for: .touchUpInside)
    }

    // MARK: - 事件

    @objc private func backgroundTapped() {
        dismiss()
        onDismiss?()
    }

    @objc private func closeTapped() {
        dismiss()
        onDismiss?()
    }

    @objc private func checkboxTapped() {
        isNotRemindChecked.toggle()
        checkboxBtn.isSelected = isNotRemindChecked
        notRemindLab.textColor = isNotRemindChecked
            ? UIColor.eHex("#000000", alpha: 0.9)
            : UIColor.eHex("#000000", alpha: 0.3)
    }

    @objc private func startTapped() {
        JLLogManager.logLevel(.DEBUG, content: "录音提示页 - 开始录音, 不再提示=\(isNotRemindChecked)")
        dismiss()
        onStartRecording?(isNotRemindChecked)
    }

    // MARK: - 公开方法

    /// 设置卡片区域的文案（需传入已本地化的字符串）
    func setDescriptions(
        liveTitle: String,
        liveDesc: String,
        callTitle: String,
        callDesc: String,
        startTitle: String
    ) {
        liveTitleLab.text = liveTitle
        liveDescLab.text = liveDesc
        callTitleLab.text = callTitle
        callDescLab.text = callDesc
        startBtn.setTitle(startTitle, for: .normal)
    }

    func show() {
        guard let window = AppDelegate.getKeyWindow() else {
            JLLogManager.logLevel(.DEBUG, content: "DevRecordingTipAlertView: keyWindow 不可用")
            return
        }
        window.addSubview(self)
        snp.makeConstraints { $0.edges.equalToSuperview() }

        layoutIfNeeded()
        let h = containerView.frame.height
        containerView.transform = CGAffineTransform(translationX: 0, y: h)
        bgView.alpha = 0

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.bgView.alpha = 1
            self.containerView.transform = .identity
        }
    }

    private func dismiss() {
        let h = containerView.frame.height
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseIn) {
            self.bgView.alpha = 0
            self.containerView.transform = CGAffineTransform(translationX: 0, y: h)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}
