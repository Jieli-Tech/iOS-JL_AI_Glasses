//
//  AlbumNoneView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

class AlbumNoneView: BaseView {

    private let imgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.photo_img_box()
        return imgv
    }()
    
    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.noPhotosAvailable()
        lab.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.9)
        return lab
    }()
    
    private let subTitleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.startUsingTheGlassesToShootPhotos()
        lab.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.4)
        return lab
    }()
    
    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        addSubview(imgv)
        addSubview(titleLab)
        addSubview(subTitleLab)
        
        imgv.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-80)
            make.width.height.equalTo(180)
        }
        
        titleLab.snp.makeConstraints { make in
            make.top.equalTo(imgv.snp.bottom).offset(-12)
            make.centerX.equalToSuperview()
        }
        
        subTitleLab.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
        }
    }

}
