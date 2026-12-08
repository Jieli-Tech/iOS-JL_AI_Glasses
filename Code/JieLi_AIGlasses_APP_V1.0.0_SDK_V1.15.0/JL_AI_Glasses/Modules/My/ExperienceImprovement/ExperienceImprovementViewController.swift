//
//  ExperienceImprovementViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxSwift
import RxCocoa
import SnapKit
import UIKit
import RswiftResources

/// 体验改进计划页面
final class ExperienceImprovementViewController: BaseViewController {

    // MARK: ViewModel

    private let vm = ExperienceImprovementViewModel()

    // MARK: UI - Cards

    /// 卡片一：用户体验计划
    private let firstCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let firstTitleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.userExperiencePlan()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        lab.textAlignment = .left
        return lab
    }()

    private let firstDescLabel: UILabel = {
        let lab = UILabel()
        lab.numberOfLines = 2
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.font = UIFont.systemFont(ofSize: 11)
        lab.lineBreakMode = .byWordWrapping
        return lab
    }()

    private let firstSwitch: UISwitch = {
        let sw = UISwitch()
        sw.onTintColor = UIColor.eHex("#3D9AFF")
        sw.thumbTintColor = .white
        sw.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        return sw
    }()

    /// 卡片二：JL AI 改进计划

    private let secondCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let secondTitleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.jlaiImprovementPlan()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        lab.textAlignment = .left
        return lab
    }()

    private let secondDescLabel: UILabel = {
        let lab = UILabel()
        lab.numberOfLines = 0
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.font = UIFont.systemFont(ofSize: 11)
        lab.lineBreakMode = .byWordWrapping
        return lab
    }()

    private let secondSwitch: UISwitch = {
        let sw = UISwitch()
        sw.onTintColor = UIColor.eHex("#3D9AFF")
        sw.thumbTintColor = .white
        sw.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        return sw
    }()

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.experienceImprovementPlan()
        view.backgroundColor = UIColor.eHex("#F4F8FB")
        setupViews()
        bind()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
    }

    // MARK: Layout

    private func setupViews() {
        // 卡片一
        view.addSubview(firstCard)
        firstCard.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(96)
        }

        firstCard.addSubview(firstTitleLabel)
        firstCard.addSubview(firstSwitch)
        firstCard.addSubview(firstDescLabel)
        
        firstTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalToSuperview().offset(12)
        }

        firstSwitch.snp.makeConstraints { make in
            make.centerY.equalTo(firstTitleLabel)
            make.right.equalToSuperview().offset(-12)
        }

        firstDescLabel.snp.makeConstraints { make in
            make.top.equalTo(firstTitleLabel.snp.bottom).offset(8)
            make.left.equalToSuperview().offset(12)
            make.right.equalTo(firstSwitch.snp.left).offset(-12)
        }

        // 卡片二
        view.addSubview(secondCard)
        secondCard.addSubview(secondTitleLabel)
        secondCard.addSubview(secondSwitch)
        secondCard.addSubview(secondDescLabel)

        secondCard.snp.makeConstraints { make in
            make.top.equalTo(firstCard.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(111)
        }

        secondTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(16)
            make.left.equalToSuperview().offset(12)
            make.right.equalTo(secondSwitch.snp.left).offset(-10)
        }

        secondSwitch.snp.makeConstraints { make in
            make.centerY.equalTo(secondTitleLabel)
            make.right.equalToSuperview().inset(12)
        }

        secondDescLabel.snp.makeConstraints { make in
            make.top.equalTo(secondTitleLabel.snp.bottom).offset(8)
            make.left.equalToSuperview().offset(12)
            make.right.equalTo(secondSwitch.snp.left).offset(-12)
        }
    }

    // MARK: Bind

    private func bind() {
        // 设置 attributed text
        firstDescLabel.attributedText = vm.userExperienceAttributedText
        secondDescLabel.attributedText = vm.jlAIAttributedText

        // 用户体验计划开关
        firstSwitch.rx.isOn
            .skip(1)
            .subscribe(onNext: { [weak self] isOn in
                self?.vm.toggleUserExperience(isOn)
            })
            .disposed(by: disposeBag)

        // JL AI 改进计划开关
        secondSwitch.rx.isOn
            .skip(1)
            .subscribe(onNext: { [weak self] isOn in
                self?.vm.toggleJLAIImprovement(isOn)
            })
            .disposed(by: disposeBag)

        // 链接点击 - 第一张卡片
        let firstDescTap = UITapGestureRecognizer()
        firstDescLabel.isUserInteractionEnabled = true
        firstDescLabel.addGestureRecognizer(firstDescTap)
        firstDescTap.rx.event
            .subscribe(onNext: { [weak self] _ in
                self?.handleFirstLinkTap()
            })
            .disposed(by: disposeBag)

        // 链接点击 - 第二张卡片
        let secondDescTap = UITapGestureRecognizer()
        secondDescLabel.isUserInteractionEnabled = true
        secondDescLabel.addGestureRecognizer(secondDescTap)
        secondDescTap.rx.event
            .subscribe(onNext: { [weak self] _ in
                self?.handleSecondLinkTap()
            })
            .disposed(by: disposeBag)
    }

    // MARK: Actions

    /// 处理用户体验计划链接点击
    private func handleFirstLinkTap() {
        vm.openUserExperiencePlan()
    }

    /// 处理 JL AI 改进计划链接点击
    private func handleSecondLinkTap() {
        vm.openJLAIImprovementPlan()
    }
}
