//
//  ScheduleCreateViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RxSwift
import RxCocoa
import RswiftResources
import BRPickerView
import Toast_Swift
import JLLogHelper

/// 新建日程页面
/// 事件名输入 + 提醒设置（开关/时间/重复）+ 保存
/// 当前为 UI 演示：保存的数据仅通过回调写回列表页内存，不做持久化
final class ScheduleCreateViewController: BaseViewController {

    /// 保存成功回调（模拟数据回传列表页内存）
    var onScheduleCreated: ((ScheduleItem) -> Void)?

    // MARK: - 状态

    private var selectedDate = Date()
    private var selectedRepeat: ScheduleRepeat = .hourly

    // MARK: - UI

    /// 事件名卡片
    private let titleCard = UIView()
    private let titleLabel = UILabel()
    private let titleField = UITextField()

    /// 提醒设置卡片
    private let settingCard = UIView()
    private let reminderLabel = UILabel()
    private let reminderSwitch = UISwitch()

    private let timeRow = UIControl()
    private let timeLabel = UILabel()
    private let timeValueLabel = UILabel()
    private let timeArrow = UIImageView()

    private let repeatRow = UIControl()
    private let repeatLabel = UILabel()
    private let repeatValueLabel = UILabel()
    private let repeatArrow = UIImageView()

    /// 保存按钮
    private let saveButton = UIButton(type: .custom)

    // MARK: - 生命周期

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.createSchedule()
        navigationView.bgColor = .eHex("#FFFFFF")

        view.addSubview(titleCard)
        view.addSubview(settingCard)
        view.addSubview(saveButton)
        setupTitleCard()
        setupSettingCard()
        setupSaveButton()
        stepUILayout()
    }

    override func initData() {
        super.initData()
        refreshTimeValue()
        refreshRepeatValue()

        timeRow.addTarget(self, action: #selector(showTimePicker), for: .touchUpInside)
        repeatRow.addTarget(self, action: #selector(showRepeatPicker), for: .touchUpInside)

        // 点击键盘 Done 键收起键盘
        titleField.delegate = self
        titleField.returnKeyType = .done

        // 点击空白处收起键盘
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)

        saveButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.handleSave()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 键盘收起

    /// 点击页面空白处收起键盘
    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    // MARK: - UI 构建

    private func setupTitleCard() {
        titleCard.backgroundColor = .eHex("#FFFFFF")
        titleCard.layer.cornerRadius = 8
        titleCard.layer.masksToBounds = true

        titleLabel.text = R.string.localizable.eventName()
        titleLabel.textColor = .eHex("#242424")
        titleLabel.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)

        titleField.placeholder = R.string.localizable.enterEventName()
        titleField.textColor = .eHex("#242424")
        titleField.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        titleField.textAlignment = .right

        titleCard.addSubview(titleLabel)
        titleCard.addSubview(titleField)

        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.centerY.equalToSuperview()
        }
        titleField.snp.makeConstraints { make in
            make.left.equalTo(titleLabel.snp.right).offset(8)
            make.right.equalToSuperview().inset(16)
            make.top.bottom.equalToSuperview()
        }
    }

    private func setupSettingCard() {
        settingCard.backgroundColor = .eHex("#FFFFFF")
        settingCard.layer.cornerRadius = 8
        settingCard.layer.masksToBounds = true

        reminderLabel.text = R.string.localizable.reminderSetting()
        reminderLabel.textColor = .eHex("#242424")
        reminderLabel.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)

        reminderSwitch.onTintColor = .eHex("#3D9AFF")
        reminderSwitch.isOn = true

        timeLabel.text = R.string.localizable.time()
        timeValueLabel.textColor = .eHex("#000000", alpha: 0.6)
        timeValueLabel.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        timeArrow.image = R.image.icon_next()
        timeArrow.contentMode = .scaleAspectFit

        repeatLabel.text = R.string.localizable.`repeat`()
        repeatValueLabel.textColor = .eHex("#000000", alpha: 0.6)
        repeatValueLabel.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        repeatArrow.image = R.image.icon_next()
        repeatArrow.contentMode = .scaleAspectFit

        settingCard.addSubview(reminderLabel)
        settingCard.addSubview(reminderSwitch)
        settingCard.addSubview(timeRow)
        settingCard.addSubview(repeatRow)

        reminderLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.equalToSuperview().inset(18)
        }
        reminderSwitch.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.centerY.equalTo(reminderLabel)
        }
        setupRow(timeRow, label: timeLabel, value: timeValueLabel, arrow: timeArrow)
        setupRow(repeatRow, label: repeatLabel, value: repeatValueLabel, arrow: repeatArrow)
        timeRow.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(reminderLabel.snp.bottom).offset(34)
        }
        repeatRow.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(timeRow.snp.bottom).offset(35)
            make.bottom.equalToSuperview().inset(17)
        }
    }

    /// 构建设置卡片中的一行（左标签 + 右值 + 右箭头）
    private func setupRow(_ row: UIControl, label: UILabel, value: UILabel, arrow: UIImageView) {
        label.textColor = .eHex("#242424")
        label.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        row.addSubview(label)
        row.addSubview(arrow)
        row.addSubview(value)
        label.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.bottom.equalToSuperview()
        }
        arrow.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
            make.size.equalTo(CGSize(width: 16, height: 16))
        }
        value.snp.makeConstraints { make in
            make.right.equalTo(arrow.snp.left).offset(-8)
            make.top.bottom.equalToSuperview()
        }
    }

    private func setupSaveButton() {
        saveButton.backgroundColor = .eHex("#3D9AFF")
        saveButton.layer.cornerRadius = 24
        saveButton.layer.masksToBounds = true
        saveButton.setTitle(R.string.localizable.save(), for: .normal)
        saveButton.setTitleColor(.eHex("#FFFFFF"), for: .normal)
        saveButton.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
    }

    private func stepUILayout() {
        titleCard.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(12)
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.height.equalTo(56)
        }
        settingCard.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(12)
            make.top.equalTo(titleCard.snp.bottom).offset(12)
        }
        saveButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.left.right.equalToSuperview().inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).inset(16)
            make.height.equalTo(46)
        }
    }

    // MARK: - 值刷新

    private func refreshTimeValue() {
        timeValueLabel.text = DateFormatter.scheduleShortTime.string(from: selectedDate)
    }

    private func refreshRepeatValue() {
        repeatValueLabel.text = selectedRepeat.title
    }

    // MARK: - 弹窗

    /// 时间选择弹窗（年月日时分）
    @objc private func showTimePicker() {
        view.endEditing(true)
        let picker = BRDatePickerView(pickerMode: .YMDHM)
        let style = BRPickerStyle()
        style.maskColor = UIColor.eHex("#000000", alpha: 0.3)
        style.alertViewColor = .white
        style.topCornerRadius = 16
        style.titleBarColor = .white
        style.hiddenTitleLine = true
        style.pickerColor = .white
        style.separatorColor = UIColor.eHex("#E6E6E6")
        style.separatorHeight = 0.5
        style.cancelBtnTitle = R.string.localizable.cancel()
        style.cancelTextColor = UIColor.eHex("#165DFF")
        style.cancelTextFont = .systemFont(ofSize: 15)
        style.doneBtnTitle = R.string.localizable.confirm()
        style.doneTextColor = UIColor.eHex("#165DFF")
        style.doneTextFont = .systemFont(ofSize: 15)
        picker.pickerStyle = style
        picker.selectDate = selectedDate
        picker.resultBlock = { [weak self] date, _ in
            guard let self = self, let date = date else { return }
            self.selectedDate = date
            self.refreshTimeValue()
        }
        picker.show()
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleCreate] 弹出时间选择器")
    }

    /// 重复选择弹窗（不重复/每小时/每天/每周/每月）
    @objc private func showRepeatPicker() {
        view.endEditing(true)
        let options = ScheduleRepeat.allCases.map { $0.title }
        let picker = BRTextPickerView(pickerMode: .componentSingle)
        picker.pickerStyle = makeListPickerStyle()
        picker.title = nil
        picker.dataSourceArr = options
        picker.selectIndex = selectedRepeat.rawValue
        picker.singleResultBlock = { [weak self] _, index in
            guard let self = self else { return }
            self.selectedRepeat = ScheduleRepeat(rawValue: index) ?? .none
            self.refreshRepeatValue()
        }
        picker.show()
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleCreate] 弹出重复选择器")
    }

    /// 列表式选择弹窗样式（与设计稿 Cycle_Select 一致：白底、顶部圆角、蓝取消/确定）
    private func makeListPickerStyle() -> BRPickerStyle {
        let style = BRPickerStyle()
        style.maskColor = UIColor.eHex("#000000", alpha: 0.3)
        style.alertViewColor = .white
        style.topCornerRadius = 16
        style.titleBarColor = .white
        style.hiddenTitleLine = true
        style.pickerColor = .white
        style.cancelBtnTitle = R.string.localizable.cancel()
        style.cancelTextColor = UIColor.eHex("#165DFF")
        style.cancelTextFont = .systemFont(ofSize: 15)
        style.doneBtnTitle = R.string.localizable.confirm()
        style.doneTextColor = UIColor.eHex("#165DFF")
        style.doneTextFont = .systemFont(ofSize: 15)
        return style
    }

    // MARK: - 保存

    /// 保存（模拟）：标题为空提示，否则回传列表页内存并返回
    private func handleSave() {
        view.endEditing(true)
        let name = (titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            view.makeToast(R.string.localizable.enterEventName(), position: .center)
            return
        }
        let item = ScheduleItem(id: UUID().uuidString, title: name, timestamp: selectedDate)
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleCreate] 保存日程(内存模拟): \(name)")
        onScheduleCreated?(item)
        navigationController?.popViewController(animated: true)
    }
}

// MARK: - UITextFieldDelegate

extension ScheduleCreateViewController: UITextFieldDelegate {

    /// 点击键盘 Done 键收起键盘
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
