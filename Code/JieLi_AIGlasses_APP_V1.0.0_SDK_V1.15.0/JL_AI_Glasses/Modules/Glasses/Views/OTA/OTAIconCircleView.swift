//
//  OTAIconCircleView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// OTA 图标圆圈视图：160pt 圆形背景 + 居中 66pt 图标
class OTAIconCircleView: BaseView {

    // MARK: - Subviews

    let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        return iv
    }()

    // MARK: - Init

    convenience init(bgColor: UIColor, image: UIImage?) {
        self.init()
        iconImageView.image = image
    }

    // MARK: - UI

    override func initUI() {
        addSubview(iconImageView)

        iconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(160)
        }

        self.snp.makeConstraints { make in
            make.width.height.equalTo(160)
        }
    }
    
    func resetFrame(size:CGFloat) {
        self.snp.makeConstraints { make in
            make.width.height.equalTo(size)
        }

        iconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(size)
        }
    }
}
