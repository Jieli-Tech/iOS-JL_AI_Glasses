//
//  FaceToFaceExitAlertView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 面对面翻译退出确认弹窗（自定义，非系统 UIAlertController）
final class FaceToFaceExitAlertView: BaseView {

    var onCancel: (() -> Void)?
    var onConfirm: (() -> Void)?

    private let overlayMaskView = UIView()
    private let cardView = UIView()
    private let titleLab = UILabel()
    private let dividerView = UIView()
    private let cancelBtn = UIButton(type: .system)
    private let confirmBtn = UIButton(type: .system)

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        overlayMaskView.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        overlayMaskView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(maskTapped)))
        addSubview(overlayMaskView)
        overlayMaskView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        cardView.backgroundColor = .white
        cardView.layer.cornerRadius = 16
        cardView.layer.masksToBounds = true
        addSubview(cardView)
        cardView.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.left.right.equalToSuperview().inset(16)
        }

        titleLab.text = R.string.localizable.areYouSureYouWantToExitFaceToFaceTranslation()
        titleLab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        titleLab.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        titleLab.textAlignment = .center
        titleLab.numberOfLines = 0
        cardView.addSubview(titleLab)
        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(34)
            make.left.right.equalToSuperview().inset(24)
        }

        dividerView.backgroundColor = UIColor.eHex("#F7F7F7")
        cardView.addSubview(dividerView)
        dividerView.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(25)
            make.left.right.equalToSuperview()
            make.height.equalTo(1)
        }

        let btnColor = UIColor.eHex("#448EFF")
        cancelBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        cancelBtn.setTitleColor(btnColor, for: .normal)
        cancelBtn.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        confirmBtn.setTitle(R.string.localizable.oK(), for: .normal)
        confirmBtn.setTitleColor(btnColor, for: .normal)
        confirmBtn.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)

        cardView.addSubview(cancelBtn)
        cardView.addSubview(confirmBtn)
        cancelBtn.snp.makeConstraints { make in
            make.top.equalTo(dividerView.snp.bottom)
            make.left.bottom.equalToSuperview()
            make.height.equalTo(51)
            make.right.equalTo(confirmBtn.snp.left)
            make.width.equalTo(confirmBtn.snp.width)
        }
        confirmBtn.snp.makeConstraints { make in
            make.top.equalTo(dividerView.snp.bottom)
            make.right.bottom.equalToSuperview()
            make.height.equalTo(51)
        }
    }

    @objc private func maskTapped() {
        onCancel?()
    }

    @objc private func cancelTapped() {
        onCancel?()
    }

    @objc private func confirmTapped() {
        onConfirm?()
    }

    func dismiss() {
        removeFromSuperview()
    }
}
