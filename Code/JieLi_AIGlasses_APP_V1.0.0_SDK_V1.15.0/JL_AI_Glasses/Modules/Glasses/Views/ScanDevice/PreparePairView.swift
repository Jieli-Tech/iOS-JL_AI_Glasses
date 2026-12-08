//
//  PreparePairView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

/// 准备配对视图（步骤说明）
class PreparePairView: BaseView {
    
    // MARK: - 回调
    
    var onNextStepTapped: (() -> Void)?
    var onBackTapped: (() -> Void)?
    
    // MARK: - 子视图
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        label.textAlignment = .center
        label.text = R.string.localizable.preparePairing()
        return label
    }()
    
    private let scrollView: UIScrollView = {
        let scroll = UIScrollView()
        scroll.showsVerticalScrollIndicator = false
        return scroll
    }()
    
    private let contentView = UIView()
    
    private let stepsStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 6
        stack.alignment = .top
        return stack
    }()
    
    private let nextButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.blueLightFlashingNextStep(), for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.layer.cornerRadius = 22
        return btn
    }()
    
    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupSteps()
    }
    
    // MARK: - UI 设置
    
    private func setupUI() {
        backgroundColor = .white
        
        addSubview(titleLabel)
        addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(stepsStackView)
        addSubview(nextButton)
        
        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.centerX.equalToSuperview()
        }
        
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(20)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(nextButton.snp.top).offset(-20)
        }
        
        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(scrollView)
        }
        
        stepsStackView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        nextButton.snp.makeConstraints { make in
            make.bottom.equalToSuperview().offset(-30)
            make.left.right.equalToSuperview().inset(40)
            make.height.equalTo(44)
        }
        
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
    }
    
    private func setupSteps() {
        // 步骤1
        let step1 = createStepView(
            number: 1,
            title: PairingStep.step1.title,
            image: nil
        )
        stepsStackView.addArrangedSubview(step1)
        
        // 步骤2（带图片）
        let step2 = createStepView(
            number: 2,
            title: PairingStep.step2.title,
            image: R.image.img_glasses_scan()
        )
        stepsStackView.addArrangedSubview(step2)
        
        // 步骤3
        let step3 = createStepView(
            number: 3,
            title: PairingStep.step3.title,
            hasLine: false,
            image: nil
        )
        stepsStackView.addArrangedSubview(step3)
    }
    
    private func createStepView(number: Int, title: String,hasLine: Bool = true, image: UIImage?) -> UIView {
        let container = UIView()
        
        // 左侧数字圆圈
        let numberLabel = UILabel()
        numberLabel.text = "\(number)"
        numberLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        numberLabel.textColor = .white
        numberLabel.textAlignment = .center
        numberLabel.backgroundColor = UIColor.eHex("#3D9AFF")
        numberLabel.layer.cornerRadius = 7
        numberLabel.layer.masksToBounds = true
        
        // 标题
        let titleLabel = UILabel()
        titleLabel.text = title + "\n"
        titleLabel.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        titleLabel.textColor = .eHex("#000000", alpha: 0.7)
        titleLabel.numberOfLines = 0
        
        container.addSubview(numberLabel)
        container.addSubview(titleLabel)
        
        numberLabel.snp.makeConstraints { make in
            make.left.top.equalToSuperview()
            make.width.height.equalTo(20)
        }
        
        titleLabel.snp.makeConstraints { make in
            make.left.equalTo(numberLabel.snp.right).offset(6)
            make.right.equalToSuperview()
            make.top.equalTo(numberLabel)
        }
        
        if hasLine {
            let lineView = UIView()
            lineView.backgroundColor = .eHex("#979797")
            container.addSubview(lineView)
            
            lineView.snp.makeConstraints { make in
                make.centerX.equalTo(numberLabel)
                make.top.equalTo(numberLabel.snp.bottom).offset(4)
                make.width.equalTo(1)
                make.bottom.equalToSuperview().inset(4)
            }
        }
        
        // 如果有图片，添加图片
        if let image = image {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            container.addSubview(imageView)
            
            imageView.snp.makeConstraints { make in
                make.top.equalTo(titleLabel.snp.bottom).offset(16)
                make.left.equalTo(titleLabel)
                make.height.equalTo(154)
                make.bottom.equalToSuperview().inset(20)
            }
        } else {
            titleLabel.snp.makeConstraints { make in
                make.bottom.equalToSuperview().offset(hasLine ? -20 : 0)
            }
        }
        
        return container
    }
    
    // MARK: - 事件处理
    
    @objc private func nextTapped() {
        onNextStepTapped?()
    }
}
