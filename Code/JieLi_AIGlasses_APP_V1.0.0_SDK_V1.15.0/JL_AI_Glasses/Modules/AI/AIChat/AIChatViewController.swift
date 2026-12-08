//
//  AIChatViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import RxCocoa
import RxRelay
import RxSwift
import SVProgressHUD
import SnapKit
import UIKit

/// AI 对话页
final class AIChatViewController: BaseViewController {

    private enum CellIdentifier {
        static let user = "AIChatUserCell"
        static let userMedia = "AIChatUserMediaCell"
        static let assistant = "AIChatAssistantCell"
        static let loading = "AIChatLoadingCell"
        static let loadingMore = "AIChatLoadingMoreCell"
        static let turnPrompt = "AIChatTurnPromptCell"
        static let tip = "AIChatTipCell"
    }

    private let vm = AIChatViewModel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyView = AIChatEmptyView()
    private let editBar = AIChatEditBar()

    private let loadMoreSubject = PublishSubject<Void>()
    private let copySubject = PublishSubject<String>()
    private let likeSubject = PublishSubject<String>()
    private let unlikeSubject = PublishSubject<String>()

    private var rows: [AIChatRow] = []
    private var displayRows: [AIChatRow] = []
    private var isEditMode = false
    private var selectedIDs = Set<String>()
    private var wasLoadingMore = false

    // MARK: - 生命周期

    override func initData() {
        super.initData()
        navigationView.title = R.string.localizable.aiTalk()

        // 左按钮统一接管：非编辑态返回，编辑态全选/取消全选
        navigationView.leftBtn.removeTarget(nil, action: nil, for: .allEvents)
        navigationView.leftBtn.addTarget(self, action: #selector(leftButtonTapped), for: .touchUpInside)

        // 右按钮：非编辑态为编辑入口图标，编辑态为取消
        navigationView.rightBtn.isHidden = false
        navigationView.rightBtn.addTarget(self, action: #selector(rightButtonTapped), for: .touchUpInside)
        refreshNavigationButtons()
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#F5F9FC")

        tableView.register(AIChatUserCell.self, forCellReuseIdentifier: CellIdentifier.user)
        tableView.register(AIChatUserMediaCell.self, forCellReuseIdentifier: CellIdentifier.userMedia)
        tableView.register(AIChatAssistantCell.self, forCellReuseIdentifier: CellIdentifier.assistant)
        tableView.register(AIChatLoadingCell.self, forCellReuseIdentifier: CellIdentifier.loading)
        tableView.register(AIChatLoadingMoreCell.self, forCellReuseIdentifier: CellIdentifier.loadingMore)
        tableView.register(AIChatTurnPromptCell.self, forCellReuseIdentifier: CellIdentifier.turnPrompt)
        tableView.register(AIChatTipCell.self, forCellReuseIdentifier: CellIdentifier.tip)
        tableView.separatorStyle = .none
        tableView.backgroundColor = .clear
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.estimatedRowHeight = 80
        tableView.rowHeight = UITableView.automaticDimension
        tableView.dataSource = self
        tableView.delegate = self
        tableView.showsVerticalScrollIndicator = false

        view.addSubview(tableView)
        view.addSubview(emptyView)
        view.addSubview(editBar)

        tableView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        emptyView.snp.makeConstraints { make in
            make.edges.equalTo(tableView)
        }

        editBar.isHidden = true
        editBar.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
            make.height.equalTo(56)
        }
        editBar.deleteTapped
            .subscribe(onNext: { [weak self] in
                self?.handleDelete()
            })
            .disposed(by: disposeBag)

        bindViewModel()
    }

    // 会话生命周期由 BleManager 管理：设备连接就绪即创建实例，断开/切换即回收。
    // 本页面只订阅当前活跃设备的 AI 对话实例，不做会话启停。

    // MARK: - 绑定

    private func bindViewModel() {
        let input = AIChatViewModel.Input(
            viewDidLoad: Observable.just(()),
            loadMore: loadMoreSubject.asObservable(),
            copyTapped: copySubject.asObservable(),
            likeTapped: likeSubject.asObservable(),
            unlikeTapped: unlikeSubject.asObservable()
        )
        let output = vm.transform(input: input)

        output.rows
            .drive(onNext: { [weak self] rows in
                guard let self = self else { return }
                let shouldScroll = self.shouldScrollToBottom(from: self.rows, to: rows)
                self.rows = rows
                self.rebuildDisplayRows()
                self.tableView.reloadData()
                if shouldScroll {
                    self.scrollToBottomIfNeeded()
                }
            })
            .disposed(by: disposeBag)

        output.isLoadingMore
            .drive(onNext: { [weak self] isLoading in
                guard let self = self else { return }
                if self.wasLoadingMore && !isLoading {
                    // 更早历史加载完成：回到顶部展示新加载内容
                    self.tableView.setContentOffset(CGPoint(x: 0, y: -self.tableView.adjustedContentInset.top), animated: false)
                }
                self.wasLoadingMore = isLoading
            })
            .disposed(by: disposeBag)

        output.isEmpty
            .drive(onNext: { [weak self] isEmpty in
                guard let self = self else { return }
                self.tableView.isHidden = isEmpty
                self.emptyView.isHidden = !isEmpty
                // 消息全部删除后自动退出编辑态
                if isEmpty, self.isEditMode {
                    self.exitEditMode()
                }
            })
            .disposed(by: disposeBag)

        output.toast
            .drive(onNext: { [weak self] type in
                self?.showToast(type)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Toast

    private func showToast(_ type: AIChatToastType) {
        let text: String
        switch type {
        case .copied:
            text = R.string.localizable.copiedToClipboard()
        case .liked:
            text = R.string.localizable.liked()
        case .likeRemoved:
            text = R.string.localizable.likeCancelled()
        case .disliked:
            text = R.string.localizable.disliked()
        case .dislikeRemoved:
            text = R.string.localizable.dislikeCancelled()
        case .interrupted:
            text = R.string.localizable.interrupted()
        case .sessionEnded:
            text = R.string.localizable.chatEnded()
        case .deviceUnavailable:
            text = R.string.localizable.deviceNotConnected()
        case .deviceFailure:
            text = R.string.localizable
                .anErrorOccurredOnTheDeviceOrServerSoTheActionWasNotCompleted()
        case .authRequired:
            text = R.string.localizable.aiAuthRequired()
        case .networkError:
            text = R.string.localizable.noNetworkConnectionPleaseCheckYourNetworkSettings()
        case .requestTimeout:
            text = R.string.localizable.requestTimeoutPleaseTryAgainLater()
        case .deviceImageTimeout:
            text = R.string.localizable.deviceImageCaptureTimedOutPleaseTryAgain()
        case .deviceReadFailed:
            text = R.string.localizable.failedToReadTheImagePleaseTryAgain()
        case .imageTooLarge:
            text = R.string.localizable.theImageIsTooLargePleaseTryAgain()
        case .serverRejected:
            text = R.string.localizable.theServiceIsTemporarilyUnavailablePleaseTryAgainLater()
        case .unknownError:
            text = R.string.localizable.unknownError()
        }

        let toast = StatusToastView()
        toast.show(in: view,
                   message: text,
                   icon: R.image.toast_icon_sucess(),
                   position: .bottom,
                   duration: 2.0)
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] toast \(type)")
    }

    // MARK: - 滚动

    private func scrollToBottomIfNeeded() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.rows.isEmpty, self.tableView.numberOfRows(inSection: 0) > 0 else { return }
            self.view.layoutIfNeeded()
            self.tableView.layoutIfNeeded()

            let visibleHeight = self.tableView.bounds.height
                - self.tableView.adjustedContentInset.top
                - self.tableView.adjustedContentInset.bottom
            let targetY = max(0, self.tableView.contentSize.height - visibleHeight)
            self.tableView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
        }
    }

    /// 决定本次 rows 更新是否应自动滚到底部：
    /// - 首次加载 / 底部新增或底部内容变化 → 滚动；
    /// - 向上加载历史（顶部 loadingMore 出现/结束）→ 不滚动；
    /// - 反馈等仅改状态、不改底部文本的行更新 → 不滚动。
    private func shouldScrollToBottom(from oldRows: [AIChatRow], to newRows: [AIChatRow]) -> Bool {
        guard !newRows.isEmpty else { return false }
        if Self.isLoadingMoreRow(oldRows.first) || Self.isLoadingMoreRow(newRows.first) {
            return false
        }
        if oldRows.isEmpty {
            return true
        }
        if oldRows.count < newRows.count {
            return true
        }
        if oldRows.count == newRows.count {
            return Self.bottomContentSignature(oldRows) != Self.bottomContentSignature(newRows)
        }
        return false
    }

    private static func isLoadingMoreRow(_ row: AIChatRow?) -> Bool {
        guard let row = row, case .loadingMore = row else { return false }
        return true
    }

    private static func bottomContentSignature(_ rows: [AIChatRow]) -> String {
        rows.filter { row in
            if case .message = row { return true }
            if case .loading = row { return true }
            if case .turnPrompt = row { return true }
            return false
        }
        .suffix(3)
        .map { row -> String in
            switch row {
            case .message(let message):
                return "message:\(message.messageId):\(message.role):\(message.isPending):\(message.image != nil):\(message.content)"
            case .loading(let text):
                return "loading:\(text)"
            case .turnPrompt(let prompt):
                return "turnPrompt:\(prompt)"
            case .loadingMore, .time, .footer:
                return ""
            }
        }
        .joined(separator: "|")
    }

    // MARK: - 向上加载更早历史

    private func handleScrollToLoadMore() {
        guard loadMoreSubject.hasObservers else { return }
        loadMoreSubject.onNext(())
    }

    // MARK: - 编辑模式

    /// 编辑态下隐藏时间行与 footer，仅保留消息与状态行
    private func rebuildDisplayRows() {
        guard isEditMode else {
            displayRows = rows
            return
        }
        displayRows = rows.filter { row in
            if case .time = row { return false }
            if case .footer = row { return false }
            if case .turnPrompt = row { return false }
            return true
        }
    }

    @objc private func leftButtonTapped() {
        if isEditMode {
            toggleSelectAll()
        } else {
            navigationController?.popViewController(animated: true)
        }
    }

    @objc private func rightButtonTapped() {
        if isEditMode {
            exitEditMode()
        } else {
            enterEditMode()
        }
    }

    private func enterEditMode() {
        isEditMode = true
        selectedIDs.removeAll()
        navigationController?.interactivePopGestureRecognizer?.isEnabled = false

        refreshNavigationButtons()
        editBar.isHidden = false
        updateEditBarState()
        tableView.contentInset.bottom = 56
        tableView.scrollIndicatorInsets.bottom = 56
        rebuildDisplayRows()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 进入编辑模式")
    }

    private func exitEditMode() {
        isEditMode = false
        selectedIDs.removeAll()
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true

        refreshNavigationButtons()
        editBar.isHidden = true
        tableView.contentInset.bottom = 0
        tableView.scrollIndicatorInsets.bottom = 0
        rebuildDisplayRows()
        tableView.reloadData()
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 退出编辑模式")
    }

    /// 左侧：编辑态为「全选/取消全选」；右侧：编辑态为「取消」，非编辑态为编辑入口图标
    private func refreshNavigationButtons() {
        if isEditMode {
            navigationView.leftBtn.setImage(nil, for: .normal)
            let selectable = Set(vm.selectableMessageIds())
            let allSelected = !selectable.isEmpty && selectable.isSubset(of: selectedIDs)
            let selectTitle = allSelected ? R.string.localizable.selectNone() : R.string.localizable.selectAll()
            navigationView.leftBtn.setTitle(selectTitle, for: .normal)
            navigationView.leftBtn.setTitleColor(UIColor.eHex("#242424"), for: .normal)

            navigationView.rightBtn.setImage(nil, for: .normal)
            navigationView.rightBtn.setTitle(R.string.localizable.cancel(), for: .normal)
            navigationView.rightBtn.setTitleColor(UIColor.eHex("#242424"), for: .normal)
        } else {
            navigationView.leftBtn.setTitle(nil, for: .normal)
            navigationView.leftBtn.setImage(R.image.nav_icon_back(), for: .normal)

            navigationView.rightBtn.setTitle(nil, for: .normal)
            navigationView.rightBtn.setImage(R.image.photo_icon_choose(), for: .normal)
        }
    }

    private func toggleSelectAll() {
        let selectable = Set(vm.selectableMessageIds())
        let allSelected = !selectable.isEmpty && selectable.isSubset(of: selectedIDs)
        if allSelected {
            selectedIDs.removeAll()
        } else {
            selectedIDs = selectable
        }
        refreshNavigationButtons()
        updateEditBarState()
        tableView.reloadData()
    }

    private func updateEditBarState() {
        editBar.setEnabled(!selectedIDs.isEmpty)
    }

    // MARK: - 删除

    /// 弹窗前固化的待删除快照：取消即作废，确认时以快照为准，
    /// 避免弹窗停留期间实时消息更新与勾选状态交错导致误删
    private var pendingDeleteIDs: [String] = []

    private func handleDelete() {
        // editBar 未选中时已禁用，正常不会走到空选择
        guard !selectedIDs.isEmpty else { return }
        pendingDeleteIDs = Array(selectedIDs)
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 删除弹窗-弹出 count=\(pendingDeleteIDs.count)")
        let alert = UIAlertController(
            title: R.string.localizable.deleteSelectedMessages(),
            message: R.string.localizable.deletedMessagesCannotBeRecovered(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel) { [weak self] _ in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "[AIChat] 删除弹窗-取消（不作删除）")
            self.pendingDeleteIDs.removeAll()
            self.exitEditMode()
        })
        alert.addAction(UIAlertAction(title: R.string.localizable.delete(), style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            JLLogManager.logLevel(.DEBUG, content: "[AIChat] 删除弹窗-确认 count=\(self.pendingDeleteIDs.count)")
            self.performDelete()
        })
        present(alert, animated: true)
    }

    private func performDelete() {
        let ids = pendingDeleteIDs
        pendingDeleteIDs.removeAll()
        guard !ids.isEmpty else {
            exitEditMode()
            return
        }
        vm.deleteMessages(ids)
        exitEditMode()
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 确认删除 count=\(ids.count)")
    }

    // MARK: - 图片预览与操作

    private func presentImagePreview(_ image: UIImage) {
        let preview = AIChatImagePreviewViewController(image: image)
        present(preview, animated: true)
    }

    private func showImageActions(for image: UIImage, sourceView: UIView) {
        AIChatImageActionSheet.show(from: self, image: image, sourceView: sourceView)
    }

}

// MARK: - UITableViewDataSource / UITableViewDelegate

extension AIChatViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayRows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch displayRows[indexPath.row] {
        case .message(let message):
            switch message.role {
            case .user:
                if message.image != nil {
                    guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.userMedia, for: indexPath) as? AIChatUserMediaCell else {
                        return UITableViewCell()
                    }
                    cell.configure(with: message,
                                   isEditing: isEditMode,
                                   isSelected: selectedIDs.contains(message.messageId))
                    cell.onPhotoTapped = { [weak self] image in
                        self?.presentImagePreview(image)
                    }
                    cell.onPhotoLongPressed = { [weak self] image, sourceView in
                        self?.showImageActions(for: image, sourceView: sourceView)
                    }
                    return cell
                }
                guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.user, for: indexPath) as? AIChatUserCell else {
                    return UITableViewCell()
                }
                cell.configure(with: message,
                               isEditing: isEditMode,
                               isSelected: selectedIDs.contains(message.messageId))
                return cell
            case .assistant:
                guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.assistant, for: indexPath) as? AIChatAssistantCell else {
                    return UITableViewCell()
                }
                cell.configure(with: message,
                               isEditing: isEditMode,
                               isSelected: selectedIDs.contains(message.messageId))
                cell.onCopy = { [weak self] messageId in
                    self?.copySubject.onNext(messageId)
                }
                cell.onLike = { [weak self] messageId in
                    self?.likeSubject.onNext(messageId)
                }
                cell.onUnlike = { [weak self] messageId in
                    self?.unlikeSubject.onNext(messageId)
                }
                return cell
            }
        case .loading(let text):
            guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.loading, for: indexPath) as? AIChatLoadingCell else {
                return UITableViewCell()
            }
            cell.configure(text: text)
            return cell
        case .loadingMore:
            return tableView.dequeueReusableCell(withIdentifier: CellIdentifier.loadingMore, for: indexPath)
        case .turnPrompt(let prompt):
            guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.turnPrompt, for: indexPath) as? AIChatTurnPromptCell else {
                return UITableViewCell()
            }
            cell.configure(with: prompt)
            return cell
        case .time(let text):
            guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.tip, for: indexPath) as? AIChatTipCell else {
                return UITableViewCell()
            }
            cell.configure(text: text, color: UIColor.eHex("#000000", alpha: 0.5))
            return cell
        case .footer:
            guard let cell = tableView.dequeueReusableCell(withIdentifier: CellIdentifier.tip, for: indexPath) as? AIChatTipCell else {
                return UITableViewCell()
            }
            cell.configure(text: R.string.localizable.contentGeneratedByAI(), color: UIColor.eHex("#000000", alpha: 0.3))
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard isEditMode else { return }
        guard case .message(let message) = displayRows[indexPath.row] else { return }
        // 进行中轮次的消息不可勾选
        guard vm.selectableMessageIds().contains(message.messageId) else { return }

        if selectedIDs.contains(message.messageId) {
            selectedIDs.remove(message.messageId)
        } else {
            selectedIDs.insert(message.messageId)
        }
        refreshNavigationButtons()
        updateEditBarState()
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}

// MARK: - 图片操作

private enum AIChatImageActionSheet {

    static func show(from viewController: UIViewController, image: UIImage, sourceView: UIView) {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: R.string.localizable.save(), style: .default) { _ in
            AIChatImageSaveHandler.shared.save(image)
        })
        sheet.addAction(UIAlertAction(title: R.string.localizable.share(), style: .default) { _ in
            let activity = UIActivityViewController(activityItems: [image], applicationActivities: nil)
            if let popover = activity.popoverPresentationController {
                popover.sourceView = sourceView
                popover.sourceRect = sourceView.bounds
            }
            viewController.present(activity, animated: true)
        })
        sheet.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = sourceView
            popover.sourceRect = sourceView.bounds
        }
        viewController.present(sheet, animated: true)
    }
}

private final class AIChatImageSaveHandler: NSObject {

    static let shared = AIChatImageSaveHandler()

    private override init() {
        super.init()
    }

    func save(_ image: UIImage) {
        PermissionManager.shared.require([.photoLibraryAdd]) { [weak self] in
            guard let self = self else { return }
            UIImageWriteToSavedPhotosAlbum(
                image,
                self,
                #selector(image(_:didFinishSavingWithError:contextInfo:)),
                nil
            )
        }
    }

    @objc private func image(_: UIImage, didFinishSavingWithError error: Error?, contextInfo _: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async {
            if error == nil {
                SVProgressHUD.showSuccess(withStatus: R.string.localizable.savedToAlbumSuccessfully())
            } else {
                JLLogManager.logLevel(.ERROR, content: "[AIChat] 保存图片失败: \(error?.localizedDescription ?? "")")
                SVProgressHUD.showError(withStatus: R.string.localizable.failedToSaveToAlbum())
            }
        }
    }
}

// MARK: - 全屏图片预览

private final class AIChatImagePreviewViewController: BaseViewController {

    private let image: UIImage
    private let previewView = ImagePreviewView()

    init(image: UIImage) {
        self.image = image
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = .black
        navigationView.isHidden = true

        view.addSubview(previewView)
        previewView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        previewView.loadImage(image)
        previewView.setInteractionHandlers(onSingleTap: { [weak self] in
            self?.dismiss(animated: true)
        }, onLongPress: { [weak self] _ in
            guard let self = self else { return }
            AIChatImageActionSheet.show(from: self, image: self.image, sourceView: self.previewView)
        })
    }
}

// MARK: - UIScrollViewDelegate（向上滚动加载更早历史）

extension AIChatViewController {

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // 仅响应手指拖动/惯性，程序性滚动（自动滚到底/回到顶部）不触发
        guard scrollView.isDragging || scrollView.isDecelerating else { return }
        let offsetY = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        if offsetY <= 20 {
            handleScrollToLoadMore()
        }
    }
}
