//
//  AlbumViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import Photos
import RswiftResources
import RxCocoa
import RxSwift
import SnapKit
import SVProgressHUD
import UIKit

class AlbumViewController: BaseViewController {

    // MARK: - 属性
    private let viewModel = AlbumViewModel()
    private var guidanceView: FirstImportGuidanceView?
    /// 冲突弹窗引用（离开相册 / 中止导入时收起）
    private weak var conflictAlertView: AlbumFileConflictAlertView?
    /// 文件夹导入期间保持的 security scope，导入结束后统一释放
    private var pendingFolderScopeURLs: [URL] = []
    /// 最近选择的目录，作为下次文件选择器的定位提示（仅当前会话有效）
    private var lastPickedDirectoryURL: URL?

    // MARK: - 输入触发器
    private let viewDidLoadTrigger = PublishRelay<Void>()
    private let refreshTrigger = PublishRelay<Void>()
    /// 是否正在展示媒体预览：预览以模态方式呈现，关闭返回会触发 viewWillAppear，
    /// 需借此区分「预览返回」与「真正需要刷新」的场景
    private var isPresentingPreview = false
    private let mediaTypeFilterTrigger = PublishRelay<AlbumMediaType>()
    private let selectFileTrigger = PublishRelay<Void>()
    private let importFileURLsTrigger = PublishRelay<[URL]>()
    private let itemTappedTrigger = PublishRelay<AlbumMediaItem>()
    private let conflictResolutionTrigger = PublishRelay<ImportConflictResolution>()
    

    // MARK: - 子视图
    private let bgImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.menu_img_bg()
        return imgv
    }()

    private let mediaView: AlbumMediaView = {
        let view = AlbumMediaView()
        return view
    }()

    // MARK: - 编辑模式子视图
    private var isAlbumEditing = false

    /// 当前筛选类型（用于动态切换编辑栏收藏/取消收藏）
    private var currentFilterType: AlbumMediaType = .all

    /// 收藏/取消收藏工具栏项引用
    private var likeUnlikeContainer: UIView?
    private var likeUnlikeIcon: UIImageView?
    private var likeUnlikeLabel: UILabel?

    /// 编辑模式导航栏
    private let editNavBar: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        view.isHidden = true
        return view
    }()

    /// 全选/取消全选标签
    private let selectAllLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.selectAll()
        label.font = UIFont.systemFont(ofSize: 15)
        label.textColor = .eHex("#242424")
        label.isUserInteractionEnabled = true
        return label
    }()

    /// 已选数量标签
    private let selectedCountLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        label.textColor = .eHex("#242424")
        label.textAlignment = .center
        return label
    }()

    /// 完成标签
    private let doneLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.done()
        label.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .eHex("#242424")
        label.isUserInteractionEnabled = true
        return label
    }()

    /// 编辑模式底部工具栏
    private let editToolbar: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#FFFFFF")
        view.isHidden = true
        return view
    }()

    // MARK: - 生命周期
    override func viewDidLoad() {
        super.viewDidLoad()
        observeUSBDevice()
        observeUserChange()
        bindViewModel()
        prepareGuidanceViewIfNeeded()
        viewDidLoadTrigger.accept(())
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 媒体预览是模态呈现，关闭返回同样会走到这里；此时数据未变化，
        // 不做刷新，避免多余的目录重扫与加载提示
        if isPresentingPreview {
            isPresentingPreview = false
            return
        }
        // 页面可见时刷新（用户可能在其他 Tab 登录/登出后返回）
        if TokenManager.shared.isLoggedIn {
            refreshTrigger.accept(())
        }
    }

    // MARK: - UI 初始化
    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.addSubview(bgImgv)
        view.addSubview(mediaView)
        view.addSubview(editNavBar)
        view.addSubview(editToolbar)

        bgImgv.snp.makeConstraints { make in
            make.left.right.top.equalToSuperview()
        }

        mediaView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(-16)
            make.left.right.bottom.equalToSuperview()
        }

        setupEditNavBar()
        setupEditToolbar()
        setupMediaViewCallbacks()
    }

    // MARK: - 编辑导航栏布局
    private func setupEditNavBar() {
        editNavBar.addSubview(selectAllLabel)
        editNavBar.addSubview(selectedCountLabel)
        editNavBar.addSubview(doneLabel)

        selectAllLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
        }

        selectedCountLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }

        doneLabel.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
        }

        let selectAllTap = UITapGestureRecognizer(target: self, action: #selector(handleSelectAllTapped))
        selectAllLabel.addGestureRecognizer(selectAllTap)

        let doneTap = UITapGestureRecognizer(target: self, action: #selector(handleDoneTapped))
        doneLabel.addGestureRecognizer(doneTap)

        editNavBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.left.right.equalToSuperview()
            make.height.equalTo(44)
        }
    }

    // MARK: - 编辑工具栏布局
    private func setupEditToolbar() {
        // 顶部分割线
        let separator = UIView()
        separator.backgroundColor = .eHex("#EEEEEE")
        editToolbar.addSubview(separator)
        separator.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.height.equalTo(0.5)
        }

        let saveView = createToolbarItem(icon: R.image.photo_icon_download_black(), title: R.string.localizable.save(), action: #selector(handleSaveTapped))
        let shareView = createToolbarItem(icon: R.image.photo_icon_share_black(), title: R.string.localizable.share(), action: #selector(handleShareTapped))
        let likeUnlikeView = createLikeUnlikeToolbarItem()
        let deleteView = createToolbarItem(icon: R.image.photo_icon_delete_black(), title: R.string.localizable.delete(), action: #selector(handleDeleteTapped))

        let stackView = UIStackView(arrangedSubviews: [saveView, shareView, likeUnlikeView, deleteView])
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        editToolbar.addSubview(stackView)
        stackView.snp.makeConstraints { make in
            make.top.equalTo(separator.snp.bottom).offset(8)
            make.left.right.equalToSuperview()
        }

        editToolbar.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalTo(view.snp.bottom)
            make.height.equalTo(80)
            make.top.equalTo(stackView.snp.top).offset(-8)
        }
    }

    /// 创建工具栏按钮项（图标在上，文字在下）
    private func createToolbarItem(icon: UIImage?, title: String, action: Selector) -> UIView {
        let container = UIView()

        let iconView = UIImageView()
        iconView.image = icon?.withRenderingMode(.alwaysTemplate)
        iconView.tintColor = .eHex("#666666")
        iconView.contentMode = .scaleAspectFit

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 12)
        titleLabel.textColor = .eHex("#333333")
        titleLabel.textAlignment = .center

        container.addSubview(iconView)
        container.addSubview(titleLabel)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(8)
            make.width.height.equalTo(24)
        }

        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(4)
            make.height.equalTo(20)
            make.bottom.equalToSuperview().offset(-8)
        }

        let tap = UITapGestureRecognizer(target: self, action: action)
        container.addGestureRecognizer(tap)

        return container
    }

    /// 创建收藏/取消收藏工具栏项（可动态切换图标和文字）
    private func createLikeUnlikeToolbarItem() -> UIView {
        let container = UIView()
        likeUnlikeContainer = container

        let iconView = UIImageView()
        iconView.image = R.image.photo_icon_like_black()?.withRenderingMode(.alwaysTemplate)
        iconView.tintColor = .eHex("#666666")
        iconView.contentMode = .scaleAspectFit
        likeUnlikeIcon = iconView

        let titleLabel = UILabel()
        titleLabel.text = R.string.localizable.favorite()
        titleLabel.font = UIFont.systemFont(ofSize: 12)
        titleLabel.textColor = .eHex("#333333")
        titleLabel.textAlignment = .center
        likeUnlikeLabel = titleLabel

        container.addSubview(iconView)
        container.addSubview(titleLabel)

        iconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(8)
            make.width.height.equalTo(24)
        }

        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(iconView.snp.bottom).offset(4)
            make.height.equalTo(20)
            make.bottom.equalToSuperview().offset(-8)
        }

        // 默认使用收藏 action（进入编辑模式时会根据筛选类型更新）
        updateLikeUnlikeItem()

        return container
    }

    /// 根据当前筛选类型更新收藏/取消收藏项的图标、文字和点击事件
    private func updateLikeUnlikeItem() {
        guard let container = likeUnlikeContainer,
              let iconView = likeUnlikeIcon,
              let label = likeUnlikeLabel else { return }

        // 移除旧的 tap 手势
        container.gestureRecognizers?.forEach { container.removeGestureRecognizer($0) }

        let isFavFilter = currentFilterType == .favorite
        if isFavFilter {
            iconView.image = R.image.photo_icon_unlike_black()?.withRenderingMode(.alwaysTemplate)
            label.text = R.string.localizable.unlike()
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleUnlikeTapped))
            container.addGestureRecognizer(tap)
        } else {
            iconView.image = R.image.photo_icon_like_black()?.withRenderingMode(.alwaysTemplate)
            label.text = R.string.localizable.favorite()
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleFavoriteTapped))
            container.addGestureRecognizer(tap)
        }
    }

    private func setupMediaViewCallbacks() {
       mediaView.onFilterChanged = { [weak self] type in
           self?.currentFilterType = type
           self?.mediaTypeFilterTrigger.accept(type)
       }

        mediaView.onShowGuidanceTapped = { [weak self] in
            self?.handleGuidanceCheck()
        }

        mediaView.onSelectFileTapped = { [weak self] in
            self?.selectFileTrigger.accept(())
        }

        mediaView.onItemTapped = { [weak self] item in
            self?.itemTappedTrigger.accept(item)
        }

        mediaView.onEditTapped = { [weak self] in
            self?.enterEditMode()
        }

        mediaView.editSelectionHandler.onSelectionChanged = { [weak self] count in
            self?.updateSelectedCount(count)
        }

        mediaView.onSettingsTapped = { [weak self] in
            self?.navigateToSettings()
        }
    }

    // MARK: - USB 设备监听

    private func observeUSBDevice() {
        guard let fileManager = FileManagerModule.shared as? FileManagerModule else { return }
        fileManager.usbSync.usbDeviceChanged
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] device in
                self?.mediaView.updateUSBDevice(device)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 用户变更监听

    private var lastUserId: Int64 = 0

    private func observeUserChange() {
        // 启动时记录当前用户
        if let token = TokenManager.shared.accessToken {
            lastUserId = JWTHelper.userId(from: token) ?? 0
        }

        NotificationCenter.default.rx
            .notification(TokenManager.userDidChange)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self else { return }
                let newUserId: Int64
                if let token = TokenManager.shared.accessToken {
                    newUserId = JWTHelper.userId(from: token) ?? 0
                } else {
                    newUserId = 0
                }
                JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 用户变更: lastUserId=\(self.lastUserId), newUserId=\(newUserId)")
                self.lastUserId = newUserId
                // 重置 ViewModel 状态并刷新
                self.viewModel.resetForUserChange()
                if newUserId > 0 {
                    self.refreshTrigger.accept(())
                } else {
                    SVProgressHUD.dismiss()
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - ViewModel 绑定
    private func bindViewModel() {
        let input = AlbumViewModel.Input(
            viewDidLoad: viewDidLoadTrigger.asObservable(),
            refreshTrigger: refreshTrigger.asObservable(),
            mediaTypeFilter: mediaTypeFilterTrigger.asObservable(),
            selectFileTrigger: selectFileTrigger.asObservable(),
            importFileURLs: importFileURLsTrigger.asObservable(),
            itemTapped: itemTappedTrigger.asObservable(),
            conflictResolution: conflictResolutionTrigger.asObservable()
        )

        let output = viewModel.transform(input: input)

        // 绑定数据分组（使用带预加载缩略图的 displaySections）
        output.displaySections
            .drive(onNext: { [weak self] displaySections in
                self?.mediaView.setData(displaySections)
            })
            .disposed(by: disposeBag)

        // 绑定加载状态
        output.isLoading
            .drive(onNext: { [weak self] isLoading in
                self?.mediaView.setLoading(isLoading)
            })
            .disposed(by: disposeBag)

        // 绑定空视图显示
        output.showEmptyView
            .drive(onNext: { [weak self] showEmpty in
                self?.mediaView.setEmptyViewVisible(showEmpty)
            })
            .disposed(by: disposeBag)

        // 绑定错误信息
        output.error
            .drive(onNext: { [weak self] error in
                self?.showErrorAlert(error: error)
            })
            .disposed(by: disposeBag)

        // 绑定导入状态
        output.importState
            .drive(onNext: { [weak self] state in
                self?.handleImportState(state)
            })
            .disposed(by: disposeBag)

        // 绑定导航到预览
        output.navigateToPreview
            .drive(onNext: { [weak self] item in
                self?.navigateToMediaPreview(item: item)
            })
            .disposed(by: disposeBag)

        // 绑定显示文件选择器
        output.showFilePicker
            .drive(onNext: { [weak self] in
                self?.showFilePicker()
            })
            .disposed(by: disposeBag)

        // 绑定显示文件冲突弹窗
        output.showConflictAlert
            .drive(onNext: { [weak self] conflicts in
                self?.showConflictAlert(conflicts: conflicts)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 辅助方法

    private func findMediaItem(by id: String) -> AlbumMediaItem? {
        return viewModel.getMediaItem(by: id)
    }

    // MARK: - 编辑模式

    /// 进入编辑模式
    private func enterEditMode() {
        isAlbumEditing = true
        editNavBar.isHidden = false
        editToolbar.isHidden = false
        selectedCountLabel.text = R.string.localizable.selectedDItems(0)
        selectAllLabel.text = R.string.localizable.selectAll()

        // 根据当前筛选类型更新收藏/取消收藏按钮
        updateLikeUnlikeItem()

        // 隐藏无关 UI 元素
        mediaView.setEditMode(true)

        // 隐藏 TabBar
        tabBarController?.tabBar.isHidden = true

        // 调整 collectionView 布局
        mediaView.snp.remakeConstraints { make in
            make.top.equalTo(editNavBar.snp.bottom)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(editToolbar.snp.top)
        }
    }

    /// 退出编辑模式
    private func exitEditMode() {
        isAlbumEditing = false
        editNavBar.isHidden = true
        editToolbar.isHidden = true

        // 恢复 UI 元素
        mediaView.setEditMode(false)

        // 恢复 TabBar
        tabBarController?.tabBar.isHidden = false

        // 恢复 collectionView 布局
        mediaView.snp.remakeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(-16)
            make.left.right.bottom.equalToSuperview()
        }
    }

    /// 更新已选数量显示
    private func updateSelectedCount(_ count: Int) {
        selectedCountLabel.text = R.string.localizable.selectedDItems(count)
        selectAllLabel.text = count == 0 ? R.string.localizable.selectAll() : R.string.localizable.cancel()
    }

    // MARK: - 编辑操作 Actions

    /// 全选 / 取消全选
    @objc private func handleSelectAllTapped() {
        let collectView = mediaView.editSelectionHandler
        if collectView.selectedItemIds.isEmpty {
            collectView.selectAllItems()
        } else {
            collectView.deselectAllItems()
        }
    }

    /// 完成按钮
    @objc private func handleDoneTapped() {
        exitEditMode()
    }

    /// 删除操作
    @objc private func handleDeleteTapped() {
        let collectView = mediaView.editSelectionHandler
        let selectedItems = collectView.getSelectedItems()
        guard !selectedItems.isEmpty else { return }

        let alert = UIAlertController(
            title: nil,
            message: R.string.localizable.confirmDeleteSelectedItems(),
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.confirm(), style: .destructive) { [weak self] _ in
            self?.performDelete(selectedItems)
        })
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        present(alert, animated: true)
    }

    /// 执行删除
    private func performDelete(_ items: [AlbumMediaItem]) {
        let ids = items.map { $0.id }
        viewModel.deleteMediaItems(ids) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success:
                self.showEditToast(message: R.string.localizable.dItemsDeleted(items.count))
                self.mediaView.editSelectionHandler.deselectAllItems()
                self.exitEditMode()
            case .failure(let error):
                self.showEditToast(message: error.localizedDescription)
            }
        }
    }

    // MARK: - 保存操作

    /// 保存中的状态
    private var saveQueue: [AlbumMediaItem] = []
    private var saveIndex = 0
    private var saveSuccessCount = 0

    /// 保存到系统相册
    @objc private func handleSaveTapped() {
        let collectView = mediaView.editSelectionHandler
        let selectedItems = collectView.getSelectedItems()
        guard !selectedItems.isEmpty else { return }

        PermissionManager.shared.require([.photoLibraryAdd], from: self) { [weak self] in
            self?.beginSave(selectedItems)
        }
    }

    private func beginSave(_ selectedItems: [AlbumMediaItem]) {
        saveQueue = selectedItems
        saveIndex = 0
        saveSuccessCount = 0

        SVProgressHUD.setDefaultStyle(.dark)
        SVProgressHUD.setDefaultAnimationType(.native)
        SVProgressHUD.show()

        saveNextItem()
    }

    /// 逐个保存文件
    private func saveNextItem() {
        guard saveIndex < saveQueue.count else {
            SVProgressHUD.dismiss()
            showEditToast(message: R.string.localizable.dFilesSaved(saveSuccessCount))
            saveQueue = []
            mediaView.editSelectionHandler.deselectAllItems()
            exitEditMode()
            return
        }

        let item = saveQueue[saveIndex]
        saveIndex += 1

        let status = String(format: "%@ %d/%d", R.string.localizable.save(), saveIndex, saveQueue.count)
        SVProgressHUD.showProgress(Float(saveIndex) / Float(saveQueue.count), status: status)

        if item.mediaType == .image {
            guard let image = UIImage(contentsOfFile: item.filePath) else {
                JLLogManager.logLevel(.ERROR, content: "[AlbumViewController] 无法读取图片: \(item.filePath)")
                saveNextItem()
                return
            }
            UIImageWriteToSavedPhotosAlbum(image, self, #selector(image(_:didFinishSavingWithError:contextInfo:)), nil)
        } else if item.mediaType == .video {
            if UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(item.filePath) {
                UISaveVideoAtPathToSavedPhotosAlbum(item.filePath, self, #selector(video(_:didFinishSavingWithError:contextInfo:)), nil)
            } else {
                JLLogManager.logLevel(.ERROR, content: "[AlbumViewController] 视频不兼容相册格式: \(item.filePath)")
                saveNextItem()
            }
        } else {
            saveNextItem()
        }
    }

    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeMutableRawPointer?) {
        if error == nil {
            saveSuccessCount += 1
        } else {
            JLLogManager.logLevel(.ERROR, content: "[AlbumViewController] 保存图片失败: \(error?.localizedDescription ?? "")")
        }
        DispatchQueue.main.async { [weak self] in
            self?.saveNextItem()
        }
    }

    @objc private func video(_ videoPath: String, didFinishSavingWithError error: Error?, contextInfo: UnsafeMutableRawPointer?) {
        if error == nil {
            saveSuccessCount += 1
        } else {
            JLLogManager.logLevel(.ERROR, content: "[AlbumViewController] 保存视频失败: \(error?.localizedDescription ?? "")")
        }
        DispatchQueue.main.async { [weak self] in
            self?.saveNextItem()
        }
    }

    /// 分享操作
    @objc private func handleShareTapped() {
        let collectView = mediaView.editSelectionHandler
        let selectedItems = collectView.getSelectedItems()
        guard !selectedItems.isEmpty else { return }

        // 视频：限制单次只能分享一个
        let videoItems = selectedItems.filter { $0.mediaType == .video }
        let imageItems = selectedItems.filter { $0.mediaType == .image }

        if videoItems.count > 1 {
            showEditToast(message: R.string.localizable.onlyOneVideoCanBeSharedAtATime())
            return
        }

        let activityVC: UIActivityViewController
        if selectedItems.count == 1, let videoItem = videoItems.first {
            let videoURL = URL(fileURLWithPath: videoItem.filePath)
            activityVC = UIActivityViewController(activityItems: [videoURL], applicationActivities: nil)
        } else if !imageItems.isEmpty && videoItems.isEmpty {
            let images = imageItems.compactMap { UIImage(contentsOfFile: $0.filePath) }
            activityVC = UIActivityViewController(activityItems: images, applicationActivities: nil)
        } else if let videoItem = videoItems.first {
            let videoURL = URL(fileURLWithPath: videoItem.filePath)
            let images = imageItems.compactMap { UIImage(contentsOfFile: $0.filePath) }
            var items: [Any] = [videoURL]
            items.append(contentsOf: images)
            activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
        } else {
            return
        }

        activityVC.completionWithItemsHandler = { [weak self] _, completed, _, _ in
            if completed {
                self?.mediaView.editSelectionHandler.deselectAllItems()
            }
            self?.exitEditMode()
        }
        present(activityVC, animated: true)
    }

    /// 收藏操作
    @objc private func handleFavoriteTapped() {
        let collectView = mediaView.editSelectionHandler
        let selectedItems = collectView.getSelectedItems()
        guard !selectedItems.isEmpty else { return }

        let ids = selectedItems.map { $0.id }
        viewModel.batchAddFavorites(ids)
        showEditToast(message: R.string.localizable.favorited())
        collectView.deselectAllItems()
        exitEditMode()
    }

    /// 取消收藏操作
    @objc private func handleUnlikeTapped() {
        let collectView = mediaView.editSelectionHandler
        let selectedItems = collectView.getSelectedItems()
        guard !selectedItems.isEmpty else { return }

        let ids = selectedItems.map { $0.id }
        viewModel.batchRemoveFavorites(ids)
        showEditToast(message: R.string.localizable.unfavorited())
        collectView.deselectAllItems()
        exitEditMode()
    }

    // MARK: - 编辑模式 Toast

    /// 显示带图标的编辑结果 Toast
    private func showEditToast(message: String) {
        let toast = StatusToastView()
        let icon = R.image.toast_icon_sucess()
        toast.show(in: view, message: message, icon: icon, position: .bottom, duration: 2.0)
    }

    // MARK: - 错误处理

    private func showErrorAlert(error: AlbumError) {
        let alert = UIAlertController(
            title: R.string.localizable.tip(),
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.oK(), style: .default))
        present(alert, animated: true)
    }

    // MARK: - 导入状态处理

    private func handleImportState(_ state: AlbumImportState) {
        switch state {
        case .idle:
            mediaView.updateImportState(.normal)
        case .importing(let current, let total):
            showImportProgress(current: current, total: total)
        case .completed(let count):
            releasePendingFolderScopes()
            showImportCompleted(count: count)
        case .failed(let error):
            releasePendingFolderScopes()
            showImportError(error: error)
        }
    }

    private func showImportProgress(current: Int, total: Int) {
        // 更新导入视图为加载状态并显示文件传输进度
        mediaView.updateImportState(.loading)
        mediaView.updateImportProgress(total: total, current: current)
    }

    private func showImportCompleted(count: Int) {
        // 显示导入成功状态，3秒后自动恢复为普通状态
        mediaView.showImportSuccess(count: count)
    }

    private func showImportError(error: AlbumError) {
        // 显示导入错误状态
        mediaView.updateImportState(.error)
        // 3秒后自动恢复为普通状态
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.mediaView.updateImportState(.normal)
        }
    }

    // MARK: - 文件冲突处理

    private func showConflictAlert(conflicts: [String]) {
        guard !conflicts.isEmpty else { return }

        let alertView = AlbumFileConflictAlertView()
        alertView.onCoverAll = { [weak self] in
            self?.conflictAlertView = nil
            self?.conflictResolutionTrigger.accept(.coverAll)
        }
        alertView.onSkipAll = { [weak self] in
            self?.conflictAlertView = nil
            self?.conflictResolutionTrigger.accept(.skipAll)
        }
        conflictAlertView = alertView
        alertView.show()
    }

    // MARK: - 导航

    private func navigateToMediaPreview(item: AlbumMediaItem) {
        let items = viewModel.getFilteredMediaItems()
        guard let index = items.firstIndex(where: { $0.id == item.id }) else {
            JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 未找到媒体项: \(item.fileName)")
            return
        }
        let previewVC = MediaPreviewVC(mediaItems: items, currentIndex: index)
        isPresentingPreview = true
        present(previewVC, animated: true)
    }

    // MARK: - 导航到设置

    private func navigateToSettings() {
        let settingsVC = AlbumSettingsViewController()
        navigationController?.pushViewController(settingsVC, animated: true)
    }

    // MARK: - 首次导入引导

    /// 检查是否需要展示引导弹窗
    private func handleGuidanceCheck() {
        let hasShown = UserDefaults.standard.bool(forKey: GuidancePreferenceKeys.hasShownImportGuidance)
        let neverShow = UserDefaults.standard.bool(forKey: GuidancePreferenceKeys.neverShowGuidance)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 引导检查: hasShown=\(hasShown), neverShow=\(neverShow)")

        if hasShown || neverShow {
            // 已展示过引导或不需再展示，直接打开文件选择器
            selectFileTrigger.accept(())
        } else {
            // 首次使用，弹出引导弹窗
            showGuidancePopup()
        }
    }

    /// 显示引导弹窗
    private func showGuidancePopup() {
        let guidanceView = guidanceView ?? FirstImportGuidanceView()
        self.guidanceView = guidanceView
        guidanceView.onDismiss = { [weak self] neverShow in
            UserDefaults.standard.set(true, forKey: GuidancePreferenceKeys.hasShownImportGuidance)
            if neverShow {
                UserDefaults.standard.set(true, forKey: GuidancePreferenceKeys.neverShowGuidance)
            }
            UserDefaults.standard.synchronize()
            JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 引导已关闭: hasShown=true, neverShow=\(neverShow)")
            self?.guidanceView = nil
            self?.selectFileTrigger.accept(())
        }
        guidanceView.show()
    }

    /// 提前创建并加载引导视频，避免首次弹窗时等待播放器就绪
    private func prepareGuidanceViewIfNeeded() {
        let hasShown = UserDefaults.standard.bool(forKey: GuidancePreferenceKeys.hasShownImportGuidance)
        let neverShow = UserDefaults.standard.bool(forKey: GuidancePreferenceKeys.neverShowGuidance)
        guard !hasShown, !neverShow else { return }
        guidanceView = FirstImportGuidanceView()
    }

    // MARK: - 文件选择器

    private func showFilePicker() {
        guard let fileManager = FileManagerModule.shared as? FileManagerModule else { return }

        var config = FilePickerConfiguration(
            allowedContentTypes: [.image, .movie, .folder],
            allowsMultipleSelection: true,
            initialDirectory: lastPickedDirectoryURL
        )
        config.maxSelectionCount = 50

        fileManager.filePicker.presentFilePicker(from: self, configuration: config)
            .subscribe(onNext: { [weak self] result in
                switch result {
                case .success(let files):
                    self?.resolveSelectedURLs(files.map { $0.url })
                case .cancelled, .failed:
                    break
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - PC 从机模式导入

    /// 是否有导入任务进行中（供 MainViewController 拦截 Tab 切换）
    var isImportingMedia: Bool {
        return viewModel.isImporting
    }

    /// 设备进入 PC 从机模式后自动拉起文件选择器
    func presentPCMediaImportPicker() {
        presentPCMediaImportPicker(retryCount: 2)
    }

    private func presentPCMediaImportPicker(retryCount: Int) {
        loadViewIfNeeded()
        guard view.window != nil,
              let tabBar = tabBarController,
              tabBar.selectedViewController === navigationController else {
            if retryCount > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    self?.presentPCMediaImportPicker(retryCount: retryCount - 1)
                }
            } else {
                JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 相册页不可见，跳过自动导入")
            }
            return
        }
        guard TokenManager.shared.isLoggedIn else {
            JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 未登录，跳过自动导入")
            return
        }
        guard !viewModel.isImporting else { return }
        if isAlbumEditing {
            exitEditMode()
        }
        if let presented = presentedViewController {
            // 已经在选择文件时不要重复拉起
            guard !(presented is UIDocumentPickerViewController) else { return }
            presented.dismiss(animated: false) { [weak self] in
                self?.selectFileTrigger.accept(())
            }
        } else {
            selectFileTrigger.accept(())
        }
    }

    /// 中止导入并离开相册：取消剩余拷贝、收起冲突弹窗、释放目录权限
    func cancelImportForLeaving() {
        let isImporting = viewModel.isImporting
        viewModel.cancelImport()
        conflictAlertView?.hide()
        conflictAlertView = nil
        if isAlbumEditing {
            exitEditMode()
        }
        // 拷贝仍在进行时不要把 folder scope 抽走，等 .completed 回调统一释放；
        // 仅冲突询问阶段（尚未开始拷贝）才立即释放。
        if !isImporting {
            releasePendingFolderScopes()
        }
    }

    /// 把用户选择的文件 / 文件夹统一解析成可导入的媒体 URL
    private func resolveSelectedURLs(_ urls: [URL]) {
        var fileURLs: [URL] = []
        var directoryURLs: [URL] = []

        for url in urls {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                directoryURLs.append(url)
            } else {
                fileURLs.append(url)
            }
        }

        for directory in directoryURLs {
            fileURLs.append(contentsOf: mediaURLs(in: directory))
        }

        // 去重：用户可能同时选中文件夹和其中的文件
        var seenPaths = Set<String>()
        let uniqueURLs = fileURLs.filter { seenPaths.insert($0.path).inserted }

        guard !uniqueURLs.isEmpty else {
            // 本次选择没有可导入内容：释放刚申请的目录权限，避免悬空
            releasePendingFolderScopes()
            SVProgressHUD.showError(withStatus: R.string.localizable.noImportablePhotosOrVideosFound())
            return
        }
        importFileURLsTrigger.accept(uniqueURLs)
    }

    /// 枚举目录下的图片 / 视频；若存在 video 子目录则优先读取该目录
    private func mediaURLs(in directory: URL) -> [URL] {
        let fileManager = FileManager.default
        let granted = directory.startAccessingSecurityScopedResource()
        if granted {
            pendingFolderScopeURLs.append(directory)
        }
        lastPickedDirectoryURL = directory

        var target = directory
        let videoDirectory = directory.appendingPathComponent("video", isDirectory: true)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: videoDirectory.path, isDirectory: &isDirectory), isDirectory.boolValue {
            target = videoDirectory
        }

        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey, .fileSizeKey]
        guard let contents = try? fileManager.contentsOfDirectory(
            at: target,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            JLLogManager.logLevel(.WARN, content: "[AlbumViewController] 无法读取目录: \(target.lastPathComponent)")
            releaseScope(for: directory)
            SVProgressHUD.showError(withStatus: R.string.localizable.unableToAccessTheSelectedFolder())
            return []
        }

        let mediaExtensions: Set<String> = [
            "jpg", "jpeg", "png", "heic", "gif", "bmp", "webp",
            "mp4", "mov", "avi", "mkv", "wmv", "flv", "m4v"
        ]
        var mediaFiles: [(url: URL, modified: Date)] = []
        for url in contents {
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isDirectory != true else { continue }
            guard mediaExtensions.contains(url.pathExtension.lowercased()) else { continue }
            mediaFiles.append((url, values?.contentModificationDate ?? .distantPast))
        }
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewController] 目录 \(target.lastPathComponent) 找到 \(mediaFiles.count) 个媒体文件")
        return mediaFiles.sorted { $0.modified > $1.modified }.map { $0.url }
    }

    private func releaseScope(for url: URL) {
        guard let index = pendingFolderScopeURLs.firstIndex(of: url) else { return }
        pendingFolderScopeURLs.remove(at: index)
        url.stopAccessingSecurityScopedResource()
    }

    private func releasePendingFolderScopes() {
        for url in pendingFolderScopeURLs {
            url.stopAccessingSecurityScopedResource()
        }
        pendingFolderScopeURLs.removeAll()
    }

    @MainActor
    deinit {
        releasePendingFolderScopes()
    }
}
