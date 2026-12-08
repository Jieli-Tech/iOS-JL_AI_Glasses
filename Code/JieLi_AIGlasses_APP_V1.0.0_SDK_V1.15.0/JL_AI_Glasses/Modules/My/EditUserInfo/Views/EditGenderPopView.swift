//
//  EditGenderPopView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit
import RswiftResources

/// 性别选择底部弹窗（page_edit_gender）
/// 设计稿：底部滑出，顶部圆角 16px，半透明遮罩
final class EditGenderPopView: BaseView {

    // MARK: - Properties

    private var selectedGender: Gender?
    private var onConfirm: ((Gender) -> Void)?

    // MARK: - UI

    private let overlay = UIView()
    private let panel = UIView()

    // 标题行
    private let titleLabel = UILabel()
    private let closeBtn = UIButton(type: .custom)

    // 女选项
    private let femaleContainer = UIView()
    private let femaleCircle = UIView()
    private let femaleIcon = UIImageView()
    private let femaleLabel = UILabel()

    // 男选项
    private let maleContainer = UIView()
    private let maleCircle = UIView()
    private let maleIcon = UIImageView()
    private let maleLabel = UILabel()

    // 确定按钮
    private let confirmBtn = UIButton(type: .custom)

    // 动画约束
    private var panelBottomConstraint: Constraint?

    // MARK: - Init

    override func initUI() {
        backgroundColor = .clear

        // 半透明遮罩
        overlay.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        overlay.alpha = 0
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismiss))
        overlay.addGestureRecognizer(tap)
        addSubview(overlay)
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }

        // 白色底部面板 — 仅顶部圆角
        panel.backgroundColor = .white
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.clipsToBounds = true
        addSubview(panel)
        panel.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview()
            panelBottomConstraint = mk.bottom.equalToSuperview().offset(500).constraint
        }

        // 标题行 — "选择你的性别" + 关闭按钮
        titleLabel.text = R.string.localizable.selectYourGender()
        titleLabel.font = .systemFont(ofSize: 16, weight: .medium)
        titleLabel.textColor = UIColor.eHex("#000000", alpha: 0.9)
        titleLabel.textAlignment = .center
        panel.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { mk in
            mk.top.equalToSuperview().offset(24)
            mk.centerX.equalToSuperview()
        }

        closeBtn.setImage(R.image.icon_close_16(), for: .normal)
        closeBtn.addTarget(self, action: #selector(dismiss), for: .touchUpInside)
        panel.addSubview(closeBtn)
        closeBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-12)
            mk.centerY.equalTo(titleLabel)
            mk.width.height.equalTo(32)
        }

        // 选项列表容器
        let listContainer = UIView()
        panel.addSubview(listContainer)
        listContainer.snp.makeConstraints { mk in
            mk.top.equalTo(titleLabel.snp.bottom).offset(24)
            mk.centerX.equalToSuperview()
            mk.width.equalTo(214)
            mk.height.equalTo(113)
        }

        // 女选项（左侧）
        setupGenderOption(
            container: femaleContainer, circle: femaleCircle,
            icon: femaleIcon, label: femaleLabel,
            parent: listContainer, isLeft: true
        )
        femaleIcon.image = R.image.img_gender_girl()
        femaleLabel.text = R.string.localizable.female()
        let femaleTap = UITapGestureRecognizer(target: self, action: #selector(femaleTapped))
        femaleContainer.addGestureRecognizer(femaleTap)

        // 男选项（右侧）
        setupGenderOption(
            container: maleContainer, circle: maleCircle,
            icon: maleIcon, label: maleLabel,
            parent: listContainer, isLeft: false
        )
        maleIcon.image = R.image.img_gender_boy()
        maleLabel.text = R.string.localizable.male()
        let maleTap = UITapGestureRecognizer(target: self, action: #selector(maleTapped))
        maleContainer.addGestureRecognizer(maleTap)

        // 确定按钮
        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
        confirmBtn.setTitleColor(.white, for: .normal)
        confirmBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        confirmBtn.backgroundColor = UIColor.eHex("#3D9AFF")
        confirmBtn.layer.cornerRadius = 22
        confirmBtn.clipsToBounds = true
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        panel.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.top.equalTo(listContainer.snp.bottom).offset(32)
            mk.left.right.equalToSuperview().inset(20)
            mk.height.equalTo(44)
            mk.bottom.equalToSuperview().offset(-58)
        }
    }

    /// 创建单个性别选项：圆形头像(80x80) + 底部分文字
    private func setupGenderOption(
        container: UIView, circle: UIView,
        icon: UIImageView, label: UILabel,
        parent: UIView, isLeft: Bool
    ) {
        container.addSubview(circle)
        container.addSubview(label)
        parent.addSubview(container)

        container.snp.makeConstraints { mk in
            mk.top.bottom.equalToSuperview()
            mk.width.equalTo(80)
            if isLeft {
                mk.left.equalToSuperview()
            } else {
                mk.left.equalTo(parent.snp.centerX).offset(27)
            }
        }

        // 圆形头像 80x80 + 边框
        circle.backgroundColor = .white
        circle.layer.cornerRadius = 40
        circle.layer.borderWidth = 1
        circle.layer.borderColor = UIColor.eHex("#979797", alpha: 1.0).cgColor
        circle.clipsToBounds = true
        circle.snp.makeConstraints { mk in
            mk.top.centerX.equalToSuperview()
            mk.width.height.equalTo(80)
        }

        icon.contentMode = .scaleAspectFill
        circle.addSubview(icon)
        icon.snp.makeConstraints { mk in
            mk.edges.equalToSuperview().inset(1)
        }

        // 性别文字
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        label.snp.makeConstraints { mk in
            mk.top.equalTo(circle.snp.bottom).offset(12)
            mk.centerX.equalToSuperview()
        }
    }

    // MARK: - Public

    /// 从底部弹出
    func show(in parent: UIView, currentGender: Gender?, onConfirm: @escaping (Gender) -> Void) {
        self.onConfirm = onConfirm
        frame = parent.bounds
        parent.addSubview(self)

        if let g = currentGender {
            selectedGender = g
            updateSelection(isMale: g == .male)
        }

        layoutIfNeeded()
        panelBottomConstraint?.update(offset: 0)
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.overlay.alpha = 1
            self.layoutIfNeeded()
        }
    }

    /// 从底部滑出
    @objc func dismiss() {
        panelBottomConstraint?.update(offset: 500)
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseIn, animations: {
            self.overlay.alpha = 0
            self.layoutIfNeeded()
        }) { _ in self.removeFromSuperview() }
    }

    // MARK: - Actions

    @objc private func femaleTapped() {
        selectedGender = .female
        updateSelection(isMale: false)
    }

    @objc private func maleTapped() {
        selectedGender = .male
        updateSelection(isMale: true)
    }

    @objc private func confirmTapped() {
        guard let gender = selectedGender else { return }
        dismiss()
        onConfirm?(gender)
    }

    // MARK: - Helpers

    /// 选中态：蓝色圆形边框(1.5pt) + 蓝色文字
    /// 未选中：灰色圆形边框(1pt) + 黑色文字
    private func updateSelection(isMale: Bool) {
        let selBorderColor = UIColor.eHex("#3D9AFF").cgColor
        let norBorderColor = UIColor.eHex("#979797", alpha: 1.0).cgColor
        let selTextColor = UIColor.eHex("#3D9AFF")
        let norTextColor = UIColor.eHex("#000000", alpha: 0.9)

        maleCircle.layer.borderWidth = isMale ? 1.5 : 1
        maleCircle.layer.borderColor = isMale ? selBorderColor : norBorderColor
        maleLabel.textColor = isMale ? selTextColor : norTextColor

        femaleCircle.layer.borderWidth = isMale ? 1 : 1.5
        femaleCircle.layer.borderColor = isMale ? norBorderColor : selBorderColor
        femaleLabel.textColor = isMale ? norTextColor : selTextColor
    }
}
