//
//  AIRecordResetConfirmView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 已转写音频重新转写确认弹窗
final class AIRecordResetConfirmView: BaseView {

    var onConfirm: (() -> Void)?

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let cardView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#FFFFFF")
        v.layer.cornerRadius = 16
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.transcribe()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 17) ?? .systemFont(ofSize: 17, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    private let messageLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.7)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let confirmButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.reTranscribe(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Regular", size: 16) ?? .systemFont(ofSize: 16)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 18
        btn.layer.masksToBounds = true
        return btn
    }()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(bgView)
        addSubview(cardView)
        cardView.addSubview(titleLabel)
        cardView.addSubview(messageLabel)
        cardView.addSubview(confirmButton)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        cardView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.equalTo(270)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(18)
            make.left.right.equalToSuperview().inset(16)
        }

        messageLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(16)
        }

        confirmButton.snp.makeConstraints { make in
            make.top.equalTo(messageLabel.snp.bottom).offset(24)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(36)
            make.bottom.equalToSuperview().offset(-20)
        }

        messageLabel.text = R.string.localizable.audioTranscriptionAlreadyCompleted() + "\n" + R.string.localizable.reTranscribingWillOverwriteTheExistingTranscriptionAndClearAllCompletedTranslations()

        let bgTap = UITapGestureRecognizer(target: self, action: #selector(bgTapped))
        bgView.addGestureRecognizer(bgTap)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
    }

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        frame = window.bounds
        window.addSubview(self)

        alpha = 0
        cardView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.cardView.transform = .identity
        }
    }

    private func dismiss() {
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.alpha = 0
            self.cardView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    @objc private func bgTapped() {
        dismiss()
    }

    @objc private func confirmTapped() {
        dismiss()
        onConfirm?()
    }
}
