//
//  TrackpadGesturesViewController.swift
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

/// 触控板手势页
final class TrackpadGesturesViewController: BaseViewController {

    private let vm = TrackpadGesturesViewModel()

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let stackView = UIStackView()

    private let mediaTabLab = UILabel()
    private let callTabLab = UILabel()
    private let underlineView = UIView()

    private let glassesImgv = UIImageView()

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.touchpadGesture()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#F4F8FB")

        // Tab 栏
        mediaTabLab.text = R.string.localizable.mediaControl()
        mediaTabLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        mediaTabLab.textAlignment = .center
        mediaTabLab.isUserInteractionEnabled = true
        mediaTabLab.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(mediaTabTapped)))

        callTabLab.text = R.string.localizable.callControl()
        callTabLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        callTabLab.textAlignment = .center
        callTabLab.isUserInteractionEnabled = true
        callTabLab.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(callTabTapped)))

        underlineView.backgroundColor = UIColor.eHex("#3D9AFF")
        underlineView.layer.cornerRadius = 1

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

        glassesImgv.image = R.image.img_glasses_touch()
        glassesImgv.contentMode = .scaleAspectFit

        stackView.axis = .vertical
        stackView.spacing = 10
        stackView.alignment = .fill
        stackView.distribution = .fill

        contentView.addSubview(mediaTabLab)
        contentView.addSubview(callTabLab)
        contentView.addSubview(underlineView)
        contentView.addSubview(glassesImgv)
        contentView.addSubview(stackView)

        mediaTabLab.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(16)
            make.left.equalToSuperview().offset(60)
        }
        callTabLab.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(16)
            make.right.equalToSuperview().offset(-60)
        }
        underlineView.snp.makeConstraints { make in
            make.top.equalTo(mediaTabLab.snp.bottom).offset(4)
            make.centerX.equalTo(mediaTabLab)
            make.width.equalTo(30)
            make.height.equalTo(2)
        }

        // 图片位置参考 KeyGestureViewController
        glassesImgv.snp.makeConstraints { make in
            make.top.equalTo(underlineView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.height.equalTo(180)
        }

        stackView.snp.makeConstraints { make in
            make.top.equalTo(glassesImgv.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().offset(-20)
        }

        bindViewModel()
    }

    private func bindViewModel() {
        Observable.combineLatest(vm.selectedTab, vm.mediaRows, vm.callRows)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] tab, mediaRows, callRows in
                guard let self = self else { return }
                self.updateTabStyle(tab)
                self.rebuildRows(tab == .media ? mediaRows : callRows)
            })
            .disposed(by: disposeBag)
    }

    @objc private func mediaTabTapped() {
        vm.selectedTab.accept(.media)
    }

    @objc private func callTabTapped() {
        vm.selectedTab.accept(.call)
    }

    private func updateTabStyle(_ tab: TrackpadGestureTab) {
        mediaTabLab.textColor = tab == .media ? UIColor.eHex("#3D9AFF") : UIColor.eHex("#000000", alpha: 0.5)
        callTabLab.textColor = tab == .call ? UIColor.eHex("#3D9AFF") : UIColor.eHex("#000000", alpha: 0.5)
        underlineView.snp.remakeConstraints { make in
            make.top.equalTo(mediaTabLab.snp.bottom).offset(4)
            make.centerX.equalTo(tab == .media ? mediaTabLab : callTabLab)
            make.width.equalTo(30)
            make.height.equalTo(2)
        }
    }

    private func rebuildRows(_ rows: [TrackpadGestureRow]) {
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for row in rows {
            switch row.kind {
            case .header(let text):
                let lab = UILabel()
                lab.text = text
                lab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
                lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
                stackView.addArrangedSubview(lab)
            case .note(let text):
                let lab = UILabel()
                lab.text = text
                lab.numberOfLines = 0
                lab.font = UIFont.systemFont(ofSize: 11)
                lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
                stackView.addArrangedSubview(lab)
            case .item(let title, let value, let showsArrow):
                let itemView = TrackpadGestureItemView()
                itemView.configure(title: title, value: value, showsArrow: showsArrow)
                stackView.addArrangedSubview(itemView)
                itemView.snp.makeConstraints { make in
                    make.height.equalTo(56)
                }
            }
        }
    }
}

/// 触控板手势条目行
private final class TrackpadGestureItemView: BaseView {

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
    }
}
