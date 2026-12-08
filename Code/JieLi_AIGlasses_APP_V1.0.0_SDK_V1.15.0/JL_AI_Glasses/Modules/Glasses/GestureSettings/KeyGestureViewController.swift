//
//  KeyGestureViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa
import JLLogHelper

/// 按键手势页
final class KeyGestureViewController: BaseViewController {

    private let vm = KeyGestureViewModel()

    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let glassesImgv = UIImageView()
    private let expandedTitleLab = UILabel()
    private let expandedTipLab = UILabel()
    private let shortPressRow = KeyGestureRow()
    private let longPressRow = KeyGestureRow()
    private let foldedTitleLab = UILabel()
    private let foldLongPressRow = KeyGestureRow()
    private let foldResetRow = KeyGestureRow()

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.buttonGesture()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#F4F8FB")

        scrollView.showsVerticalScrollIndicator = false
        view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        scrollView.addSubview(contentView)
        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(scrollView.snp.width)
        }

        glassesImgv.image = R.image.img_glasses_button()
        glassesImgv.contentMode = .scaleAspectFit

        expandedTitleLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        expandedTitleLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        expandedTitleLab.text = R.string.localizable.templeUnfolded()

        expandedTipLab.font = UIFont.systemFont(ofSize: 11)
        expandedTipLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        expandedTipLab.text = R.string.localizable.videoRecordingNotSupportedDuringCalls()

        foldedTitleLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        foldedTitleLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        foldedTitleLab.text = R.string.localizable.templeFolded()

        shortPressRow.configure(title: R.string.localizable.shortPress(), value: vm.shortPressAction.value, showsArrow: true)
        longPressRow.configure(title: R.string.localizable.longPress1s(), value: vm.longPressAction.value, showsArrow: true)
        foldLongPressRow.configure(title: R.string.localizable.longPress8s(), value: vm.foldLongPressAction.value, showsArrow: false)
        foldResetRow.configure(title: R.string.localizable.press5TimesThenLongPress3s(), value: vm.foldResetAction.value, showsArrow: false)

        contentView.addSubview(glassesImgv)
        contentView.addSubview(expandedTitleLab)
        contentView.addSubview(expandedTipLab)
        contentView.addSubview(shortPressRow)
        contentView.addSubview(longPressRow)
        contentView.addSubview(foldedTitleLab)
        contentView.addSubview(foldLongPressRow)
        contentView.addSubview(foldResetRow)

        glassesImgv.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.height.equalTo(180)
            make.left.right.equalToSuperview().inset(12)
        }

        expandedTitleLab.snp.makeConstraints { make in
            make.top.equalTo(glassesImgv.snp.bottom).offset(20)
            make.left.equalToSuperview().offset(24)
        }

        expandedTipLab.snp.makeConstraints { make in
            make.centerY.equalTo(expandedTitleLab)
            make.left.equalTo(expandedTitleLab.snp.right).offset(8)
        }

        shortPressRow.snp.makeConstraints { make in
            make.top.equalTo(expandedTitleLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
        }

        longPressRow.snp.makeConstraints { make in
            make.top.equalTo(shortPressRow.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
        }

        foldedTitleLab.snp.makeConstraints { make in
            make.top.equalTo(longPressRow.snp.bottom).offset(20)
            make.left.equalToSuperview().offset(24)
        }

        foldLongPressRow.snp.makeConstraints { make in
            make.top.equalTo(foldedTitleLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
        }

        foldResetRow.snp.makeConstraints { make in
            make.top.equalTo(foldLongPressRow.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(56)
            make.bottom.equalToSuperview().offset(-20)
        }

        bindViewModel()
        
        navigationView.leftBtn.rx.tap.subscribe(onNext: { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }).disposed(by: disposeBag)
    }
    

    private func bindViewModel() {
        vm.shortPressAction
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] value in
                self?.shortPressRow.updateValue(value)
            })
            .disposed(by: disposeBag)

        vm.longPressAction
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] value in
                self?.longPressRow.updateValue(value)
            })
            .disposed(by: disposeBag)

        vm.foldLongPressAction
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] value in
                self?.foldLongPressRow.updateValue(value)
            })
            .disposed(by: disposeBag)

        vm.foldResetAction
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] value in
                self?.foldResetRow.updateValue(value)
            })
            .disposed(by: disposeBag)
    }
}

/// 按键手势行（标题 + 功能值 + 可选箭头）
private final class KeyGestureRow: BaseView {

    private let titleLab = UILabel()
    private let valueLab = UILabel()
    private let arrowImgv = UIImageView()

    override func initUI() {
        super.initUI()
        backgroundColor = .white
        layer.cornerRadius = 8
        layer.masksToBounds = true

        titleLab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        titleLab.textColor = UIColor.eHex("#242424")

        valueLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        valueLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        valueLab.textAlignment = .right

        arrowImgv.image = R.image.icon_next()
        arrowImgv.contentMode = .scaleAspectFit

        addSubview(titleLab)
        addSubview(valueLab)
        addSubview(arrowImgv)

        titleLab.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
        }

        valueLab.snp.makeConstraints { make in
            make.right.equalTo(arrowImgv.snp.left).offset(-6)
            make.centerY.equalToSuperview()
        }

        arrowImgv.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-12)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }
    }

    func configure(title: String, value: String, showsArrow: Bool) {
        titleLab.text = title
        valueLab.text = value
        arrowImgv.isHidden = !showsArrow
        if showsArrow {
            arrowImgv.snp.remakeConstraints { make in
                make.right.equalToSuperview().offset(-12)
                make.centerY.equalToSuperview()
                make.width.height.equalTo(16)
            }
        }else{
            arrowImgv.snp.remakeConstraints { make in
                make.right.equalToSuperview().offset(-8)
                make.centerY.equalToSuperview()
                make.width.height.equalTo(0)
            }
        }
    }

    func updateValue(_ value: String) {
        valueLab.text = value
    }
}
