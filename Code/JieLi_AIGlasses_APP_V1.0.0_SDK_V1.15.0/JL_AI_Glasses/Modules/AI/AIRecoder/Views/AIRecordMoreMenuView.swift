//
//  AIRecordMoreMenuView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources

/// 录音详情页 “更多” 弹出菜单（导出 / 重命名 / 删除）
final class AIRecordMoreMenuView: UIView {

    var onExport: (() -> Void)?
    var onRename: (() -> Void)?
    var onDelete: (() -> Void)?

    private static let cardWidth: CGFloat = 114
    private static let rowHeight: CGFloat = 44
    private static let verticalPadding: CGFloat = 6

    private let backgroundView = UIControl()
    private let cardView = UIView()

    // MARK: - Show / Dismiss

    func show(in window: UIWindow, anchorRect: CGRect) {
        frame = window.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        backgroundView.frame = bounds
        backgroundView.backgroundColor = .clear
        backgroundView.addTarget(self, action: #selector(backgroundTapped), for: .touchUpInside)
        addSubview(backgroundView)

        buildCard()
        cardView.frame = cardFrame(anchorRect: anchorRect)
        cardView.alpha = 0
        cardView.transform = CGAffineTransform(translationX: 0, y: -8).scaledBy(x: 0.92, y: 0.92)
        addSubview(cardView)

        window.addSubview(self)

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.cardView.alpha = 1
            self.cardView.transform = .identity
        }
    }

    private func dismiss() {
        UIView.animate(withDuration: 0.18, delay: 0, options: .curveEaseIn) {
            self.cardView.alpha = 0
            self.cardView.transform = CGAffineTransform(translationX: 0, y: -6).scaledBy(x: 0.95, y: 0.95)
        } completion: { _ in
            self.removeFromSuperview()
        }
    }

    // MARK: - Layout

    private func cardFrame(anchorRect: CGRect) -> CGRect {
        let height = CGFloat(3) * Self.rowHeight + Self.verticalPadding * 2
        var x = anchorRect.midX - Self.cardWidth / 2
        x = max(12, min(x, bounds.width - Self.cardWidth - 12))
        let y = anchorRect.maxY + 8
        return CGRect(x: x, y: y, width: Self.cardWidth, height: height)
    }

    private func buildCard() {
        cardView.backgroundColor = UIColor.eHex("#FFFFFF")
        cardView.layer.cornerRadius = 12
        cardView.layer.shadowColor = UIColor.black.cgColor
        cardView.layer.shadowOpacity = 0.12
        cardView.layer.shadowRadius = 12
        cardView.layer.shadowOffset = CGSize(width: 0, height: 4)
        cardView.layer.masksToBounds = false

        let bgView = UIImageView(image: R.image.popout_bg())
        bgView.contentMode = .scaleToFill
        bgView.frame = cardView.bounds
        bgView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        bgView.layer.cornerRadius = cardView.layer.cornerRadius
        bgView.layer.masksToBounds = true
        cardView.addSubview(bgView)

        let rows = [
            makeRow(icon: R.image.record_icon_import(), title: R.string.localizable.export(), action: #selector(exportTapped)),
            makeRow(icon: R.image.record_icon_rename(), title: R.string.localizable.rename(), action: #selector(renameTapped)),
            makeRow(icon: R.image.record_icon_delete(), title: R.string.localizable.delete(), action: #selector(deleteTapped))
        ]

        for (index, row) in rows.enumerated() {
            row.frame = CGRect(
                x: 0,
                y: Self.verticalPadding + CGFloat(index) * Self.rowHeight,
                width: Self.cardWidth,
                height: Self.rowHeight
            )
            cardView.addSubview(row)

            if index > 0 {
                let separator = UIView(frame: CGRect(x: 12, y: Self.verticalPadding + CGFloat(index) * Self.rowHeight - 0.5, width: Self.cardWidth - 24, height: 0.5))
                separator.backgroundColor = UIColor.eHex("#ffffff")
                cardView.addSubview(separator)
            }
        }
    }

    private func makeRow(icon: UIImage?, title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)

        let iconView = UIImageView(image: icon)
        iconView.contentMode = .scaleAspectFit
        button.addSubview(iconView)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20)
        ])

        let label = UILabel()
        label.text = title
        label.font = UIFont(name: "PingFangSC-Regular", size: 14) ?? .systemFont(ofSize: 14)
        label.textColor = UIColor.eHex("#FFFFFF")
        button.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            label.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])

        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    // MARK: - Actions

    @objc private func backgroundTapped() {
        dismiss()
    }

    @objc private func exportTapped() {
        dismiss()
        onExport?()
    }

    @objc private func renameTapped() {
        dismiss()
        onRename?()
    }

    @objc private func deleteTapped() {
        dismiss()
        onDelete?()
    }
}
