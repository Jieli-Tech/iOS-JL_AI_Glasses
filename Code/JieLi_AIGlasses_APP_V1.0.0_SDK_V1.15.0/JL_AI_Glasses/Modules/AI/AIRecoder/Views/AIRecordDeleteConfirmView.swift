//
//  AIRecordDeleteConfirmView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 删除录音确认弹窗
final class AIRecordDeleteConfirmView: BaseView {

    var onConfirm: (() -> Void)?

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let cardView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#FFFFFF")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.deleteRecording()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 18) ?? .systemFont(ofSize: 18, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    private let messageLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.recordingRecordsCannotBeRecoveredAfterDeletionDelete()
        lab.font = UIFont(name: "PingFangSC-Regular", size: 14) ?? .systemFont(ofSize: 14)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.numberOfLines = 0
        lab.textAlignment = .center
        return lab
    }()

    private let confirmButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.delete(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 19
        btn.layer.masksToBounds = true
        return btn
    }()

    private let cancelButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.cancel(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#000000", alpha: 0.5), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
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
        cardView.addSubview(cancelButton)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(296)
            make.centerX.equalToSuperview()
            make.width.equalTo(311)
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.left.equalToSuperview().offset(24)
            make.right.equalToSuperview().offset(-24)
        }

        messageLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(16)
            make.left.right.equalTo(titleLabel)
        }

        confirmButton.snp.makeConstraints { make in
            make.top.equalTo(messageLabel.snp.bottom).offset(28)
            make.left.equalToSuperview().offset(24)
            make.right.equalToSuperview().offset(-24)
            make.height.equalTo(38)
        }

        cancelButton.snp.makeConstraints { make in
            make.top.equalTo(confirmButton.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
            make.height.equalTo(38)
            make.bottom.equalToSuperview().offset(-16)
        }

        let bgTap = UITapGestureRecognizer(target: self, action: #selector(bgTapped))
        bgView.addGestureRecognizer(bgTap)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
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

    @objc private func cancelTapped() {
        dismiss()
    }

    @objc private func confirmTapped() {
        dismiss()
        onConfirm?()
    }
}
