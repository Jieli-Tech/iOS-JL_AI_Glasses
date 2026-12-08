//  Created by EzioChan on 2026/7/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import UIKit
import RswiftResources
import SnapKit

enum AboutDeviceCellPosition { case top, middle, bottom, solo }

class AboutDeviceCell: UITableViewCell {
    private let containerView: UIView = { let v = UIView(); v.backgroundColor = .white; return v }()
    private let titleLabel: UILabel = {
        let l = UILabel()
        l.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        l.textColor = .eHex("#242424"); return l
    }()
    private let valueLabel: UILabel = {
        let l = UILabel()
        l.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? UIFont.systemFont(ofSize: 14, weight: .medium)
        l.textColor = .eHex("#000000", alpha: 0.6); l.textAlignment = .right; return l
    }()
    private let arrowImageView: UIImageView = { let iv = UIImageView(); iv.image = R.image.icon_next(); iv.contentMode = .center; return iv }()
    private let separatorView: UIView = { let v = UIView(); v.backgroundColor = .eHex("#000000", alpha: 0.08); return v }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none; backgroundColor = .clear; contentView.backgroundColor = .clear; setupViews()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func setupViews() {
        contentView.addSubview(containerView)
        containerView.addSubview(titleLabel); containerView.addSubview(valueLabel)
        containerView.addSubview(arrowImageView); containerView.addSubview(separatorView)
    }
    func configure(with row: AboutDeviceRow, position: AboutDeviceCellPosition) {
        titleLabel.text = row.title; valueLabel.text = row.value
        arrowImageView.isHidden = !row.hasArrow
        separatorView.isHidden = (position == .bottom || position == .solo)
        containerView.snp.remakeConstraints { $0.edges.equalToSuperview() }
        let hasArrow = row.hasArrow
        arrowImageView.snp.remakeConstraints { make in
            make.centerY.equalToSuperview()
            if hasArrow { make.right.equalToSuperview().inset(12); make.width.height.equalTo(16) }
            else { make.right.equalToSuperview().inset(8); make.width.equalTo(0); make.height.equalTo(16) }
        }
        valueLabel.snp.remakeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalTo(arrowImageView.snp.left).offset(hasArrow ? -6 : -4)
            make.left.greaterThanOrEqualTo(titleLabel.snp.right).offset(12)
        }
        titleLabel.snp.remakeConstraints { make in
            make.left.equalToSuperview().inset(12); make.centerY.equalToSuperview()
            make.right.lessThanOrEqualTo(valueLabel.snp.left).offset(-12)
        }
        separatorView.snp.remakeConstraints { $0.left.right.equalToSuperview().inset(12); $0.bottom.equalToSuperview(); $0.height.equalTo(1) }
        containerView.layer.masksToBounds = true; containerView.layer.cornerRadius = 8
        switch position {
        case .top: containerView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        case .bottom: containerView.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        case .middle: containerView.layer.cornerRadius = 0
        case .solo: containerView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }
        containerView.snp.makeConstraints { $0.height.equalTo(52) }
    }
}
