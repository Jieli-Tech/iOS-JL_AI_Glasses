//
//  TimeHeaderView.swift
//  NewJieliZhiNeng
//
//  Created by EzioChan on 2025/5/26.
//  Copyright © 2025 杰理科技. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

class TimeHeaderView: BaseView {

    // MARK: - 回调

    /// 点击语言区域（原文/译文/交换按钮）触发
    var onLanguageSwitchTapped: (() -> Void)?

    // MARK: - 子视图

    private let timeLab = UILabel()
    private let originalImgv = UIImageView()
    private let originalLab = UILabel()
    private let switchImgv = UIImageView()
    private let translateImgv = UIImageView()
    private let translateLab = UILabel()

    /// 覆盖语言区域的透明按钮
    private let languageTapBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.backgroundColor = .clear
        btn.isUserInteractionEnabled = true
        return btn
    }()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        timeLab.text = "00:00:00"
        timeLab.textColor = .eHex("#000000", alpha: 0.9)
        timeLab.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        timeLab.textAlignment = .center

        originalImgv.image = R.image.translation_icon_phone()
        originalLab.text = "英语"
        originalLab.textColor = .eHex("#000000", alpha: 0.5)
        originalLab.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        originalLab.adjustsFontSizeToFitWidth = true
        originalLab.textAlignment = .center

        switchImgv.image = R.image.arrow_left()

        translateImgv.image = R.image.translation_icon_glasses()
        translateLab.text = "中文"
        translateLab.textColor = .eHex("#000000", alpha: 0.5)
        translateLab.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        translateLab.adjustsFontSizeToFitWidth = true
        translateLab.textAlignment = .center

        addSubview(timeLab)
        addSubview(originalImgv)
        addSubview(originalLab)
        addSubview(switchImgv)
        addSubview(translateImgv)
        addSubview(translateLab)
        addSubview(languageTapBtn)

        timeLab.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(16)
            make.top.equalToSuperview()
        }
        originalImgv.snp.makeConstraints { make in
            make.width.height.equalTo(12)
            make.centerY.equalTo(originalLab.snp.centerY)
            make.right.equalTo(originalLab.snp.left).offset(-2)
        }
        originalLab.snp.makeConstraints { make in
            make.left.equalTo(originalImgv.snp.right).offset(2)
            make.right.equalTo(switchImgv.snp.left).offset(-2)
            make.centerY.equalTo(switchImgv)
            make.width.equalTo(translateLab.snp.width)
        }

        switchImgv.snp.makeConstraints { make in
            make.top.equalTo(timeLab.snp.bottom).offset(2)
            make.width.height.equalTo(16)
            make.centerX.equalToSuperview()
            make.bottom.equalToSuperview().inset(8)
        }
        translateImgv.snp.makeConstraints { make in
            make.left.equalTo(switchImgv.snp.right).offset(2)
            make.right.equalTo(translateLab.snp.left).offset(-2)
            make.centerY.equalTo(switchImgv)
            make.width.height.equalTo(12)
        }
        translateLab.snp.makeConstraints { make in
            make.left.equalTo(translateImgv.snp.right).offset(2)
            make.centerY.equalTo(translateImgv.snp.centerY)
            make.width.equalTo(originalLab.snp.width)
        }

        // 透明按钮覆盖整个语言区域
        languageTapBtn.snp.makeConstraints { make in
            make.left.equalTo(originalImgv.snp.left)
            make.right.equalTo(translateImgv.snp.right)
            make.top.equalTo(switchImgv.snp.top).offset(-4)
            make.bottom.equalTo(switchImgv.snp.bottom).offset(4)
        }

        languageTapBtn.addTarget(self, action: #selector(languageAreaTapped), for: .touchUpInside)
    }

    @objc private func languageAreaTapped() {
        onLanguageSwitchTapped?()
    }

    // MARK: - 公共方法

    func setTime(time: String) {
        timeLab.text = time
    }

    func configText(_ original: String, _ translate: String) {
        originalLab.text = original
        translateLab.text = translate
    }

    func configSwitch(_ swImage: UIImage) {
        switchImgv.image = swImage
    }

    func configImage(_ original: UIImage, _ translate: UIImage) {
        originalImgv.image = original
        translateImgv.image = translate
    }
}
