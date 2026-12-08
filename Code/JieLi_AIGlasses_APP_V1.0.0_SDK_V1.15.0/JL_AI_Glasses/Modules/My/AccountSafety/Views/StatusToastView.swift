//
//  StatusToastView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit
import RswiftResources

/// Toast 显示位置
enum ToastPosition {
    case center
    case top
    case bottom
}

/// 自定义状态提示弹窗（半透明黑底，圆角 19px，左侧图标 + 文字，居中显示）
final class StatusToastView: BaseView {

    // MARK: UI

    private let containerView = UIView()
    private let iconView = UIImageView()
    private let messageLabel = UILabel()
    private let contentStack = UIStackView()

    // MARK: Init

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        // 半透明黑底容器，圆角 19px
        containerView.backgroundColor = UIColor.eHex("#000000", alpha: 0.8)
        containerView.layer.cornerRadius = 19
        containerView.clipsToBounds = true
        addSubview(containerView)

        // 左侧图标
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.snp.makeConstraints { mk in
            mk.width.height.equalTo(16)
        }

        // 文字
        messageLabel.font = UIFont(name: "PingFangSC-Regular", size: 16) ?? .systemFont(ofSize: 16)
        messageLabel.textColor = .white
        messageLabel.textAlignment = .left
        messageLabel.numberOfLines = 1
        messageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 4
        contentStack.addArrangedSubview(iconView)
        contentStack.addArrangedSubview(messageLabel)
        containerView.addSubview(contentStack)
        contentStack.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(16)
            mk.right.equalToSuperview().offset(-16)
            mk.centerY.equalToSuperview()
        }

        containerView.snp.makeConstraints { mk in
            mk.centerY.equalToSuperview()
            mk.height.equalTo(38)
            mk.width.lessThanOrEqualToSuperview().offset(-32)
        }
    }

    // MARK: Public

    /// 显示 Toast
    func show(in parent: UIView, message: String, icon: UIImage? = nil,
              position: ToastPosition = .center, duration: TimeInterval = 2.0) {
        frame = parent.bounds
        parent.addSubview(self)

        messageLabel.text = message
        iconView.image = icon
        iconView.isHidden = (icon == nil)

        // 根据位置调整约束
        containerView.snp.remakeConstraints { mk in
            mk.centerX.equalToSuperview()
            mk.height.equalTo(38)
            mk.width.lessThanOrEqualToSuperview().offset(-32)
            switch position {
            case .center:
                mk.centerY.equalToSuperview()
            case .top:
                mk.top.equalTo(parent.safeAreaLayoutGuide.snp.top).offset(60)
            case .bottom:
                mk.bottom.equalTo(parent.safeAreaLayoutGuide.snp.bottom).offset(-60)
            }
        }

        alpha = 0
        UIView.animate(withDuration: 0.25) {
            self.alpha = 1
        }

        // 自动消失
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            self?.dismiss()
        }
    }

    func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.alpha = 0
        }) { _ in
            self.removeFromSuperview()
        }
    }
}
