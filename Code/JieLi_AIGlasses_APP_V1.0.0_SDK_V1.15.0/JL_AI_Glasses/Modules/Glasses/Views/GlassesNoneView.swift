//
//  GlassesNoneView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

class GlassesNoneView: BaseView {
    
    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.welcomeToJLAIGlasses()
        lab.textColor = .black
        lab.font = UIFont.systemFont(ofSize: 23, weight: .semibold)
        lab.textAlignment = .center
        return lab
    }()
    
    private let sencondLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.letSStartTheJourneyOfSmartGlassesExperience()
        lab.textColor = .eHex("#000000", alpha: 0.33)
        lab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        lab.textAlignment = .center
        return lab
    }()
    
    private let glassImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.img_glasses_dis()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()
    
    private let pairBtn: InsetButton = {
        let btn = InsetButton(type: .custom)
        btn.setTitle(R.string.localizable.pairGlassesWithYourPhone(), for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        btn.backgroundColor = R.color.colorPairBtn()
        btn.layer.cornerRadius = 22
        btn.layer.masksToBounds = true
        
        // 设置眼镜图标
        if let glassesIcon = R.image.icon_glasses()?.withRenderingMode(.alwaysTemplate) {
            btn.setImage(glassesIcon, for: .normal)
            btn.tintColor = .white
            btn.imageView?.contentMode = .scaleAspectFit
        }
        
        // 调整图片和文字的位置
        btn.imageTitleSpacing = 4
        
        return btn
    }()
    
    // 按钮点击回调
    var pairButtonAction: (() -> Void)?
    
    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupConstraints()
        setupActions()
    }
    
    // MARK: - UI 设置
    
    private func setupUI() {
        backgroundColor = .clear
        addSubview(titleLab)
        addSubview(sencondLab)
        addSubview(glassImgv)
        addSubview(pairBtn)
    }
    
    private func setupConstraints() {
        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.centerX.equalToSuperview()
            make.left.right.equalToSuperview().inset(20)
        }
        
        sencondLab.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
            make.left.right.equalToSuperview().inset(20)
        }
        
        glassImgv.snp.makeConstraints { make in
            make.top.equalTo(sencondLab.snp.bottom).offset(30)
            make.centerX.equalToSuperview()
        }
        
        pairBtn.snp.makeConstraints { make in
            make.top.equalTo(glassImgv.snp.bottom).offset(150)
            make.centerX.equalToSuperview()
            make.left.right.equalToSuperview().inset(20)
            make.height.equalTo(44)
            make.bottom.equalToSuperview()
        }
    }
    
    private func setupActions() {
        pairBtn.addTarget(self, action: #selector(pairButtonTapped), for: .touchUpInside)
    }
    
    @objc private func pairButtonTapped() {
        // 显示扫描配对弹窗
        pairButtonAction?()
    }
    
    // MARK: - 公共方法
    
    /// 设置配对按钮点击事件
    func setPairButtonTarget(target: Any?, action: Selector) {
        pairBtn.addTarget(target, action: action, for: .touchUpInside)
    }
    
    /// 设置配对按钮点击回调
    func setPairButtonAction(_ action: @escaping () -> Void) {
        pairButtonAction = action
    }
}
