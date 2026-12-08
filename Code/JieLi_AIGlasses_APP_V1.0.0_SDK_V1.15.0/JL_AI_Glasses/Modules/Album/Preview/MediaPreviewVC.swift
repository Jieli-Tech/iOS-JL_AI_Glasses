//
//  MediaPreviewVC.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import SnapKit
import UIKit

class MediaPreviewVC: BaseViewController {

    // MARK: - Data

    private let mediaItems: [AlbumMediaItem]
    private let currentIndex: Int
    private var currentPage: Int {
        didSet {
            updateDateTimeLabel()
            pauseAllVideosExceptCurrent()
            resetImageZoomOnCurrent()
        }
    }

    // MARK: - Subviews

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.isPagingEnabled = true
        cv.showsHorizontalScrollIndicator = false
        cv.backgroundColor = .black
        cv.dataSource = self
        cv.delegate = self
        cv.contentInsetAdjustmentBehavior = .never
        cv.register(MediaPreviewCell.self, forCellWithReuseIdentifier: MediaPreviewCell.reuseIdentifier)
        return cv
    }()

    private let topBar: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        return view
    }()

    private lazy var backButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_back_white(), for: .normal)
        btn.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        return btn
    }()

    /// 日期标签（上方）：显示文件创建日期 yyyy-MM-dd
    private let dateLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    /// 时间标签（下方）：显示文件创建时间 HH:mm:ss
    private let timeLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    /// 横屏独立播放器容器 - 横屏时从 cell 中提取播放器放到这里
    private let landscapePlayerContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .black
        view.isHidden = true
        return view
    }()

    private var isFullScreen = false
   /// 横屏时临时持有的视频预览视图（从 cell 中提取）
   private var landscapeVideoView: VideoPreviewView?

    /// 前台通知 observer token
    private var foregroundObserverToken: NSObjectProtocol?

   // MARK: - Init

   init(mediaItems: [AlbumMediaItem], currentIndex: Int) {
        self.mediaItems = mediaItems
        self.currentIndex = currentIndex
        self.currentPage = currentIndex
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override var prefersStatusBarHidden: Bool {
        isFullScreen
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        isFullScreen
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

   override func initUI() {
       super.initUI()
       view.backgroundColor = .black
       navigationView.isHidden = true

        // 从后台返回时如果处于横屏，退出横屏继续在竖屏播放
        foregroundObserverToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleForegroundExitLandscape()
        }

       view.addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        view.addSubview(landscapePlayerContainer)
        landscapePlayerContainer.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        view.addSubview(topBar)
        topBar.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.top).offset(44)
        }

        topBar.addSubview(backButton)
        backButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(8)
            make.bottom.equalToSuperview().offset(-4)
            make.width.height.equalTo(44)
        }

        // 日期和时间标签容器
        let dateTimeContainer = UIView()
        topBar.addSubview(dateTimeContainer)
        dateTimeContainer.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalTo(backButton)
        }

        dateTimeContainer.addSubview(dateLabel)
        dateLabel.snp.makeConstraints { make in
            make.top.centerX.equalToSuperview()
        }

        dateTimeContainer.addSubview(timeLabel)
        timeLabel.snp.makeConstraints { make in
            make.top.equalTo(dateLabel.snp.bottom).offset(2)
            make.bottom.centerX.equalToSuperview()
        }

        updateDateTimeLabel()

        // Scroll to initial position
        if !mediaItems.isEmpty {
            let indexPath = IndexPath(item: currentIndex, section: 0)
            collectionView.layoutIfNeeded()
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] viewWillAppear: isFullScreen=\(isFullScreen), currentPage=\(currentPage)")
        
        // 确保每次进入页面都是非全屏状态
        isFullScreen = false
        if landscapeVideoView != nil, let indexPath = currentIndexPath {
            exitLandscapeMode(at: indexPath)
        }
        
        collectionView.isHidden = false
        landscapePlayerContainer.isHidden = true
        collectionView.isScrollEnabled = true
        topBar.isHidden = false
        
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

   override func viewWillDisappear(_ animated: Bool) {
       super.viewWillDisappear(animated)
        if let token = foregroundObserverToken { NotificationCenter.default.removeObserver(token) }
        foregroundObserverToken = nil
        // 如果当前是全屏模式，先退出并归还播放器
        if isFullScreen || !landscapePlayerContainer.isHidden, let indexPath = currentIndexPath {
            isFullScreen = false
            exitLandscapeMode(at: indexPath)
        }
    }

    // MARK: - Actions

    @objc private func backTapped() {
        let isActuallyLandscape = !landscapePlayerContainer.isHidden
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] backTapped: isFullScreen=\(isFullScreen), isActuallyLandscape=\(isActuallyLandscape)")
        
        // 如果当前是全屏模式，先退出全屏
        if isFullScreen || isActuallyLandscape {
            isFullScreen = false
            if let indexPath = currentIndexPath {
                exitLandscapeMode(at: indexPath)
            }
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
            topBar.isHidden = false
            return
        }

        pauseAllVideosExceptCurrent()
        dismiss(animated: true)
    }

   // MARK: - Private

    /// 从后台回到前台时，如果在全屏模式则退出（不暂停，在竖屏继续播放）
    private func handleForegroundExitLandscape() {
        guard isFullScreen, !landscapePlayerContainer.isHidden else { return }
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] 从后台返回，退出全屏继续播放")
        isFullScreen = false
        if let indexPath = currentIndexPath {
            exitLandscapeMode(at: indexPath)
        }
        setNeedsStatusBarAppearanceUpdate()
        setNeedsUpdateOfHomeIndicatorAutoHidden()
        topBar.isHidden = false
    }

   private func updateDateTimeLabel() {
        guard currentPage < mediaItems.count else { return }
        let item = mediaItems[currentPage]
        let dateFormatter = DateFormatter()

        // 日期：yyyy-MM-dd
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateLabel.text = dateFormatter.string(from: item.creationDate)

        // 时间：HH:mm:ss
        dateFormatter.dateFormat = "HH:mm:ss"
        timeLabel.text = dateFormatter.string(from: item.creationDate)
    }

    private func pauseAllVideosExceptCurrent() {
        for cell in collectionView.visibleCells {
            guard let previewCell = cell as? MediaPreviewCell,
                  let indexPath = collectionView.indexPath(for: previewCell),
                  let videoView = previewCell.videoPreviewView else { continue }
            if indexPath.item != currentPage {
                videoView.pause()
            }
        }
    }

    private func resetImageZoomOnCurrent() {
        guard let indexPath = currentIndexPath,
              let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell,
              let imageView = cell.imagePreviewView else { return }
        imageView.resetZoom()
    }

    /// 重置指定页面的状态
    private func resetPageState(at page: Int) {
        let indexPath = IndexPath(item: page, section: 0)
        guard let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell else { return }

        // 重置图片缩放
        cell.imagePreviewView?.resetZoom()

        // 重置视频状态
        cell.videoPreviewView?.resetToInitialState()
    }

    /// 重置所有非当前页面的状态
    private func resetAllNonCurrentPages() {
        for cell in collectionView.visibleCells {
            guard let previewCell = cell as? MediaPreviewCell,
                  let indexPath = collectionView.indexPath(for: previewCell),
                  indexPath.item != currentPage else { continue }

            // 重置图片缩放
            previewCell.imagePreviewView?.resetZoom()

            // 重置视频状态
            previewCell.videoPreviewView?.resetToInitialState()
        }
    }

    private var currentIndexPath: IndexPath? {
        IndexPath(item: currentPage, section: 0)
    }

 
}

// MARK: - UICollectionViewDataSource

extension MediaPreviewVC: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        mediaItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: MediaPreviewCell.reuseIdentifier,
            for: indexPath
        ) as? MediaPreviewCell else {
            return UICollectionViewCell()
        }
        let item = mediaItems[indexPath.item]
        cell.configure(with: item)
        cell.videoPreviewView?.onFullScreenToggle = { [weak self] fullScreen in
            self?.handleFullScreenToggle(fullScreen, at: indexPath)
        }
        cell.videoPreviewView?.onBackButtonTapped = { [weak self] in
            self?.backTapped()
        }
        cell.videoPreviewView?.onControlsVisibilityChanged = { [weak self] hidden in
            self?.updateTopBarVisibility(hidden)
        }
        // 设置日期时间
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFormatter.string(from: item.creationDate)
        dateFormatter.dateFormat = "HH:mm:ss"
        let timeStr = dateFormatter.string(from: item.creationDate)
        cell.videoPreviewView?.setLandscapeDateTime(date: dateStr, time: timeStr)

        cell.onSingleTap = { [weak self] in
            self?.toggleControlBars()
        }
        return cell
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension MediaPreviewVC: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        collectionView.bounds.size
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        let page = Int(scrollView.contentOffset.x / scrollView.bounds.width + 0.5)
        if page != currentPage {
            currentPage = page
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        let page = Int(scrollView.contentOffset.x / scrollView.bounds.width + 0.5)
        if page != currentPage {
            currentPage = page
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        // 滑动开始时重置当前页视频：停止播放、显示封面、重置控件
        if let indexPath = currentIndexPath,
           let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell {
            cell.videoPreviewView?.resetToInitialState()
        }
        // 在滑动开始时立即恢复所有非当前页面的状态
        resetAllNonCurrentPages()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // 检测页面切换方向，提前恢复即将离开的页面状态
        let offsetX = scrollView.contentOffset.x
        let pageWidth = scrollView.bounds.width
        guard pageWidth > 0 else { return }

        let currentOffsetPage = Int(offsetX / pageWidth)
        let progress = (offsetX - CGFloat(currentOffsetPage) * pageWidth) / pageWidth

        // 当滑动进度超过 10% 时，恢复即将离开的页面状态
        if abs(progress) > 0.1 {
            let leavingPage = progress > 0 ? currentOffsetPage : currentOffsetPage + 1
            if leavingPage != currentPage && leavingPage >= 0 && leavingPage < mediaItems.count {
                resetPageState(at: leavingPage)
            }
        }
    }
}

// MARK: - Fullscreen / Controls

extension MediaPreviewVC {
    private func toggleControlBars() {
        // topBar 长期显示，不受 tap 影响
        // 此方法保留用于其他控制逻辑（如底部控制栏等）
    }
    
    /// 更新顶部导航栏可见性（跟随播放器控件显示/隐藏）
    private func updateTopBarVisibility(_ hidden: Bool) {
        // 只有在全屏横屏模式下才跟随播放器控件隐藏
        if isFullScreen {
            UIView.animate(withDuration: 0.3) {
                self.topBar.alpha = hidden ? 0 : 1
            }
        }
    }

    /// 处理全屏切换（仅做视图变换，不依赖系统旋转）
    private func handleFullScreenToggle(_ fullScreen: Bool, at indexPath: IndexPath) {
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] handleFullScreenToggle: fullScreen=\(fullScreen), current isFullScreen=\(isFullScreen)")
        
        if isFullScreen == fullScreen {
            JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] handleFullScreenToggle: state not changed, skip")
            return
        }
        
        isFullScreen = fullScreen

        if fullScreen {
            enterLandscapeMode(at: indexPath)
        } else {
            exitLandscapeMode(at: indexPath)
        }

        setNeedsStatusBarAppearanceUpdate()
        setNeedsUpdateOfHomeIndicatorAutoHidden()

        topBar.isHidden = fullScreen
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] handleFullScreenToggle END: topBar.hidden=\(topBar.isHidden)")
    }

    /// 进入全屏模式：提取播放器到独立容器，旋转变换模拟横屏效果
    private func enterLandscapeMode(at indexPath: IndexPath) {
        guard let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell,
              let videoView = cell.videoPreviewView else {
            JLLogManager.logLevel(.ERROR, content: "[MediaPreviewVC] enterLandscapeMode failed: cell or videoView not found at \(indexPath.item)")
            return
        }

        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] enterLandscapeMode START at page \(indexPath.item)")

        landscapeVideoView = videoView
        videoView.removeFromSuperview()
        landscapePlayerContainer.addSubview(videoView)

        // 禁用自动布局，改用手动 bounds/center
        videoView.translatesAutoresizingMaskIntoConstraints = true

        // 强制容器布局，确保 bounds 正确
        landscapePlayerContainer.layoutIfNeeded()
        let containerBounds = landscapePlayerContainer.bounds
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] enterLandscapeMode: containerBounds=\(containerBounds), containerCenter=(\(containerBounds.midX), \(containerBounds.midY))")

        // 先设置 landscape 尺寸的 bounds（宽=容器高, 高=容器宽）
        videoView.bounds = CGRect(x: 0, y: 0, width: containerBounds.height, height: containerBounds.width)
        videoView.center = CGPoint(x: containerBounds.midX, y: containerBounds.midY)
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] enterLandscapeMode: pre-layout bounds=\(videoView.bounds), center=\(videoView.center), frame=\(videoView.frame)")

        // 在 landscape bounds 下先完成 setFullScreen 内部布局（控件会被约束到正确的宽高上）
        videoView.setFullScreen(true, animated: false)
        videoView.layoutIfNeeded()

        // 再 apply 90° 旋转变换
        videoView.transform = CGAffineTransform(rotationAngle: .pi / 2)
        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] enterLandscapeMode: post-transform bounds=\(videoView.bounds), center=\(videoView.center), frame=\(videoView.frame)")

        landscapePlayerContainer.isHidden = false
        collectionView.isHidden = true
        collectionView.isScrollEnabled = false

        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] enterLandscapeMode END")
    }

   /// 退出全屏模式：重置变换，归还播放器到 cell
   private func exitLandscapeMode(at indexPath: IndexPath) {
       guard let videoView = landscapeVideoView else {
           JLLogManager.logLevel(.ERROR, content: "[MediaPreviewVC] exitLandscapeMode failed: landscapeVideoView is nil")
           return
       }

       JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] exitLandscapeMode START at page \(indexPath.item)")

       // 重置变换，恢复自动布局以便 SnapKit 约束生效
       videoView.transform = .identity
       videoView.translatesAutoresizingMaskIntoConstraints = false
       videoView.removeFromSuperview()

        landscapePlayerContainer.isHidden = true
        collectionView.isHidden = false
        collectionView.isScrollEnabled = true
        collectionView.setNeedsLayout()
        collectionView.layoutIfNeeded()

       if let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell {
           cell.contentView.addSubview(videoView)
           videoView.snp.remakeConstraints { make in
               make.edges.equalToSuperview()
           }
           cell.videoPreviewView = videoView
           JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] exitLandscapeMode: returned videoView to cell \(indexPath.item)")
       } else {
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
            collectionView.layoutIfNeeded()
            if let cell = collectionView.cellForItem(at: indexPath) as? MediaPreviewCell {
                cell.contentView.addSubview(videoView)
                videoView.snp.remakeConstraints { make in
                    make.edges.equalToSuperview()
                }
                cell.videoPreviewView = videoView
                JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] exitLandscapeMode: scrolled and returned videoView to cell \(indexPath.item)")
            } else {
                JLLogManager.logLevel(.ERROR, content: "[MediaPreviewVC] exitLandscapeMode: cell not found at \(indexPath.item), videoView lost!")
            }
       }

       landscapeVideoView = nil
       videoView.setFullScreen(false, animated: true)

        JLLogManager.logLevel(.DEBUG, content: "[MediaPreviewVC] exitLandscapeMode END")
    }

 
}

// MARK: - MediaPreviewCell

private class MediaPreviewCell: UICollectionViewCell {
    static let reuseIdentifier = "MediaPreviewCell"

    private(set) var imagePreviewView: ImagePreviewView?
    var videoPreviewView: VideoPreviewView?

    var onSingleTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        tap.numberOfTapsRequired = 1
        contentView.addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: AlbumMediaItem) {
        contentView.subviews.forEach { $0.removeFromSuperview() }
        imagePreviewView = nil
        videoPreviewView = nil

        contentView.backgroundColor = .black

        switch item.mediaType {
        case .image:
            let preview = ImagePreviewView()
            if !item.filePath.isEmpty {
                preview.loadImage(from: URL(fileURLWithPath: item.filePath))
            }
            contentView.addSubview(preview)
            preview.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
            imagePreviewView = preview

        case .video:
            let preview = VideoPreviewView()
            contentView.addSubview(preview)
            preview.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
            videoPreviewView = preview
            // 加载视频文件
            if !item.filePath.isEmpty {
                preview.loadVideo(from: item.filePath)
            }

        default:
            break
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imagePreviewView?.resetZoom()
        videoPreviewView?.pause()
        imagePreviewView = nil
        videoPreviewView = nil
    }

    @objc private func handleSingleTap() {
        onSingleTap?()
    }
}
