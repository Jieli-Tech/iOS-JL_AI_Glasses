//
//  BirthdayPickerView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import BRPickerView
import RswiftResources

final class BirthdayPickerView {

    // MARK: Properties

    let picker: BRDatePickerView

    // MARK: Init

    /// - Parameters:
    ///   - minYear: 最小年份
    ///   - maxYear: 最大年份，nil 时为当前年
    ///   - onSelect: 用户点击"确定"回调
    init(minYear: Int = 1940, maxYear: Int? = nil, onSelect: @escaping (Date) -> Void) {
        let calendar = Calendar.current
        let maxY = maxYear ?? calendar.component(.year, from: Date())

        picker = BRDatePickerView(pickerMode: .YMD)

        // 样式
        let style = BRPickerStyle()
        style.maskColor = UIColor.eHex("#000000", alpha: 0.3)
        style.alertViewColor = .white
        style.topCornerRadius = 16
        style.titleBarColor = .white
        style.hiddenTitleLine = true
        style.pickerColor = .white
        style.separatorColor = UIColor.eHex("#E6E6E6")
        style.separatorHeight = 0.5

        // 取消按钮
        style.cancelBtnTitle = R.string.localizable.cancel()
        style.cancelTextColor = UIColor.eHex("#165DFF")
        style.cancelTextFont = .systemFont(ofSize: 15)

        // 确定按钮
        style.doneBtnTitle = R.string.localizable.confirm()
        style.doneTextColor = UIColor.eHex("#165DFF")
        style.doneTextFont = .systemFont(ofSize: 15)

        // 标题
        style.titleTextColor = UIColor.eHex("#000000")
        style.titleTextFont = .systemFont(ofSize: 14)

        picker.pickerStyle = style
        picker.title = R.string.localizable.selectYourBirthday()

        // 日期单位
        picker.customUnit = [
            "year": R.string.localizable.year(),
            "month": R.string.localizable.month(),
            "day": R.string.localizable.day()
        ]

        // 日期范围
        var minComp = DateComponents(); minComp.year = minYear; minComp.month = 1; minComp.day = 1
        picker.minDate = calendar.date(from: minComp)

        var maxComp = DateComponents(); maxComp.year = maxY; maxComp.month = 12; maxComp.day = 31
        picker.maxDate = calendar.date(from: maxComp)

        // 默认选中
        picker.selectDate = Date()

        // 回调
        picker.resultBlock = { selectDate, _ in
            if let date = selectDate { onSelect(date) }
        }
    }

    // MARK: Show

    func show() {
        picker.show()
    }
}
