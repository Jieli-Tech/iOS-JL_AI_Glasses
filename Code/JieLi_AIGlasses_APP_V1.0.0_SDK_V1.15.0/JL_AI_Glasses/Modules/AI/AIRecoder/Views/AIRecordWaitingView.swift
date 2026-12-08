//
//  AIRecordWaitingView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// “正在转写中”等待弹窗（底部弹出，空白处不可收起）
final class AIRecordWaitingView: BaseView {

    var onClose: (() -> Void)?

    // MARK: - UI

    private let backgroundView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        v.isUserInteractionEnabled = false
        return v
    }()

    private let contentView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#FFFFFF")
        v.layer.cornerRadius = 16
        v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        v.layer.masksToBounds = true
        return v
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.uploadRecordingFile()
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

    private let indicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .large)
        indicator.color = UIColor.black
        indicator.hidesWhenStopped = true
        return indicator
    }()

    private let messageLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.uploadingTheRecordingFileTranscriptionWillBeCompletedInTheCloud()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let detailLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let cancelButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.cancel(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 22
        btn.layer.masksToBounds = true
        return btn
    }()

    // MARK: - Init

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(backgroundView)
        addSubview(contentView)

        contentView.addSubview(titleLabel)
        contentView.addSubview(closeButton)
        contentView.addSubview(indicator)
        contentView.addSubview(messageLabel)
        contentView.addSubview(detailLabel)
        contentView.addSubview(cancelButton)

        backgroundView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        contentView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.centerX.equalToSuperview()
            make.left.greaterThanOrEqualToSuperview().offset(20)
            make.right.lessThanOrEqualTo(closeButton.snp.left).offset(-8)
        }

        closeButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.right.equalToSuperview().offset(-20)
            make.width.height.equalTo(16)
        }

        indicator.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(85)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(40)
        }

        messageLabel.snp.makeConstraints { make in
            make.top.equalTo(indicator.snp.bottom).offset(32)
            make.left.equalToSuperview().offset(33)
            make.right.equalToSuperview().offset(-40)
        }

        detailLabel.snp.makeConstraints { make in
            make.top.equalTo(messageLabel.snp.bottom).offset(8)
            make.left.right.equalTo(messageLabel)
        }

        cancelButton.snp.makeConstraints { make in
            make.top.equalTo(detailLabel.snp.bottom).offset(65)
            make.left.equalToSuperview().offset(12)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(44)
            make.bottom.equalTo(self.safeAreaLayoutGuide.snp.bottom).offset(-24)
        }

        detailLabel.text = estimatedText(seconds: 20)

        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        cancelButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    }

    /// 根据开始时评估的上传预估时间更新提示文案（展示预估时间 + 10s）
    func updateEstimatedUploadSeconds(_ seconds: Int) {
        detailLabel.text = estimatedText(seconds: seconds)
    }

    private func estimatedText(seconds: Int) -> String {
        R.string.localizable.estimatedDSecondsPleaseStayOnThisPageDuringUpload(seconds + 10)
    }

    // MARK: - Show / Dismiss

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        frame = window.bounds
        window.addSubview(self)

        layoutIfNeeded()
        let height = contentView.bounds.height
        contentView.transform = CGAffineTransform(translationX: 0, y: height)

        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.contentView.transform = .identity
        }
        indicator.startAnimating()
    }

    /// 业务侧直接关闭（不触发 onClose 取消回调）
    func dismiss() {
        performDismiss(notify: false)
    }

    @objc private func closeTapped() {
        performDismiss(notify: true)
    }

    private func performDismiss(notify: Bool) {
        let height = contentView.bounds.height
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseIn) {
            self.contentView.transform = CGAffineTransform(translationX: 0, y: height)
        } completion: { _ in
            self.indicator.stopAnimating()
            self.removeFromSuperview()
            if notify {
                self.onClose?()
            }
        }
    }
}
