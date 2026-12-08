//
//  AIRecordExportView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 录音导出类型选择弹窗
final class AIRecordExportView: BaseView {

    var onAudio: (() -> Void)?
    var onDocument: (() -> Void)?
    var onZip: (() -> Void)?

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        return v
    }()

    private let containerView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#FFFFFF")
        v.layer.cornerRadius = 16
        v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.export()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let closeButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        btn.contentMode = .scaleAspectFit
        return btn
    }()

    private let audioRow = UIView()
    private let documentRow = UIView()
    private let zipRow = UIView()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(bgView)
        addSubview(containerView)
        containerView.addSubview(titleLabel)
        containerView.addSubview(closeButton)
        containerView.addSubview(audioRow)
        containerView.addSubview(documentRow)
        containerView.addSubview(zipRow)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.centerX.equalToSuperview()
        }

        closeButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.right.equalToSuperview().offset(-16)
            make.width.height.equalTo(16)
        }

        audioRow.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(28)
            make.left.right.equalToSuperview().inset(19)
            make.height.equalTo(40)
        }

        documentRow.snp.makeConstraints { make in
            make.top.equalTo(audioRow.snp.bottom).offset(40)
            make.left.right.equalToSuperview().inset(19)
            make.height.equalTo(40)
        }

        zipRow.snp.makeConstraints { make in
            make.top.equalTo(documentRow.snp.bottom).offset(40)
            make.left.right.equalToSuperview().inset(19)
            make.height.equalTo(40)
            make.bottom.equalTo(self.safeAreaLayoutGuide.snp.bottom).offset(-8)
        }

        configureRow(audioRow, icon: R.image.icon_file_audio(), title: R.string.localizable.audioFile(), action: #selector(audioTapped))
        configureRow(documentRow, icon: R.image.icon_file_word(), title: R.string.localizable.document(), action: #selector(documentTapped))
        configureRow(zipRow, icon: R.image.icon_file_zip(), title: R.string.localizable.audioAndDocumentZip(), action: #selector(zipTapped))

        let bgTap = UITapGestureRecognizer(target: self, action: #selector(bgTapped))
        bgView.addGestureRecognizer(bgTap)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    }

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        frame = window.bounds
        window.addSubview(self)

        layoutIfNeeded()
        let height = containerView.frame.height
        containerView.transform = CGAffineTransform(translationX: 0, y: height)
        bgView.alpha = 0

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.bgView.alpha = 1
            self.containerView.transform = .identity
        }
    }

    private func dismiss() {
        let height = containerView.frame.height
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseIn) {
            self.bgView.alpha = 0
            self.containerView.transform = CGAffineTransform(translationX: 0, y: height)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    private func configureRow(_ row: UIView, icon: UIImage?, title: String, action: Selector) {
        row.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(target: self, action: action)
        row.addGestureRecognizer(tap)

        let iconView = UIImageView(image: icon)
        iconView.contentMode = .scaleAspectFit
        row.addSubview(iconView)
        iconView.snp.makeConstraints { make in
            make.left.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        let label = UILabel()
        label.text = title
        label.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.numberOfLines = 1
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.addSubview(label)
        label.snp.makeConstraints { make in
            make.left.equalTo(iconView.snp.right).offset(8)
            make.centerY.equalToSuperview()
            make.right.lessThanOrEqualToSuperview()
        }
    }

    @objc private func bgTapped() {
        dismiss()
    }

    @objc private func closeTapped() {
        dismiss()
    }

    @objc private func audioTapped() {
        dismiss()
        onAudio?()
    }

    @objc private func documentTapped() {
        dismiss()
        onDocument?()
    }

    @objc private func zipTapped() {
        dismiss()
        onZip?()
    }
}
