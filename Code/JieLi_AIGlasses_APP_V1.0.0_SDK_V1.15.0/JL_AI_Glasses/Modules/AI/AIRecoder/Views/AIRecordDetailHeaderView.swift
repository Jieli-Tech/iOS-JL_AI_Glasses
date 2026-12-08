//
//  AIRecordDetailHeaderView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// 录音详情页头部：文件名 / 日期时间 / 分隔线
final class AIRecordDetailHeaderView: BaseView {

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let dateLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.37)
        return lab
    }()

    private let timeLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.37)
        return lab
    }()

    private let separatorView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        return v
    }()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(titleLabel)
        addSubview(dateLabel)
        addSubview(timeLabel)
        addSubview(separatorView)

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalToSuperview().offset(16)
            make.right.lessThanOrEqualToSuperview().offset(-16)
        }

        dateLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(4)
            make.left.equalTo(titleLabel)
        }

        timeLabel.snp.makeConstraints { make in
            make.centerY.equalTo(dateLabel)
            make.left.equalTo(dateLabel.snp.right).offset(6)
        }

        separatorView.snp.makeConstraints { make in
            make.top.equalTo(dateLabel.snp.bottom).offset(10)
            make.left.right.equalToSuperview()
            make.height.equalTo(1)
            make.bottom.equalToSuperview().offset(-12)
        }
    }

    func configure(title: String, date: String, time: String) {
        titleLabel.text = title
        dateLabel.text = date
        timeLabel.text = time
    }
}
