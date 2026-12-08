//
//  SyncTraBottomView.swift
//  NewJieliZhiNeng
//
//  Created by EzioChan on 2025/5/27.
//  Copyright © 2025 杰理科技. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

class SimulTraBottomView: BaseView {
    private let lineView = UIView()
    let controlBtn = UIButton()
    let stopBtn = UIButton()

    override func initUI() {
        super.initUI()
        backgroundColor = .white
        lineView.backgroundColor = .eHex("#EBEBEB")

        controlBtn.setImage(R.image.icon_pause(), for: .normal)
        stopBtn.setImage(R.image.icon_end(), for: .normal)

        addSubview(lineView)
        addSubview(controlBtn)
        addSubview(stopBtn)

        lineView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.height.equalTo(0.5)
            make.top.equalToSuperview()
        }
        controlBtn.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().inset(4)
            make.width.height.equalTo(52)
        }
        stopBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(12)
            make.centerY.equalTo(controlBtn)
        }
    }

    override func initData() {
        super.initData()
    }
}
