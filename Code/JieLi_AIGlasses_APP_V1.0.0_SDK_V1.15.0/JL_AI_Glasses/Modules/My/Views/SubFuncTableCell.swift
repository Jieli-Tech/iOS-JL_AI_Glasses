//
//  SubFuncTableCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift
import SnapKit
import RswiftResources

class SubFuncTableCell: UITableViewCell {
    
    struct SubFuncModel {
        let name: String
        let image: UIImage?
    }

    private let disposeBag = DisposeBag()
    private let mainView = UIView()
    private let iconImgv = UIImageView()
    private let nameLab = UILabel()
    private let rightImgv = UIImageView()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        initUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func bind(model: SubFuncModel) {
        nameLab.text = model.name
        iconImgv.image = model.image
    }
    
    private func initUI() {
        backgroundColor = .clear
        contentView.addSubview(mainView)
        mainView.backgroundColor = .white
        
        mainView.addSubview(iconImgv)
        mainView.addSubview(nameLab)
        mainView.addSubview(rightImgv)
        
        iconImgv.image = R.image.mine_icon_about()
        rightImgv.image = R.image.icon_next()
        nameLab.textColor = .eHex("#000000", alpha: 0.9)
        
        
        mainView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        iconImgv.snp.makeConstraints { make in
            make.left.equalTo(12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }
        
        nameLab.snp.makeConstraints { make in
            make.left.equalTo(iconImgv.snp.right).offset(8)
            make.centerY.equalToSuperview()
        }
        
        rightImgv.snp.makeConstraints { make in
            make.right.equalTo(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }
    }
    
    

}
