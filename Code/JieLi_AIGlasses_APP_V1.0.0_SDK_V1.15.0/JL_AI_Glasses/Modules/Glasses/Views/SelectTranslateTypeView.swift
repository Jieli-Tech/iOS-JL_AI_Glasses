//
//  SelectTranslateTypeView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/5.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JLLogHelper

/// 翻译类型选择弹窗（底部弹出）
final class SelectTranslateTypeView: BaseView {

    /// 翻译类型
    enum TranslateType {
        case faceToFace
        case simultaneous
    }

    // MARK: - 回调

    /// 选中翻译类型
    var onSelectType: ((TranslateType) -> Void)?
    /// 弹窗关闭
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
        lab.text = R.string.localizable.translate()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textAlignment = .center
        return lab
    }()

    private let closeBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        return btn
    }()

    // MARK: 卡片 1 —— 面对面翻译

    private let faceToFaceCard: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#F3F4F6")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let faceToFaceIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_facetoface()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let faceToFaceTitleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.faceToFaceTranslation()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        return lab
    }()

    private let faceToFaceDescLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.oneHoldsPhoneAnotherWearsGlassesForBidirectionalTranslation()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.numberOfLines = 0
        return lab
    }()

    private let faceToFaceArrow: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_next()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: 卡片 2 —— 同声传译

    private let simultaneousCard: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#F3F4F6")
        v.layer.cornerRadius = 8
        v.layer.masksToBounds = true
        return v
    }()

    private let simultaneousIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_simultaneous()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let simultaneousTitleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.simultaneousInterpretation()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        return lab
    }()

    private let simultaneousDescLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.putPhoneNearAudioGlassesPlayTranslation()
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.numberOfLines = 0
        return lab
    }()

    private let simultaneousArrow: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_next()
        imgv.contentMode = .scaleAspectFit
        return imgv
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

        containerView.addSubview(titleLab)
        containerView.addSubview(closeBtn)

        containerView.addSubview(faceToFaceCard)
        faceToFaceCard.addSubview(faceToFaceIcon)
        faceToFaceCard.addSubview(faceToFaceTitleLab)
        faceToFaceCard.addSubview(faceToFaceDescLab)
        faceToFaceCard.addSubview(faceToFaceArrow)

        containerView.addSubview(simultaneousCard)
        simultaneousCard.addSubview(simultaneousIcon)
        simultaneousCard.addSubview(simultaneousTitleLab)
        simultaneousCard.addSubview(simultaneousDescLab)
        simultaneousCard.addSubview(simultaneousArrow)
    }

    private func setupConstraints() {
        bgView.snp.makeConstraints { $0.edges.equalToSuperview() }

        containerView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        // 标题栏
        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(24)
            make.centerX.equalToSuperview()
        }
        closeBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalTo(titleLab)
            make.width.height.equalTo(16)
        }

        // 卡片 1 —— 面对面翻译
        faceToFaceCard.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(16)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }
        faceToFaceIcon.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }
        faceToFaceTitleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalTo(faceToFaceIcon.snp.right).offset(12)
            make.right.lessThanOrEqualTo(faceToFaceArrow.snp.left).offset(-4)
        }
        faceToFaceDescLab.snp.makeConstraints { make in
            make.top.equalTo(faceToFaceTitleLab.snp.bottom).offset(2)
            make.left.equalTo(faceToFaceTitleLab)
            make.right.lessThanOrEqualTo(faceToFaceArrow.snp.left).offset(-4)
            make.bottom.equalToSuperview().offset(-16)
        }
        faceToFaceArrow.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        // 卡片 2 —— 同声传译
        simultaneousCard.snp.makeConstraints { make in
            make.top.equalTo(faceToFaceCard.snp.bottom).offset(20)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }
        simultaneousIcon.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }
        simultaneousTitleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalTo(simultaneousIcon.snp.right).offset(12)
            make.right.lessThanOrEqualTo(simultaneousArrow.snp.left).offset(-4)
        }
        simultaneousDescLab.snp.makeConstraints { make in
            make.top.equalTo(simultaneousTitleLab.snp.bottom).offset(2)
            make.left.equalTo(simultaneousTitleLab)
            make.right.lessThanOrEqualTo(simultaneousArrow.snp.left).offset(-4)
            make.bottom.equalToSuperview().offset(-16)
        }
        simultaneousArrow.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }

        // 底部安全区域
        simultaneousCard.snp.makeConstraints { make in
            make.bottom.equalTo(safeAreaLayoutGuide.snp.bottom).offset(-8)
        }
    }

    private func setupActions() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        bgView.addGestureRecognizer(tap)
        bgView.isUserInteractionEnabled = true

        closeBtn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        let faceTap = UITapGestureRecognizer(target: self, action: #selector(faceToFaceTapped))
        faceToFaceCard.addGestureRecognizer(faceTap)
        faceToFaceCard.isUserInteractionEnabled = true

        let simTap = UITapGestureRecognizer(target: self, action: #selector(simultaneousTapped))
        simultaneousCard.addGestureRecognizer(simTap)
        simultaneousCard.isUserInteractionEnabled = true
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

    @objc private func faceToFaceTapped() {
        JLLogManager.logLevel(.DEBUG, content: "[SelectTranslateTypeView] 选中面对面翻译")
        dismiss()
        onSelectType?(.faceToFace)
    }

    @objc private func simultaneousTapped() {
        JLLogManager.logLevel(.DEBUG, content: "[SelectTranslateTypeView] 选中同声传译")
        dismiss()
        onSelectType?(.simultaneous)
    }

    // MARK: - 公开方法

    func show() {
        guard let window = AppDelegate.getKeyWindow() else {
            JLLogManager.logLevel(.DEBUG, content: "SelectTranslateTypeView: keyWindow 不可用")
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
