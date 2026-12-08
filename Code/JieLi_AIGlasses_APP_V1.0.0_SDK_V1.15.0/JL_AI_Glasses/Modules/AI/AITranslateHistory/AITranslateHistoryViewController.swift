//
//  AITranslateHistoryViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa
import RxRelay
import Toast_Swift
import JLLogHelper

/// AI 翻译历史记录总览页（支持编辑/删除）
final class AITranslateHistoryViewController: BaseViewController {

    private let vm = AITranslateHistoryViewModel()
    private let tabBar = AITranslateHistoryTabBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLab = UILabel()
    private let emptyImageView = UIImageView()
    private let editBar = AITranslateHistoryEditBar()

    private var items: [AITranslateHistoryItem] = []
    private var isEditMode = false
    private var selectedIDs = Set<String>()

    // MARK: - 生命周期

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.aiTranslate()

        // 左按钮统一接管：非编辑态返回，编辑态取消
        navigationView.leftBtn.removeTarget(nil, action: nil, for: .allEvents)
        navigationView.leftBtn.addTarget(self, action: #selector(leftButtonTapped), for: .touchUpInside)

        // 右按钮：非编辑态为编辑入口图标，编辑态为全选/全不选
        navigationView.rightBtn.isHidden = false
        navigationView.rightBtn.addTarget(self, action: #selector(rightButtonTapped), for: .touchUpInside)
        refreshNavigationRightButton()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = .eHex("#F5F9FC")

        tableView.register(AITranslateHistoryCell.self, forCellReuseIdentifier: "AITranslateHistoryCell")
        tableView.separatorStyle = .none
        tableView.backgroundColor = .clear
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 80
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.delegate = self
        tableView.dataSource = self
        tableView.allowsSelection = true

        emptyLab.text = R.string.localizable.noTranslationRecords()
        emptyLab.textColor = UIColor.eHex("#000000", alpha: 0.4)
        emptyLab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        emptyLab.textAlignment = .center
        emptyLab.isHidden = true

        emptyImageView.image = R.image.photo_img_box()
        emptyImageView.contentMode = .scaleAspectFit
        emptyImageView.isHidden = true

        editBar.isHidden = true
        editBar.deleteTapped
            .subscribe(onNext: { [weak self] in
                self?.handleDelete()
            })
            .disposed(by: disposeBag)

        view.addSubview(tabBar)
        view.addSubview(tableView)
        view.addSubview(emptyLab)
        view.addSubview(emptyImageView)
        view.addSubview(editBar)

        tabBar.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(24)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(32)
        }

        tableView.snp.makeConstraints { make in
            make.top.equalTo(tabBar.snp.bottom).offset(14)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }

        emptyImageView.snp.makeConstraints { make in
            make.centerX.equalTo(tableView)
            make.centerY.equalTo(tableView).offset(-60)
            make.width.height.equalTo(178)
        }

        emptyLab.snp.makeConstraints { make in
            make.top.equalTo(emptyImageView.snp.bottom).offset(-16)
            make.centerX.equalTo(tableView)
        }

        editBar.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
            make.height.equalTo(56)
        }

        bindViewModel()
    }

    // MARK: - 绑定

    private func bindViewModel() {
        let input = AITranslateHistoryViewModel.Input(
            viewDidLoad: Observable.just(()),
            selectTab: tabBar.selectedTab.asObservable()
        )
        let output = vm.transform(input: input)

        output.items
            .drive(onNext: { [weak self] items in
                self?.items = items
                self?.tableView.reloadData()
            })
            .disposed(by: disposeBag)

        output.isEmpty
            .drive(onNext: { [weak self] isEmpty in
                self?.emptyLab.isHidden = !isEmpty
                self?.emptyImageView.isHidden = !isEmpty
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 导航按钮

    @objc private func leftButtonTapped() {
        if isEditMode {
            exitEditMode()
        } else {
            navigationController?.popViewController(animated: true)
        }
    }

    @objc private func rightButtonTapped() {
        if isEditMode {
            toggleSelectAll()
        } else {
            enterEditMode(selectedId: nil)
        }
    }

    // MARK: - 编辑模式

    private func enterEditMode(selectedId: String?) {
        isEditMode = true
        selectedIDs.removeAll()
        if let selectedId = selectedId {
            selectedIDs.insert(selectedId)
        }

        navigationController?.interactivePopGestureRecognizer?.isEnabled = false

        navigationView.leftBtn.setImage(nil, for: .normal)
        navigationView.leftBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        navigationView.leftBtn.setTitleColor(UIColor.eHex("#242424"), for: .normal)

        editBar.isHidden = false
        tableView.allowsSelection = true
        tableView.contentInset.bottom = 56
        tableView.scrollIndicatorInsets.bottom = 56

        refreshNavigationRightButton()
        updateEditBarState()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIHistory] 进入编辑模式")
    }

    private func exitEditMode() {
        isEditMode = false
        selectedIDs.removeAll()

        navigationController?.interactivePopGestureRecognizer?.isEnabled = true

        navigationView.leftBtn.setTitle(nil, for: .normal)
        navigationView.leftBtn.setImage(R.image.nav_icon_back(), for: .normal)

        editBar.isHidden = true
        tableView.allowsSelection = true
        tableView.contentInset.bottom = 0
        tableView.scrollIndicatorInsets.bottom = 0

        refreshNavigationRightButton()
        updateEditBarState()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIHistory] 退出编辑模式")
    }

    private func refreshNavigationRightButton() {
        if isEditMode {
            navigationView.rightBtn.setImage(nil, for: .normal)
            let allSelected = !items.isEmpty && selectedIDs.count == items.count
            navigationView.rightBtn.setTitle(allSelected ? R.string.localizable.selectNone() : R.string.localizable.selectAll(), for: .normal)
            navigationView.rightBtn.setTitleColor(UIColor.eHex("#242424"), for: .normal)
        } else {
            navigationView.rightBtn.setTitle(nil, for: .normal)
            navigationView.rightBtn.setImage(R.image.photo_icon_choose(), for: .normal)
        }
    }

    private func updateEditBarState() {
        editBar.setEnabled(!selectedIDs.isEmpty)
    }

    private func toggleSelectAll() {
        let allSelected = !items.isEmpty && selectedIDs.count == items.count
        if allSelected {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(items.map { $0.sessionId })
        }
        refreshNavigationRightButton()
        updateEditBarState()
        tableView.reloadData()
    }

    // MARK: - 删除

    private func handleDelete() {
        guard !selectedIDs.isEmpty else {
            view.makeToast(R.string.localizable.noItemsSelected(), position: .center)
            return
        }

        let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.confirm(), style: .destructive, handler: { [weak self] _ in
            self?.performDelete()
        }))
        present(alert, animated: true)
    }

    private func performDelete() {
        let selectedItems = items.filter { selectedIDs.contains($0.sessionId) }
        let faceIDs = selectedItems.filter { $0.type == .faceToFace }.map { $0.sessionId }
        let simultaneousIDs = selectedItems.filter { $0.type == .simultaneous }.map { $0.sessionId }

        FaceToFaceDataManager.shared.deleteSessions(faceIDs)
        TranslationDataManager.shared.deleteSessions(simultaneousIDs)

        JLLogManager.logLevel(.DEBUG, content: "[AIHistory] 删除面对面 \(faceIDs.count) 条、同传 \(simultaneousIDs.count) 条")
        selectedIDs.removeAll()
        vm.reload()
        exitEditMode()
    }
}

// MARK: - UITableViewDataSource / Delegate

extension AITranslateHistoryViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AITranslateHistoryCell", for: indexPath) as? AITranslateHistoryCell else {
            return UITableViewCell()
        }
        let item = items[indexPath.row]
        cell.configure(with: item, isEditing: isEditMode, isSelected: selectedIDs.contains(item.sessionId))
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let item = items[indexPath.row]

        // 普通模式：按类型进入对应播放详情页
        if !isEditMode {
            if item.type == .simultaneous {
                let playbackVC = SimultaneousPlaybackViewController()
                playbackVC.sessionId = item.sessionId
                playbackVC.hidesBottomBarWhenPushed = true
                navigationController?.pushViewController(playbackVC, animated: true)
            } else if item.type == .faceToFace {
                let playbackVC = FaceToFacePlaybackViewController()
                playbackVC.sessionId = item.sessionId
                playbackVC.hidesBottomBarWhenPushed = true
                navigationController?.pushViewController(playbackVC, animated: true)
            }
            return
        }

        // 编辑模式：切换选中状态
        if selectedIDs.contains(item.sessionId) {
            selectedIDs.remove(item.sessionId)
        } else {
            selectedIDs.insert(item.sessionId)
        }
        refreshNavigationRightButton()
        updateEditBarState()
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}
