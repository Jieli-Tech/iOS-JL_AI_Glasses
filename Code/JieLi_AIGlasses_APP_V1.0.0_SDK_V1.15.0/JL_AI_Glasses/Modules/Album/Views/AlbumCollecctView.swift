//
//  AlbumCollecctView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import SnapKit
import UIKit

/// 相册收藏视图
class AlbumCollecctView: BaseView {

    // MARK: - 回调

    /// 点击单元格回调
    var onItemTapped: ((AlbumMediaItem) -> Void)?

    /// 编辑模式下选中数量变化回调
    var onSelectionChanged: ((Int) -> Void)?

    // MARK: - 子视图

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 16, right: 16)

        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.delegate = self
        cv.dataSource = self
        cv.prefetchDataSource = self
        cv.register(AlbumCollectCell.self, forCellWithReuseIdentifier: AlbumCollectCell.reuseIdentifier)
        cv.register(AlbumCollectHeaderView.self,
                    forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                    withReuseIdentifier: AlbumCollectHeaderView.reuseIdentifier)
        cv.allowsMultipleSelection = false
        cv.showsVerticalScrollIndicator = false
        return cv
    }()

    /// 局部加载遮罩：只覆盖当前列表，避免全局 HUD 跟随页面切换展示
    private let loadingView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#FFFFFF", alpha: 0.6)
        view.isHidden = true
        return view
    }()

    private let loadingCard: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#FFFFFF")
        view.layer.cornerRadius = 12
        return view
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.color = UIColor.eHex("#3D9AFF")
        indicator.hidesWhenStopped = true
        return indicator
    }()

    private let loadingLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.loading()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.5)
        return lab
    }()

    private let loadingStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        return stack
    }()

    // MARK: - 属性

    /// 数据源
    private var sections: [AlbumMediaDisplaySection] = []

    /// 每行显示的数量
    var itemsPerRow: Int = 4 {
        didSet {
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    /// 是否处于编辑模式
    var isEditing: Bool = false {
        didSet {
            if !isEditing {
                selectedItemIds.removeAll()
            }
            collectionView.allowsMultipleSelection = isEditing
            collectionView.reloadData()
        }
    }

    /// 编辑模式下已选中的项 ID 集合
    var selectedItemIds: Set<String> = []

    /// 获取当前选中的媒体项列表
    func getSelectedItems() -> [AlbumMediaItem] {
        var result: [AlbumMediaItem] = []
        for section in sections {
            for displayItem in section.items where selectedItemIds.contains(displayItem.id) {
                result.append(displayItem.item)
            }
        }
        return result
    }

    /// 全选当前所有项
    func selectAllItems() {
        var allIds: Set<String> = []
        for section in sections {
            for displayItem in section.items {
                allIds.insert(displayItem.id)
            }
        }
        selectedItemIds = allIds
        collectionView.reloadData()
        onSelectionChanged?(selectedItemIds.count)
    }

    /// 取消全选
    func deselectAllItems() {
        selectedItemIds.removeAll()
        collectionView.reloadData()
        onSelectionChanged?(0)
    }

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        setupUI()
    }

    // MARK: - UI 设置

    private func setupUI() {
        backgroundColor = .clear

        addSubview(collectionView)
        addSubview(loadingView)

        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        loadingStack.addArrangedSubview(loadingIndicator)
        loadingStack.addArrangedSubview(loadingLab)
        loadingView.addSubview(loadingCard)
        loadingCard.addSubview(loadingStack)

        loadingView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        loadingStack.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }

        loadingCard.snp.makeConstraints { make in
            make.top.equalTo(loadingStack.snp.top).offset(-14)
            make.bottom.equalTo(loadingStack.snp.bottom).offset(14)
            make.left.equalTo(loadingStack.snp.left).offset(-18)
            make.right.equalTo(loadingStack.snp.right).offset(18)
        }
    }

    // MARK: - 公共方法

    /// 设置数据
    func setData(_ sections: [AlbumMediaDisplaySection]) {
        self.sections = sections
        collectionView.reloadData()
    }

    /// 设置加载状态：遮罩只覆盖当前列表，页面切换时不会跟随展示
    func setLoading(_ isLoading: Bool) {
        loadingView.isHidden = !isLoading
        if isLoading {
            loadingIndicator.startAnimating()
        } else {
            loadingIndicator.stopAnimating()
        }
    }

    /// 更新单个项目
    func updateItem(_ item: AlbumMediaDisplayItem, at indexPath: IndexPath) {
        guard indexPath.section < sections.count,
              indexPath.item < sections[indexPath.section].items.count else { return }
        collectionView.reloadItems(at: [indexPath])
    }

    /// 删除项目
    func deleteItems(at indexPaths: [IndexPath]) {
        collectionView.deleteItems(at: indexPaths)
    }

    // MARK: - 日期格式化

    /// 根据日期格式化显示
    /// - 当前年份：MM-dd
    /// - 非当前年份：yyyy-MM-dd
    private func formatDateForDisplay(_ date: Date) -> String {
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: Date())
        let dateYear = calendar.component(.year, from: date)

        let formatter = DateFormatter()
        if dateYear == currentYear {
            formatter.dateFormat = "MM-dd"
        } else {
            formatter.dateFormat = "yyyy-MM-dd"
        }
        return formatter.string(from: date)
    }
}

// MARK: - UICollectionViewDataSource

extension AlbumCollecctView: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return sections.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return sections[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: AlbumCollectCell.reuseIdentifier, for: indexPath) as? AlbumCollectCell else {
            return UICollectionViewCell()
        }

        let displayItem = sections[indexPath.section].items[indexPath.item]
        cell.configure(with: displayItem)
        cell.isEditing = isEditing
        cell.isItemSelected = selectedItemIds.contains(displayItem.id)

        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        if kind == UICollectionView.elementKindSectionHeader {
            guard let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: AlbumCollectHeaderView.reuseIdentifier, for: indexPath) as? AlbumCollectHeaderView else {
                return UICollectionReusableView()
            }
            let section = sections[indexPath.section]
            let displayDate = formatDateForDisplay(section.sortDate)
            header.setTitle(displayDate)
            return header
        }
        return UICollectionReusableView()
    }
}

// MARK: - UICollectionViewDataSourcePrefetching

extension AlbumCollecctView: UICollectionViewDataSourcePrefetching {

    /// 预取即将显示的缩略图（缓存管理器内部去重，不会重复加载）
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            guard indexPath.section < sections.count,
                  indexPath.item < sections[indexPath.section].items.count else { continue }
            let displayItem = sections[indexPath.section].items[indexPath.item]
            guard displayItem.thumbnail == nil else { continue }
            AlbumMediaCacheManager.shared.loadThumbnail(for: displayItem.item) { _ in }
        }
    }
}

// MARK: - UICollectionViewDelegate

extension AlbumCollecctView: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let displayItem = sections[indexPath.section].items[indexPath.item]

        if isEditing {
            let id = displayItem.id
            if selectedItemIds.contains(id) {
                selectedItemIds.remove(id)
            } else {
                selectedItemIds.insert(id)
            }
            onSelectionChanged?(selectedItemIds.count)
            collectionView.reloadItems(at: [indexPath])
        } else {
            onItemTapped?(displayItem.item)
            // 非编辑模式下点击是「打开预览」，不保留选中态，
            // 避免返回后 cell 仍被标记为已选中
            collectionView.deselectItem(at: indexPath, animated: false)
        }
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension AlbumCollecctView: UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let spacing: CGFloat = 4
        let inset: CGFloat = 16
        let totalSpacing = spacing * CGFloat(itemsPerRow - 1)
        let availableWidth = collectionView.bounds.width - (inset * 2) - totalSpacing
        let itemWidth = availableWidth / CGFloat(itemsPerRow)
        return CGSize(width: itemWidth, height: itemWidth)
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        return CGSize(width: collectionView.bounds.width, height: 44)
    }
}

// MARK: - AlbumCollectHeaderView

/// 分组头部视图
class AlbumCollectHeaderView: UICollectionReusableView {

    static let reuseIdentifier = "AlbumCollectHeaderView"

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        label.textColor = UIColor.eHex("#333333")
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.centerY.equalToSuperview()
        }
    }

    func setTitle(_ title: String) {
        titleLabel.text = title
    }
}
