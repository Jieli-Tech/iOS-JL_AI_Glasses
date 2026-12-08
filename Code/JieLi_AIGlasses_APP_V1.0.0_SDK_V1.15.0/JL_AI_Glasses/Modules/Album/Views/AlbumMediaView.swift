//
//  AlbumMediaView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit

// MARK: - 媒体类型筛选视图
class AlbumFilterView: BaseView {

    // MARK: - 回调
    var onFilterChanged: ((AlbumMediaType) -> Void)?

    // MARK: - 子视图
    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.spacing = 12
        sv.distribution = .fill
        sv.alignment = .center
        return sv
    }()

    private var filterButtons: [UIButton] = []
    private let filterTypes: [AlbumMediaType] = [.all, .image, .video, .favorite]

    // MARK: - 属性
    private var currentFilterType: AlbumMediaType = .all

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }

    private func setupUI() {
        backgroundColor = .clear

        addSubview(stackView)
        stackView.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
        }

        // 创建筛选按钮
        for (index, type) in filterTypes.enumerated() {
            let button = createFilterButton(title: type.displayName, tag: index)
            filterButtons.append(button)
            stackView.addArrangedSubview(button)
        }

        updateButtonStyles()
    }

    private func createFilterButton(title: String, tag: Int) -> UIButton {
        let button = InsetButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        button.tag = tag
        button.addTarget(self, action: #selector(filterButtonTapped(_:)), for: .touchUpInside)

        // 设置内边距
        button.contentInset = UIEdgeInsets(top: 6, left: 16, bottom: 6, right: 16)

        return button
    }

    private func updateButtonStyles() {
        for (index, button) in filterButtons.enumerated() {
            let type = filterTypes[index]
            let isSelected = type == currentFilterType

            button.setTitleColor(
                isSelected ? .white : UIColor.eHex("#000000", alpha: 0.8),
                for: .normal
            )
            button.backgroundColor = isSelected ? UIColor
                .eHex("#3D9AFF") : UIColor
                .eHex("#000000", alpha: 0.05)
            button.layer.cornerRadius = 14
            button.layer.masksToBounds = true
        }
    }

   @objc private func filterButtonTapped(_ sender: UIButton) {
       let selectedType = filterTypes[sender.tag]
       guard selectedType != currentFilterType else { return }

       currentFilterType = selectedType
       updateButtonStyles()
        JLLogManager.logLevel(.DEBUG, content: "[AlbumFilterView] 筛选按钮点击: \(selectedType)")
       onFilterChanged?(selectedType)
   }

    // MARK: - 公共方法
    func setFilterType(_ type: AlbumMediaType) {
        guard type != currentFilterType else { return }
        currentFilterType = type
        updateButtonStyles()
    }
}

// MARK: - 主媒体视图
class AlbumMediaView: BaseView {

    // MARK: - 子视图

    /// 标题标签
    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.album()
        lab.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.9)
        return lab
    }()
    
    /// 选择媒体按钮
    private let selectBtn: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.photo_icon_choose(), for: .normal)
        return btn
    }()
    
    /// 设置按钮
    private let albumSetBtn: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.glasses_icon_settle(), for: .normal)
        return btn
    }()

    /// 设置按钮右侧约束（垂直条避让时动态更新）
    private var albumSetRightConstraint: Constraint?
    /// 最近一次应用的右侧避让宽度
    private var appliedTrailingAvoidance: CGFloat = -1

    /// 筛选视图
    private let filterView: AlbumFilterView = {
        let view = AlbumFilterView()
        return view
    }()

    /// 导入视图
    private let importView: AlbumImportView = {
        let view = AlbumImportView()
        return view
    }()

    /// 收藏视图（网格）
    private let collectView: AlbumCollecctView = {
        let view = AlbumCollecctView()
        return view
    }()

    /// 空视图
    private let emptyView: AlbumNoneView = {
        let view = AlbumNoneView()
        view.isHidden = true
        return view
    }()

    // MARK: - 状态

    /// 当前列表是否为空（含筛选后为空）
    private var isAlbumEmpty = false

    // MARK: - 回调
    var onFilterChanged: ((AlbumMediaType) -> Void)?
    var onSelectFileTapped: (() -> Void)?
    var onShowGuidanceTapped: (() -> Void)?
    var onItemTapped: ((AlbumMediaItem) -> Void)?
    var onEditTapped: (() -> Void)?
    var onSettingsTapped: (() -> Void)?

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
        setupCallbacks()
    }

    private func setupUI() {
        backgroundColor = .clear

        addSubview(titleLab)
        addSubview(selectBtn)
        addSubview(albumSetBtn)
        addSubview(filterView)
        addSubview(importView)
        addSubview(collectView)
        addSubview(emptyView)

        titleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(6)
            make.left.equalToSuperview().inset(16)
        }
        
        selectBtn.snp.makeConstraints { make in
            make.centerY.equalTo(titleLab)
            make.width.height.equalTo(30)
            make.right.equalTo(albumSetBtn.snp.left).offset(-12)
        }
        
        albumSetBtn.snp.makeConstraints { make in
            make.centerY.equalTo(titleLab)
            make.width.height.equalTo(30)
            albumSetRightConstraint = make.right.equalToSuperview().inset(16).constraint
        }

        filterView.snp.makeConstraints { make in
            make.top.equalTo(titleLab.snp.bottom).offset(16)
            make.left.right.equalToSuperview()
            make.height.equalTo(40)
        }

        importView.snp.makeConstraints { make in
            make.top.equalTo(filterView.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(56)
        }

        collectView.snp.makeConstraints { make in
            make.top.equalTo(importView.snp.bottom).offset(16)
            make.left.right.bottom.equalToSuperview()
        }

        emptyView.snp.makeConstraints { make in
            make.top.equalTo(importView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        selectBtn.addTarget(self, action: #selector(selectBtnTapped), for: .touchUpInside)
        albumSetBtn.addTarget(self, action: #selector(settingsBtnTapped), for: .touchUpInside)
    }

    // MARK: - 垂直条避让

    override func layoutSubviews() {
        super.layoutSubviews()
        let avoidance = jl_verticalBarAvoidanceInsets()
        let inset = 16 + avoidance.right
        guard abs(inset - appliedTrailingAvoidance) > 0.5 else { return }
        appliedTrailingAvoidance = inset
        albumSetRightConstraint?.update(inset: inset)
    }

    private func setupCallbacks() {
        filterView.onFilterChanged = { [weak self] type in
            self?.onFilterChanged?(type)
        }

        importView.onShowGuidanceTapped = { [weak self] in
            self?.onShowGuidanceTapped?()
        }

        importView.onSelectFileTapped = { [weak self] in
            self?.onSelectFileTapped?()
        }

        collectView.onItemTapped = { [weak self] item in
            self?.onItemTapped?(item)
        }
    }

    // MARK: - 公共方法

    /// 设置筛选类型
    func setFilterType(_ type: AlbumMediaType) {
        filterView.setFilterType(type)
    }

    /// 设置数据（使用预加载的缩略图数据）
    func setData(_ displaySections: [AlbumMediaDisplaySection]) {
        collectView.setData(displaySections)
    }

    /// 设置空视图显示状态
    func setEmptyViewVisible(_ visible: Bool) {
        isAlbumEmpty = visible
        emptyView.isHidden = !visible
        collectView.isHidden = visible
        refreshEditEntryVisibility()
    }

    /// 设置加载状态
    func setLoading(_ isLoading: Bool) {
        collectView.setLoading(isLoading)
    }

    /// 更新 USB 设备状态
    func updateUSBDevice(_ device: USBDevice?) {
        importView.updateUSBDevice(device)
    }

    /// 更新导入状态
    /// - Parameter state: 导入状态
    func updateImportState(_ state: AlbumImportView.ImportViewState) {
        importView.updateState(state)
    }

    /// 更新导入进度
    /// - Parameters:
    ///   - total: 总文件数
    ///   - current: 当前进度
    func updateImportProgress(total: Int, current: Int) {
        importView.updateProgress(total, current)
    }

    /// 显示导入成功状态
    /// - Parameter count: 成功导入的文件数
    func showImportSuccess(count: Int) {
        importView.updateSuccess(count)
        // 3秒后自动恢复为普通状态
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.importView.updateState(.normal)
        }
    }

    /// 切换编辑模式下的界面元素显隐
    func setEditMode(_ editing: Bool) {
        titleLab.isHidden = editing
        albumSetBtn.isHidden = editing
        filterView.isHidden = editing
        importView.isHidden = editing
        collectView.isEditing = editing
        refreshEditEntryVisibility()
        if editing {
            collectView.snp.remakeConstraints { make in
                make.top.equalToSuperview()
                make.left.right.bottom.equalToSuperview()
            }
        }else{
            collectView.snp.remakeConstraints { make in
                make.top.equalTo(importView.snp.bottom).offset(16)
                make.left.right.bottom.equalToSuperview()
            }
        }
    }

    /// 刷新编辑入口显隐
    ///
    /// 编辑入口仅在「非编辑模式」且「当前列表有内容」时显示：
    /// 空列表进入编辑模式既无可选对象、也没有任何提示，故直接隐藏入口。
    private func refreshEditEntryVisibility() {
        selectBtn.isHidden = collectView.isEditing || isAlbumEmpty
    }

    /// 获取 collectionView 的选中项管理引用
    var editSelectionHandler: AlbumCollecctView {
        return collectView
    }

    // MARK: - Actions

    @objc private func selectBtnTapped() {
        onEditTapped?()
    }

    @objc private func settingsBtnTapped() {
        onSettingsTapped?()
    }
}
