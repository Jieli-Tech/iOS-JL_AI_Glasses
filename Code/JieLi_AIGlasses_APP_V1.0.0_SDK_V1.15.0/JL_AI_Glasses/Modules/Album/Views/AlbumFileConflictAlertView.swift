//
//  AlbumFileConflictAlertView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

/// 文件冲突处理弹窗
/// 用于提示用户传输的文件与相册中的文件同名，选择覆盖或跳过
class AlbumFileConflictAlertView: BaseView {

    var onCoverAll: (() -> Void)?
    var onSkipAll: (() -> Void)?

    private let bgView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.3)
        return view
    }()

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 16
        view.layer.masksToBounds = true
        return view
    }()

    /// 标题标签
    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.tip()
        lab.textColor = .eHex("#242424", alpha: 1.0)
        lab.font = .systemFont(ofSize: 18, weight: .medium)
        lab.textAlignment = .center
        return lab
    }()

    /// 提示内容标签
    private let messageLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.theFileBeingTransferredHasTheSameNameAsAFileInTheAlbumOverwritingWillReplaceTheOriginalContentPleaseChooseToOverwriteOrSkip()
        lab.textColor = .eHex("#666666", alpha: 1.0)
        lab.font = .systemFont(ofSize: 15, weight: .regular)
        lab.textAlignment = .center
        lab.numberOfLines = 0
        return lab
    }()

    private let coverAllBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.coverAll(), for: .normal)
        btn.setTitleColor(.eHex("#1689FC", alpha: 1.0), for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 18, weight: .medium)
        btn.backgroundColor = .white
        return btn
    }()

    private let skipAllBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.skipAll(), for: .normal)
        btn.setTitleColor(.eHex("#1689FC", alpha: 1.0), for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 18, weight: .medium)
        btn.backgroundColor = .white
        return btn
    }()

    private let lineVertical: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F7F7F7", alpha: 1.0)
        return view
    }()

    private let lineHorizontal: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F7F7F7", alpha: 1.0)
        return view
    }()

    override func initUI() {
        super.initUI()
        setupUI()
        setupActions()
    }

    private func setupUI() {
        addSubview(bgView)
        addSubview(containerView)
        containerView.addSubview(titleLab)
        containerView.addSubview(messageLab)
        containerView.addSubview(lineHorizontal)
        containerView.addSubview(coverAllBtn)
        containerView.addSubview(lineVertical)
        containerView.addSubview(skipAllBtn)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        containerView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.left.equalToSuperview().offset(40)
            make.right.equalToSuperview().offset(-40)
        }

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-20)
        }

        messageLab.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(16)
            make.left.equalToSuperview().offset(20)
            make.right.equalToSuperview().offset(-20)
        }

        lineHorizontal.snp.makeConstraints { make in
            make.top.equalTo(messageLab.snp.bottom).offset(24)
            make.left.right.equalToSuperview()
            make.height.equalTo(1)
        }

        coverAllBtn.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalToSuperview()
            make.height.equalTo(50)
            make.bottom.equalToSuperview()
        }

        lineVertical.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalTo(coverAllBtn.snp.right)
            make.width.equalTo(1)
            make.height.equalTo(50)
        }

        skipAllBtn.snp.makeConstraints { make in
            make.top.equalTo(lineHorizontal.snp.bottom)
            make.left.equalTo(lineVertical.snp.right)
            make.right.equalToSuperview()
            make.height.equalTo(50)
            make.width.equalTo(coverAllBtn.snp.width)
            make.bottom.equalToSuperview()
        }
    }

    private func setupActions() {
        coverAllBtn.addTarget(self, action: #selector(coverAllTapped), for: .touchUpInside)
        skipAllBtn.addTarget(self, action: #selector(skipAllTapped), for: .touchUpInside)
        bgView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(bgTapped)))
    }

    @objc private func coverAllTapped() {
        dismiss()
        onCoverAll?()
    }

    @objc private func skipAllTapped() {
        dismiss()
        onSkipAll?()
    }

    @objc private func bgTapped() {
        // 点击背景不关闭弹窗，必须选择操作
    }

    /// 设置自定义标题
    func setTitle(_ title: String) {
        titleLab.text = title
    }

    /// 设置自定义提示内容
    func setMessage(_ message: String) {
        messageLab.text = message
    }

    func show() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        window.addSubview(self)
        self.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        self.alpha = 0
        containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.containerView.transform = .identity
        }
    }

    /// 外部收起弹窗（如中止导入并离开相册）
    func hide() {
        dismiss()
    }

    private func dismiss() {
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn) {
            self.alpha = 0
            self.containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}
