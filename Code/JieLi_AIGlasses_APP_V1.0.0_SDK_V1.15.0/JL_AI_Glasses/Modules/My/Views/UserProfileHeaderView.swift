//
//  UserProfileHeaderView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import Kingfisher
import RswiftResources

final class UserProfileHeaderView: BaseView {

    // MARK: - Public

    var onTap: (() -> Void)?

    var nickname: String? {
        get { nicknameLab.text }
        set { nicknameLab.text = newValue }
    }

    var phone: String? {
        get { phoneLab.text }
        set { phoneLab.text = newValue }
    }

    func setAvatar(url: String?, placeholder: UIImage?) {
        if let urlString = url, let url = URL(string: urlString) {
            avatarImgv.kf.setImage(with: url, placeholder: placeholder)
        } else {
            avatarImgv.kf.cancelDownloadTask()
            avatarImgv.image = placeholder
        }
    }

    /// 本地头像优先展示，本地不存在时回退服务端 URL
    func setAvatar(localImage: UIImage?, url: String?, placeholder: UIImage?) {
        if let localImage = localImage {
            avatarImgv.kf.cancelDownloadTask()
            avatarImgv.image = localImage
        } else {
            setAvatar(url: url, placeholder: placeholder)
        }
    }

    // MARK: - UI Components

    private let avatarImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.image = R.image.picture_default()
        imgv.layer.cornerRadius = 33
        imgv.layer.masksToBounds = true
        return imgv
    }()

    private let nicknameLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let phoneLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.46)
        return lab
    }()

    private lazy var infoStack: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [nicknameLab, phoneLab])
        stack.axis = .vertical
        stack.spacing = 4
        stack.alignment = .leading
        return stack
    }()

    private let profileArrowImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_next()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: - Init

    override func initUI() {
        super.initUI()

        addSubview(avatarImgv)
        addSubview(infoStack)
        addSubview(profileArrowImgv)

        avatarImgv.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(66)
        }

        infoStack.snp.makeConstraints { make in
            make.left.equalTo(avatarImgv.snp.right).offset(23)
            make.centerY.equalTo(avatarImgv)
        }

        profileArrowImgv.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(26)
            make.centerY.equalTo(avatarImgv)
            make.width.height.equalTo(16)
        }

        // 整体点击
        let tap = UITapGestureRecognizer(target: self, action: #selector(viewTapped))
        addGestureRecognizer(tap)
    }

    @objc private func viewTapped() {
        onTap?()
    }
}
