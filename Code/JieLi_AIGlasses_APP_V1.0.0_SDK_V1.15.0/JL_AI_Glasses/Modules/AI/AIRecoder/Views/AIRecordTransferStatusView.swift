//
//  AIRecordTransferStatusView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// AI 录音页传输状态（多模态：传输中 / 失败 / 待导入 / 完成）
enum AIRecordTransferState: Equatable {
    case none
    case transferring(completed: Int, total: Int, fileName: String, progress: Float)
    case failed(message: String)
    case hasNews(count: Int)
    case success(count: Int)
}

/// 传输状态横幅控件
final class AIRecordTransferStatusView: BaseView {

    var retryTapped: (() -> Void)?
    var selectFileTapped: (() -> Void)?

    private let iconImgv = UIImageView()
    private let titleLab = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private let progressLab = UILabel()
    private let actionBtn = InsetButton(type: .custom)

    private var iconSizeConstraint: Constraint?
    private var state: AIRecordTransferState = .none

    override func initUI() {
        super.initUI()
        layer.cornerRadius = 8
        layer.borderWidth = 1
        clipsToBounds = true
        isUserInteractionEnabled = true

        iconImgv.contentMode = .scaleAspectFit

        titleLab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        titleLab.textColor = UIColor.eHex("#000000", alpha: 0.7)
        titleLab.numberOfLines = 1
        titleLab.lineBreakMode = .byTruncatingTail
        titleLab.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        progressTrack.backgroundColor = UIColor.eHex("#CDD5E0")
        progressTrack.layer.cornerRadius = 2
        progressTrack.clipsToBounds = true
        progressTrack.isUserInteractionEnabled = false
        progressFill.backgroundColor = UIColor.eHex("#3D9AFF")
        progressFill.isUserInteractionEnabled = false

        progressLab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        progressLab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        progressLab.textAlignment = .right

        actionBtn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        actionBtn.layer.cornerRadius = 13
        actionBtn.clipsToBounds = true
        actionBtn.contentInset = UIEdgeInsets(top: 3, left: 9, bottom: 3, right: 9)
        actionBtn.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)

        addSubview(iconImgv)
        addSubview(titleLab)
        addSubview(progressTrack)
        progressTrack.addSubview(progressFill)
        addSubview(progressLab)
        addSubview(actionBtn)

        iconImgv.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(15)
            make.centerY.equalToSuperview()
            iconSizeConstraint = make.width.height.equalTo(20).constraint
        }

        titleLab.snp.makeConstraints { make in
            make.left.equalTo(iconImgv.snp.right).offset(8)
            make.centerY.equalToSuperview()
        }

        actionBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-11)
            make.centerY.equalToSuperview()
        }

        progressTrack.snp.makeConstraints { make in
            make.left.equalTo(titleLab.snp.right).offset(10)
            make.right.equalTo(progressLab.snp.left).offset(-6)
            make.centerY.equalToSuperview()
            make.height.equalTo(4)
        }

        progressLab.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
        }

        configure(with: state)
    }

    func configure(with state: AIRecordTransferState) {
        self.state = state
        isHidden = (state == .none)
        if state == .none { return }

        switch state {
        case .none:
            break

        case .transferring(let completed, let total, _, let progress):
            backgroundColor = UIColor.eHex("#E1E9F3")
            layer.borderColor = UIColor.eHex("#D8E4F4").cgColor

            iconSizeConstraint?.update(offset: 24)
            iconImgv.image = R.image.icon_file_record()

            titleLab.text = R.string.localizable.transfering()
            titleLab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
            titleLab.textColor = UIColor.eHex("#000000", alpha: 0.7)

            progressTrack.isHidden = false
            progressFill.isHidden = false
            progressLab.isHidden = false
            actionBtn.isHidden = true

            progressLab.text = "\(completed)/\(total)"
            let ratio = max(0, min(CGFloat(progress), 1))
            progressFill.snp.remakeConstraints { make in
                make.left.top.bottom.equalToSuperview()
                make.width.equalToSuperview().multipliedBy(ratio)
            }

        case .failed(let message):
            backgroundColor = UIColor.eHex("#FFECE8")
            layer.borderColor = UIColor.eHex("#F4D8D8").cgColor

            iconSizeConstraint?.update(offset: 20)
            iconImgv.image = R.image.icon_fail_20()

            titleLab.text = message.isEmpty ? R.string.localizable.failedToJoinNetworkImportFailed() : message
            titleLab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            titleLab.textColor = UIColor.eHex("#F53F3F")

            progressTrack.isHidden = true
            progressFill.isHidden = true
            progressLab.isHidden = true
            actionBtn.isHidden = false

            actionBtn.setTitle(R.string.localizable.retry(), for: .normal)
            actionBtn.setTitleColor(UIColor.eHex("#F53F3F"), for: .normal)
            actionBtn.backgroundColor = .clear

        case .hasNews(let count):
            backgroundColor = UIColor.eHex("#E1E9F3")
            layer.borderColor = UIColor.eHex("#D8E4F4").cgColor

            iconSizeConstraint?.update(offset: 20)
            iconImgv.image = R.image.photo_icon_input()

            titleLab.text = count > 0 ? R.string.localizable.dAudioFilesCanBeImported(count) : R.string.localizable.importDeviceRecordingFiles()
            titleLab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            titleLab.textColor = UIColor.eHex("#000000", alpha: 0.7)

            progressTrack.isHidden = true
            progressFill.isHidden = true
            progressLab.isHidden = true
            actionBtn.isHidden = false

            actionBtn.setTitle(R.string.localizable.importAudioFiles(), for: .normal)
            actionBtn.setTitleColor(UIColor.eHex("#3D9AFF"), for: .normal)
            actionBtn.backgroundColor = UIColor.eHex("#FFFFFF")

        case .success(let count):
            backgroundColor = UIColor.eHex("#E1E9F3")
            layer.borderColor = UIColor.eHex("#D8E4F4").cgColor

            iconSizeConstraint?.update(offset: 20)
            iconImgv.image = R.image.icon_sucess_20()

            titleLab.text = R.string.localizable.dAudioFilesTransferred(count)
            titleLab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            titleLab.textColor = UIColor.eHex("#000000", alpha: 0.7)

            progressTrack.isHidden = true
            progressFill.isHidden = true
            progressLab.isHidden = true
            actionBtn.isHidden = true
        }
    }

    @objc private func actionTapped() {
        switch state {
        case .failed:
            retryTapped?()
        case .hasNews:
            selectFileTapped?()
        default:
            break
        }
    }
}
