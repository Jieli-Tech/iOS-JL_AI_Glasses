//
//  AIChatMessageCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 用户消息气泡（右侧）
final class AIChatUserCell: UITableViewCell {

    private let bubbleView = UIView()
    private let contentLab = UILabel()
    private let selectImgv = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        bubbleView.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.18)
        bubbleView.layer.cornerRadius = 8
        bubbleView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]

        contentLab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        contentLab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        contentLab.numberOfLines = 0
        contentLab.lineBreakMode = .byWordWrapping

        selectImgv.contentMode = .scaleAspectFit
        selectImgv.isHidden = true

        contentView.addSubview(bubbleView)
        contentView.addSubview(selectImgv)
        bubbleView.addSubview(contentLab)

        selectImgv.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(20)
            make.centerY.equalTo(bubbleView)
        }

        bubbleView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.bottom.equalToSuperview().offset(-8)
            make.right.equalToSuperview().offset(-12)
            make.left.greaterThanOrEqualToSuperview().offset(104)
        }

        contentLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.bottom.equalToSuperview().offset(-12)
            make.left.equalToSuperview().offset(11)
            make.right.equalToSuperview().offset(-20)
        }
    }

    func configure(with message: AIChatMessage, isEditing: Bool = false, isSelected: Bool = false) {
        contentLab.text = message.content
        selectImgv.isHidden = !isEditing
        selectImgv.image = isSelected ? R.image.login_icon_choose_sel() : R.image.login_choose_nor()
        bubbleView.snp.remakeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.bottom.equalToSuperview().offset(-8)
            make.right.equalToSuperview().offset(-12)
            make.left.greaterThanOrEqualToSuperview().offset(isEditing ? 48 : 104)
        }
    }
}

/// AI 消息气泡（左侧，带头像与操作区）
final class AIChatAssistantCell: UITableViewCell {

    var onCopy: ((String) -> Void)?
    var onLike: ((String) -> Void)?
    var onUnlike: ((String) -> Void)?

    private let avatarImgv = UIImageView()
    private let bubbleView = UIView()
    private let contentLab = UILabel()
    private let actionStack = UIStackView()
    private let copyBtn = UIButton(type: .custom)
    private let likeBtn = UIButton(type: .custom)
    private let unlikeBtn = UIButton(type: .custom)
    private let selectImgv = UIImageView()

    private var messageId = ""

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        avatarImgv.image = R.image.aitalk_img_ai()
        avatarImgv.contentMode = .scaleAspectFill
        avatarImgv.layer.cornerRadius = 16
        avatarImgv.layer.masksToBounds = true

        bubbleView.backgroundColor = UIColor.eHex("#FFFFFF")
        bubbleView.layer.cornerRadius = 8
        bubbleView.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]

        contentLab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        contentLab.textColor = UIColor.eHex("#242424")
        contentLab.numberOfLines = 0
        contentLab.lineBreakMode = .byWordWrapping

        copyBtn.setImage(R.image.aitalk_icon_copy(), for: .normal)
        likeBtn.setImage(R.image.aitalk_icon_like_nor(), for: .normal)
        unlikeBtn.setImage(R.image.aitalk_icon_unlike_nor(), for: .normal)
        copyBtn.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)
        likeBtn.addTarget(self, action: #selector(likeTapped), for: .touchUpInside)
        unlikeBtn.addTarget(self, action: #selector(unlikeTapped), for: .touchUpInside)

        actionStack.axis = .horizontal
        actionStack.alignment = .center
        actionStack.distribution = .fill
        actionStack.spacing = 12
        actionStack.addArrangedSubview(copyBtn)
        actionStack.addArrangedSubview(likeBtn)
        actionStack.addArrangedSubview(unlikeBtn)

        selectImgv.contentMode = .scaleAspectFit
        selectImgv.isHidden = true

        contentView.addSubview(avatarImgv)
        contentView.addSubview(selectImgv)
        contentView.addSubview(bubbleView)
        bubbleView.addSubview(contentLab)
        bubbleView.addSubview(actionStack)

        copyBtn.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
        likeBtn.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
        unlikeBtn.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }

        selectImgv.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(20)
            make.centerY.equalTo(avatarImgv)
        }

        avatarImgv.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(32)
        }

        bubbleView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalTo(avatarImgv.snp.right).offset(8)
            make.right.lessThanOrEqualToSuperview().offset(-12)
            make.bottom.equalToSuperview().offset(-8)
        }

        contentLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(10)
            make.left.equalToSuperview().offset(12)
            make.right.equalToSuperview().offset(-12)
        }

        actionStack.snp.makeConstraints { make in
            make.top.equalTo(contentLab.snp.bottom).offset(12)
            make.right.equalToSuperview().offset(-12)
            make.height.equalTo(20)
            make.bottom.equalToSuperview().offset(-12)
        }
    }

    func configure(with message: AIChatMessage, isEditing: Bool = false, isSelected: Bool = false) {
        messageId = message.messageId
        contentLab.text = message.content

        let likeImage = message.feedback == .like ? R.image.aitalk_icon_like_sel() : R.image.aitalk_icon_like_nor()
        likeBtn.setImage(likeImage, for: .normal)

        let unlikeImage = message.feedback == .unlike ? R.image.aitalk_icon_unlike_sel() : R.image.aitalk_icon_unlike_nor()
        unlikeBtn.setImage(unlikeImage, for: .normal)

        selectImgv.isHidden = !isEditing
        selectImgv.image = isSelected ? R.image.login_icon_choose_sel() : R.image.login_choose_nor()
        actionStack.isHidden = isEditing
        avatarImgv.snp.remakeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.left.equalToSuperview().offset(isEditing ? 48 : 16)
            make.width.height.equalTo(32)
        }
    }

    @objc private func copyTapped() {
        onCopy?(messageId)
    }

    @objc private func likeTapped() {
        onLike?(messageId)
    }

    @objc private func unlikeTapped() {
        onUnlike?(messageId)
    }
}

/// 用户图文消息（文字气泡 + 图片，右侧）
final class AIChatUserMediaCell: UITableViewCell {

    var onPhotoTapped: ((UIImage) -> Void)?
    var onPhotoLongPressed: ((UIImage, UIView) -> Void)?

    private let bubbleView = UIView()
    private let contentLab = UILabel()
    private let photoImgv = UIImageView()
    private let selectImgv = UIImageView()

    private var bubbleAdded = false
    private var currentImage: UIImage?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func initUI() {
        backgroundColor = .clear
        selectionStyle = .none

        bubbleView.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.18)
        bubbleView.layer.cornerRadius = 8
        bubbleView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]

        contentLab.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        contentLab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        contentLab.numberOfLines = 0
        contentLab.lineBreakMode = .byWordWrapping
        bubbleView.addSubview(contentLab)

        contentLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.bottom.equalToSuperview().offset(-12)
            make.left.equalToSuperview().offset(11)
            make.right.equalToSuperview().offset(-20)
        }

        photoImgv.contentMode = .scaleAspectFill
        photoImgv.layer.cornerRadius = 8
        photoImgv.layer.masksToBounds = true
        photoImgv.isUserInteractionEnabled = true

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(photoTapped))
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(photoLongPressed(_:)))
        longPressGesture.minimumPressDuration = 0.5
        photoImgv.addGestureRecognizer(tapGesture)
        photoImgv.addGestureRecognizer(longPressGesture)

        selectImgv.contentMode = .scaleAspectFit
        selectImgv.isHidden = true

        contentView.addSubview(photoImgv)
        contentView.addSubview(selectImgv)
    }

    func configure(with message: AIChatMessage, isEditing: Bool = false, isSelected: Bool = false) {
        currentImage = message.image
        photoImgv.image = currentImage

        selectImgv.isHidden = !isEditing
        selectImgv.image = isSelected ? R.image.login_icon_choose_sel() : R.image.login_choose_nor()
        selectImgv.snp.remakeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.width.height.equalTo(20)
            make.centerY.equalTo(photoImgv)
        }

        let bubbleLeftOffset = isEditing ? 48 : 104
        if !message.content.isEmpty {
            contentLab.text = message.content
            addBubbleIfNeeded()
            bubbleView.snp.remakeConstraints { make in
                make.top.equalToSuperview().offset(8)
                make.right.equalToSuperview().offset(-12)
                make.left.greaterThanOrEqualToSuperview().offset(bubbleLeftOffset)
            }
            photoImgv.snp.remakeConstraints { make in
                make.right.equalToSuperview().offset(-12)
                make.width.equalTo(263)
                make.height.equalTo(172)
                make.bottom.equalToSuperview().offset(-8)
                make.top.equalTo(bubbleView.snp.bottom).offset(8)
            }
        } else {
            removeBubbleIfNeeded()
            photoImgv.snp.remakeConstraints { make in
                make.right.equalToSuperview().offset(-12)
                make.width.equalTo(263)
                make.height.equalTo(172)
                make.bottom.equalToSuperview().offset(-8)
                make.top.equalToSuperview().offset(8)
            }
        }
    }

    private func addBubbleIfNeeded() {
        guard !bubbleAdded else { return }
        contentView.addSubview(bubbleView)
        bubbleAdded = true
    }

    private func removeBubbleIfNeeded() {
        guard bubbleAdded else { return }
        bubbleView.snp.removeConstraints()
        bubbleView.removeFromSuperview()
        bubbleAdded = false
    }

    @objc private func photoTapped() {
        guard let image = currentImage else { return }
        onPhotoTapped?(image)
    }

    @objc private func photoLongPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let image = currentImage else { return }
        onPhotoLongPressed?(image, photoImgv)
    }
}
