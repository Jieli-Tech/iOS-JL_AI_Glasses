//
//  EQModeDetailCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// EQ 模式 CollectionView Cell
class EQModeDetailCell: UICollectionViewCell {
    static let reuseIdentifier = "EQModeDetailCell"

    private let bgView: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 21
        view.layer.masksToBounds = true
        view.backgroundColor = .eHex("#F5F6FB")
        return view
    }()

    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        return iv
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        contentView.addSubview(bgView)
        bgView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.width.height.equalTo(42)
            make.centerX.equalToSuperview()
        }

        bgView.addSubview(iconImageView)
        iconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(28)
        }

        contentView.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(bgView.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(4)
            make.bottom.lessThanOrEqualToSuperview().offset(-8)
        }
    }

    func configure(with mode: AudioEffectMode, isSelected: Bool) {
        iconImageView.image = isSelected ? mode.iconSelected : mode.iconNormal
        titleLabel.text = mode.title

        if isSelected {
            bgView.backgroundColor = .eHex("#3D9AFF")
            titleLabel.textColor = .eHex("#3D9AFF")
        } else {
            bgView.backgroundColor = .eHex("#F5F6FB")
            titleLabel.textColor = .eHex("#000000", alpha: 0.9)
        }
    }
}
