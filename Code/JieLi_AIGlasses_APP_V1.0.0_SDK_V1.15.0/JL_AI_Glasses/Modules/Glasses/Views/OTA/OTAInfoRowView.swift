//
//  OTAInfoRowView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// OTA 信息行视图：左侧标签 + 右侧值
class OTAInfoRowView: BaseView {

    // MARK: - Subviews

    private let labelView: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 14)
            ?? UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.6)
        return label
    }()

    private let valueView: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return label
    }()

    // MARK: - Init

    convenience init(label: String, value: String) {
        self.init()
        labelView.text = label
        valueView.text = value
    }

    // MARK: - UI

    override func initUI() {
        addSubview(labelView)
        addSubview(valueView)

        labelView.snp.makeConstraints { make in
            make.left.centerY.equalToSuperview()
        }
        valueView.snp.makeConstraints { make in
            make.right.centerY.equalToSuperview()
        }

        self.snp.makeConstraints { make in
            make.height.equalTo(21)
        }
    }

    // MARK: - Public

    func setValue(_ text: String) {
        valueView.text = text
    }
}
