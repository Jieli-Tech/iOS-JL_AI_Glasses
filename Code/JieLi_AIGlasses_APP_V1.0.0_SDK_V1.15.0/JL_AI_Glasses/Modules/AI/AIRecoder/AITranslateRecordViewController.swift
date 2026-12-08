//
//  AITranslateRecordViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import RxCocoa
import RxSwift
import SnapKit
import SVProgressHUD
import Toast_Swift
import UIKit

/// AI 录音记录页面（支持编辑/删除）
final class AITranslateRecordViewController: BaseViewController {

    private let vm = AITranslateRecordViewModel()

    // MARK: - UI

    private let segmentBar = SegmentTabBar()
    private let tableView: UITableView = {
        let tv = UITableView()
        tv.register(AIRecordCell.self, forCellReuseIdentifier: "AIRecordCell")
        tv.separatorStyle = .none
        tv.backgroundColor = .clear
        tv.rowHeight = 92
        tv.showsVerticalScrollIndicator = false
        return tv
    }()
    private let refreshControl: UIRefreshControl = {
        let control = UIRefreshControl()
        control.tintColor = UIColor.eHex("#8E8E93")
        return control
    }()
    private let emptyContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        // 空态视图铺满内容区，禁止拦截传输横幅等上层控件的点击
        v.isUserInteractionEnabled = false
        return v
    }()
    private let emptyImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.photo_img_box()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()
    private let emptyLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.noRecordingsYet()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 16) ?? .systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()
    private let editBar = AIRecordEditBar()
    private let transferStatusView = AIRecordTransferStatusView()
    private var waitingView: AIRecordWaitingView?

    private var transferHeightConstraint: Constraint?
    private var tableViewTopToSegmentConstraint: Constraint?
    private var tableViewTopToTransferConstraint: Constraint?

    // MARK: - 状态

    private var items: [AITranslateRecordItem] = []
    private var isEditMode = false
    private var selectedIDs = Set<String>()
    /// 首次进入页面只同步一次；从详情页返回不再重复检查设备新文件
    private var hasStartedInitialSync = false

    // MARK: - Lifecycle

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.aiRecording()

        navigationView.leftBtn.removeTarget(nil, action: nil, for: .allEvents)
        navigationView.leftBtn.addTarget(self, action: #selector(leftButtonTapped), for: .touchUpInside)

        navigationView.rightBtn.isHidden = false
        navigationView.rightBtn.addTarget(self, action: #selector(rightButtonTapped), for: .touchUpInside)
        refreshRightButton()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#F5F9FC")

        setupTabBar()
        setupTransferStatusView()
        setupEmptyView()
        setupTableView()
        setupEditBar()
        setupConstraints()
        setupBindings()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasStartedInitialSync else { return }
        hasStartedInitialSync = true
        vm.startDeviceSync()
    }

    // MARK: - UI Setup

    private func setupTabBar() {
        view.addSubview(segmentBar)
        segmentBar.setTitles(AITranslateRecordType.allCases.map { $0.title })
    }

    private func setupTransferStatusView() {
        transferStatusView.configure(with: .none)
        transferStatusView.isHidden = true
        view.addSubview(transferStatusView)

        transferStatusView.retryTapped = { [weak self] in
            self?.vm.startDeviceSync()
        }
        transferStatusView.selectFileTapped = { [weak self] in
            self?.vm.downloadPendingFiles()
        }
    }

    private func setupEmptyView() {
        view.addSubview(emptyContainer)
        emptyContainer.addSubview(emptyImageView)
        emptyContainer.addSubview(emptyLabel)
    }

    private func setupTableView() {
        view.addSubview(tableView)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.allowsSelection = true
        tableView.refreshControl = refreshControl
        refreshControl.addTarget(self, action: #selector(handlePullToRefresh), for: .valueChanged)
    }

    @objc private func handlePullToRefresh() {
        vm.startDeviceSync()
        // 同步过程由 HUD / 状态栏反馈，下拉动画立即结束避免叠层
        DispatchQueue.main.async { [weak self] in
            self?.refreshControl.endRefreshing()
        }
    }

    private func setupEditBar() {
        view.addSubview(editBar)
        editBar.isHidden = true
        editBar.deleteTapped
            .subscribe(onNext: { [weak self] in
                self?.handleDelete()
            })
            .disposed(by: disposeBag)
    }

    private func setupConstraints() {
        segmentBar.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.equalToSuperview().offset(16)
            make.height.equalTo(32)
        }

        transferStatusView.snp.makeConstraints { make in
            make.top.equalTo(segmentBar.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(10)
            transferHeightConstraint = make.height.equalTo(0).constraint
        }

        emptyContainer.snp.makeConstraints { make in
            make.top.equalTo(segmentBar.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        emptyImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-60)
            make.width.height.equalTo(178)
        }

        emptyLabel.snp.makeConstraints { make in
            make.top.equalTo(emptyImageView.snp.bottom).offset(-16)
            make.centerX.equalToSuperview()
        }

        tableView.snp.makeConstraints { make in
            tableViewTopToSegmentConstraint = make.top.equalTo(segmentBar.snp.bottom).offset(14).constraint
            tableViewTopToTransferConstraint = make.top.equalTo(transferStatusView.snp.bottom).offset(14).constraint
            tableViewTopToTransferConstraint?.deactivate()
            make.left.right.equalToSuperview().inset(12)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }

        editBar.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
            make.height.equalTo(56)
        }
    }

    // MARK: - Bindings

    private func setupBindings() {
        vm.filteredRecords
            .drive(onNext: { [weak self] items in
                self?.items = items
                self?.tableView.reloadData()
            })
            .disposed(by: disposeBag)

        vm.filteredRecords
            .map { $0.isEmpty }
            .drive(tableView.rx.isHidden)
            .disposed(by: disposeBag)

        vm.filteredRecords
            .map { !$0.isEmpty }
            .drive(emptyContainer.rx.isHidden)
            .disposed(by: disposeBag)

        vm.transcribingItemId
            .distinctUntilChanged()
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] _ in
                self?.tableView.reloadData()
            })
            .disposed(by: disposeBag)

        vm.transferState
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] state in
                self?.applyTransferState(state)
            })
            .disposed(by: disposeBag)

        vm.transcribeState
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] state in
                self?.handleTranscribeState(state)
            })
            .disposed(by: disposeBag)

        vm.isBrowsingFiles
            .observe(on: MainScheduler.asyncInstance)
            .distinctUntilChanged()
            .subscribe(onNext: { browsing in
                if browsing {
                    // 透明遮罩：浏览期间拦截页面操作，避免重复触发同步
                    SVProgressHUD.setDefaultMaskType(.clear)
                    SVProgressHUD.show()
                } else {
                    SVProgressHUD.dismiss()
                    SVProgressHUD.setDefaultMaskType(.none)
                }
            })
            .disposed(by: disposeBag)

        segmentBar.selectedIndex
            .distinctUntilChanged()
            .observe(on: MainScheduler.asyncInstance)
            .map { AITranslateRecordType(rawValue: $0) ?? .all }
            .distinctUntilChanged()
            .bind(to: vm.selectedType)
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
            enterEditMode()
        }
    }

    private func refreshRightButton() {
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

    private func showConvertTranslate(for item: AITranslateRecordItem) {
        guard !vm.isTranscriptionBusy else {
            view.makeToast(R.string.localizable.transcribingPleaseWaitForTheCurrentTaskToFinish())
            return
        }
        let convertView = ConvertTranslateView()
        convertView.onSubmit = { [weak self] config in
            self?.handleConvertTranslateSubmit(item: item, config: config)
        }
        convertView.show()
    }

    private func handleConvertTranslateSubmit(item: AITranslateRecordItem, config: ConvertTranslateConfig) {
        JLLogManager.logLevel(.DEBUG, content: "[AIRecord] 提交转写，item=\(item.title)，audioLanguage=\(config.audioLanguage.title)，translateEnabled=\(config.translateEnabled)，targetLanguage=\(config.targetLanguage.title)")
        showWaitingView()
        vm.startTranscribe(item: item, config: config)
    }

    private func showWaitingView() {
        let view = AIRecordWaitingView()
        view.onClose = { [weak self] in
            self?.vm.cancelTranscribe()
            self?.waitingView = nil
        }
        view.updateEstimatedUploadSeconds(vm.transcribeCoordinator?.estimatedUploadSeconds ?? 20)
        view.show()
        waitingView = view
    }

    private func handleTranscribeState(_ state: AIRecordTranscribeState) {
        switch state {
        case .idle, .transcribing:
            break

        case .finished:
            waitingView?.dismiss()
            waitingView = nil
            vm.reload()
            let toast = StatusToastView()
            toast.show(
                in: view,
                message: R.string.localizable.recordingTranscribedSuccessfully(),
                icon: R.image.toast_icon_sucess(),
                position: .bottom,
                duration: 2.0
            )

        case .failed(let message):
            waitingView?.dismiss()
            waitingView = nil
            view.makeToast(message)
        }
    }

    /// 根据传输状态显示/回收传输横幅区域
    private func applyTransferState(_ state: AIRecordTransferState) {
        transferStatusView.configure(with: state)

        let visible: Bool
        switch state {
        case .none:
            visible = false
        default:
            visible = true
        }

        transferStatusView.isHidden = !visible
        transferHeightConstraint?.update(offset: visible ? 48 : 0)

        if visible {
            tableViewTopToSegmentConstraint?.deactivate()
            tableViewTopToTransferConstraint?.activate()
        } else {
            tableViewTopToTransferConstraint?.deactivate()
            tableViewTopToSegmentConstraint?.activate()
        }

        view.layoutIfNeeded()
    }

    // MARK: - 编辑模式

    private func enterEditMode() {
        isEditMode = true
        selectedIDs.removeAll()
        navigationController?.interactivePopGestureRecognizer?.isEnabled = false

        navigationView.leftBtn.setImage(nil, for: .normal)
        navigationView.leftBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        navigationView.leftBtn.setTitleColor(UIColor.eHex("#242424"), for: .normal)

        editBar.isHidden = false
        tableView.contentInset.bottom = 56
        tableView.scrollIndicatorInsets.bottom = 56

        refreshRightButton()
        updateEditBarState()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIRecord] 进入编辑模式")
    }

    private func exitEditMode() {
        isEditMode = false
        selectedIDs.removeAll()
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true

        navigationView.leftBtn.setTitle(nil, for: .normal)
        navigationView.leftBtn.setImage(R.image.nav_icon_back(), for: .normal)

        editBar.isHidden = true
        tableView.contentInset.bottom = 0
        tableView.scrollIndicatorInsets.bottom = 0

        refreshRightButton()
        updateEditBarState()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIRecord] 退出编辑模式")
    }

    private func toggleSelectAll() {
        let allSelected = !items.isEmpty && selectedIDs.count == items.count
        if allSelected {
            selectedIDs.removeAll()
        } else {
            selectedIDs = Set(items.map { $0.id })
        }
        refreshRightButton()
        updateEditBarState()
        tableView.reloadData()
    }

    // MARK: - 删除

    private func handleDelete() {
        guard !selectedIDs.isEmpty else {
            view.makeToast(R.string.localizable.noItemsSelected())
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
        let deletedCount = selectedIDs.count
        vm.deleteItems(Array(selectedIDs))
        selectedIDs.removeAll()
        exitEditMode()

        let toast = StatusToastView()
        toast.show(
            in: view,
            message: R.string.localizable.dRecordingsDeleted(deletedCount),
            icon: R.image.toast_icon_sucess(),
            position: .bottom,
            duration: 2.0
        )
    }
}

// MARK: - UITableViewDataSource / Delegate

extension AITranslateRecordViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AIRecordCell", for: indexPath) as? AIRecordCell else {
            return UITableViewCell()
        }
        let item = items[indexPath.row]
        cell.onTranscribeTapped = { [weak self] tappedItem in
            self?.showConvertTranslate(for: tappedItem)
        }
        cell.configure(
            with: item,
            isEditing: isEditMode,
            isSelected: selectedIDs.contains(item.id),
            isTranscribing: vm.transcribingItemId.value == item.id
        )
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let item = items[indexPath.row]
        if isEditMode {
            if selectedIDs.contains(item.id) {
                selectedIDs.remove(item.id)
            } else {
                selectedIDs.insert(item.id)
            }
            refreshRightButton()
            updateEditBarState()
            tableView.reloadRows(at: [indexPath], with: .none)
        } else {
            tableView.deselectRow(at: indexPath, animated: true)
            let detail = AIRecordDetailViewController(item: item)
            detail.onDataChanged = { [weak self] in
                self?.vm.reload()
            }
            navigationController?.pushViewController(detail, animated: true)
        }
    }
}
