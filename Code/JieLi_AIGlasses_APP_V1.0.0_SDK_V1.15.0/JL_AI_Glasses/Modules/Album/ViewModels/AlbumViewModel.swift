//
//  AlbumViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxCocoa
import RxSwift
import UIKit

// MARK: - 相册视图模型
/// 职责说明：
/// 1. 管理相册数据的加载、筛选和展示
/// 2. 处理用户交互（点击、筛选、导入等）
/// 3. 协调 View 和 Service 之间的数据流转
/// 4. 负责视频缩略图和时长的预加载
class AlbumViewModel {

    // MARK: - 输入
    struct Input {
        /// 视图加载触发 - 触发时机：viewDidLoad
        let viewDidLoad: Observable<Void>
        /// 刷新触发 - 触发时机：用户下拉刷新或导入完成后
        let refreshTrigger: Observable<Void>
        /// 媒体类型筛选 - 触发时机：用户点击筛选按钮（全部/图片/视频）
        let mediaTypeFilter: Observable<AlbumMediaType>
        /// 选择文件触发 - 触发时机：用户点击导入按钮
        let selectFileTrigger: Observable<Void>
        /// 导入文件URL - 触发时机：用户从文件选择器选择文件后
        let importFileURLs: Observable<[URL]>
        /// 点击媒体项 - 触发时机：用户点击某个媒体项
        let itemTapped: Observable<AlbumMediaItem>
        /// 冲突处理结果 - 触发时机：用户在冲突弹窗选择后
        let conflictResolution: Observable<ImportConflictResolution>
    }

    // MARK: - 输出
    struct Output {
        /// 媒体数据分组 - 按日期分组后的数据，用于展示网格
        let sections: Driver<[AlbumMediaSection]>
        /// 展示用分组数据（带预加载的缩略图）
        let displaySections: Driver<[AlbumMediaDisplaySection]>
        /// 当前筛选类型 - 用于更新筛选按钮状态
        let currentFilterType: Driver<AlbumMediaType>
        /// 是否正在加载 - 用于显示/隐藏加载指示器
        let isLoading: Driver<Bool>
        /// 导入状态 - 用于显示导入进度和结果
        let importState: Driver<AlbumImportState>
        /// 错误信息 - 用于显示错误提示
        let error: Driver<AlbumError>
        /// 是否显示空视图 - 没有数据时显示空状态
        let showEmptyView: Driver<Bool>
        /// 图片数量 - 用于显示统计信息
        let imageCount: Driver<Int>
        /// 视频数量 - 用于显示统计信息
        let videoCount: Driver<Int>
        /// 导航到媒体预览 - 用于跳转到预览页面
        let navigateToPreview: Driver<AlbumMediaItem>
        /// 显示文件选择器 - 用于打开系统文件选择器
        let showFilePicker: Driver<Void>
        /// 显示文件冲突弹窗 - 用于询问用户如何处理冲突
        let showConflictAlert: Driver<[String]>
    }

    // MARK: - 属性
    private let disposeBag = DisposeBag()
    private let mediaService: AlbumMediaServiceProtocol

    /// 数据源 - 存储所有媒体数据
    private let dataSourceRelay = BehaviorRelay<AlbumDataSource>(value: AlbumDataSource(sections: []))
    /// 展示用数据（带预加载的缩略图）
    private let displaySectionsRelay = BehaviorRelay<[AlbumMediaDisplaySection]>(value: [])
    /// 当前筛选类型
    private let filterTypeRelay = BehaviorRelay<AlbumMediaType>(value: .all)
    /// 加载状态
    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    /// 导入状态
    private let importStateRelay = BehaviorRelay<AlbumImportState>(value: .idle)
    /// 错误信息
    private let errorRelay = PublishRelay<AlbumError>()
    /// 导航到预览
    private let navigateToPreviewRelay = PublishRelay<AlbumMediaItem>()
    /// 显示文件选择器
    private let showFilePickerRelay = PublishRelay<Void>()
    /// 显示文件冲突弹窗
    private let showConflictAlertRelay = PublishRelay<[String]>()
    /// 内部刷新触发器
    private let refreshRelay = PublishRelay<Void>()
    /// 待导入的文件URL（用于冲突处理）
    private var pendingImportURLs: [URL] = []
    /// 收藏 ID 集合
    private let favoriteIdsRelay = BehaviorRelay<Set<String>>(value: [])
    /// 收藏变更通知
    private let favoriteChangedRelay = PublishRelay<Void>()

    // MARK: - 初始化
    init(mediaService: AlbumMediaServiceProtocol = AlbumMediaService.shared) {
        self.mediaService = mediaService
        loadFavoriteIds()
        migrateLegacyFavoritesIfNeeded()
    }

    // MARK: - 转换
    func transform(input: Input) -> Output {

        // MARK: 1. 加载媒体文件
        // 触发时机：viewDidLoad 或 refreshTrigger
        // 做的事：从 AlbumMediaService 加载媒体文件列表
        // 成功：更新数据源，显示数据
        // 失败：发送错误事件
        let loadTrigger = Observable.merge(input.viewDidLoad, input.refreshTrigger, refreshRelay.asObservable())

        loadTrigger
            .do(onNext: { [weak self] in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] _ -> Observable<AlbumOperationResult<[AlbumMediaItem]>> in
                guard let self = self else { return Observable.just(.failure(.unknown)) }
                return self.mediaService.loadMediaFiles()
            }
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                self.isLoadingRelay.accept(false)

                switch result {
                case .success(let items):
                    self.updateDataSource(with: items)
                    self.displaySectionsRelay.accept(self.buildDisplaySectionsFromMemory())
                case .failure(let error):
                    self.errorRelay.accept(error)
                }
            })
            .disposed(by: disposeBag)

        // MARK: 2. 筛选类型变化
        // 触发时机：用户点击筛选按钮
        // 做的事：更新当前筛选类型
        // 结果：自动触发 sections 的重新计算，View 会更新显示
       input.mediaTypeFilter
           .bind(to: filterTypeRelay)
           .disposed(by: disposeBag)

        // 筛选类型变化时重建 displaySectionsRelay 以更新 View 显示
        // 只读取内存缓存，不做磁盘 I/O：未命中的缩略图由 Cell 显示时按需异步加载
        filterTypeRelay
            .skip(1)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self else { return }
                self.displaySectionsRelay.accept(self.buildDisplaySectionsFromMemory())
            })
            .disposed(by: disposeBag)

       // MARK: 3. 选择文件导入
        // 触发时机：用户点击导入按钮
        // 做的事：通知 View 显示文件选择器
        input.selectFileTrigger
            .bind(to: showFilePickerRelay)
            .disposed(by: disposeBag)

        // MARK: 4. 导入文件
        // 触发时机：用户从文件选择器选择文件后
        // 做的事：立即显示传输中状态，检查冲突后导入文件
        // 成功：发送导入完成状态，自动刷新数据
        // 失败：发送错误事件
        input.importFileURLs
            .subscribe(onNext: { [weak self] urls in
                guard let self = self else { return }

                // 立即显示传输中状态，让用户明确感知到文件正在处理
                self.importStateRelay.accept(.importing(current: 0, total: urls.count))

                // 检查文件冲突
                let conflicts = self.mediaService.checkConflicts(for: urls)

                if conflicts.isEmpty {
                    // 没有冲突，直接导入
                    self.importFiles(urls: urls, resolution: nil)
                } else {
                    // 有冲突，保存待导入文件并弹出冲突弹窗
                    self.pendingImportURLs = urls
                    self.showConflictAlertRelay.accept(conflicts)
                    // 冲突弹窗期间恢复空闲状态
                    self.importStateRelay.accept(.idle)
                }
            })
            .disposed(by: disposeBag)

        // MARK: 4.1 处理冲突解决结果
        // 触发时机：用户在冲突弹窗选择后
        // 做的事：立即显示传输中状态，根据用户选择导入文件
        input.conflictResolution
            .subscribe(onNext: { [weak self] resolution in
                guard let self = self else { return }
                let urls = self.pendingImportURLs
                self.pendingImportURLs = []

                // 立即显示传输中状态
                self.importStateRelay.accept(.importing(current: 0, total: urls.count))
                self.importFiles(urls: urls, resolution: resolution)
            })
            .disposed(by: disposeBag)

        // MARK: 5. 点击媒体项
        // 触发时机：用户点击某个媒体项
        // 做的事：导航到预览页面
        input.itemTapped
            .subscribe(onNext: { [weak self] item in
                self?.navigateToPreviewRelay.accept(item)
            })
            .disposed(by: disposeBag)

        // MARK: 组合输出
        // 根据数据源、筛选类型和收藏 ID 计算要显示的 sections
        let sections = Observable
            .combineLatest(dataSourceRelay, filterTypeRelay, favoriteIdsRelay) { dataSource, filterType, favoriteIds -> [AlbumMediaSection] in
                return dataSource.filtered(by: filterType, favoriteIds: favoriteIds)
            }
            .asDriver(onErrorJustReturn: [])

        // 根据 sections 是否为空决定是否显示空视图
        let showEmptyView = sections
            .map { $0.isEmpty }
            .asDriver(onErrorJustReturn: true)

        // 从数据源获取图片数量
        let imageCount = dataSourceRelay
            .map { $0.imageCount }
            .asDriver(onErrorJustReturn: 0)

        // 从数据源获取视频数量
        let videoCount = dataSourceRelay
            .map { $0.videoCount }
            .asDriver(onErrorJustReturn: 0)

        return Output(
            sections: sections,
            displaySections: displaySectionsRelay.asDriver(onErrorJustReturn: []),
            currentFilterType: filterTypeRelay.asDriver(),
            isLoading: isLoadingRelay.asDriver(),
            importState: importStateRelay.asDriver(onErrorJustReturn: .idle),
            error: errorRelay.asDriver(onErrorJustReturn: .unknown),
            showEmptyView: showEmptyView,
            imageCount: imageCount,
            videoCount: videoCount,
            navigateToPreview: navigateToPreviewRelay.asDriver(onErrorJustReturn: AlbumMediaItem(
                id: "", fileName: "", filePath: "", thumbnailPath: nil, mediaType: .image, fileSize: 0, duration: nil, creationDate: Date(), modificationDate: Date(), width: nil, height: nil, isFromDevice: false
            )),
            showFilePicker: showFilePickerRelay.asDriver(onErrorJustReturn: ()),
            showConflictAlert: showConflictAlertRelay.asDriver(onErrorJustReturn: [])
        )
    }

    // MARK: - 内部方法

    /// 导入文件
    /// - Parameters:
    ///   - urls: 要导入的文件URL列表
    ///   - resolution: 冲突处理策略
    private func importFiles(urls: [URL], resolution: ImportConflictResolution?) {
        mediaService.importFiles(from: urls, conflictResolution: resolution)
            .subscribe(onNext: { [weak self] state in
                self?.importStateRelay.accept(state)
                // 导入完成后刷新数据
                if case .completed = state {
                    self?.refreshData()
                }
            })
            .disposed(by: disposeBag)
    }

    /// 更新数据源
    /// - Parameter items: 媒体项列表
    private func updateDataSource(with items: [AlbumMediaItem]) {
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] updateDataSource 被调用，items.count = \(items.count)")

        let formatter = DateFormatter()
        formatter.dateFormat = "M-d"

        // 按日期分组
        let grouped = Dictionary(grouping: items) { item -> String in
            return formatter.string(from: item.creationDate)
        }

        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 按日期分组完成，共 \(grouped.count) 组")

        // 创建分组数据
        var sections: [AlbumMediaSection] = grouped.map { date, items in
            let sortDate = items.map { $0.creationDate }.max() ?? Date()
            return AlbumMediaSection(
                date: date,
                items: items.sorted { $0.creationDate > $1.creationDate },
                sortDate: sortDate
            )
        }

        // 按日期降序排序
        sections.sort { $0.sortDate > $1.sortDate }

        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 创建 sections 完成，共 \(sections.count) 个 section")

        dataSourceRelay.accept(AlbumDataSource(sections: sections))
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] dataSourceRelay 已接受新数据")

        // 清理已不存在文件对应的收藏记录
        pruneOrphanFavorites(existingIds: Set(items.map { $0.id }))
    }

    /// 清理孤儿收藏记录
    /// 媒体项以文件名为 id，历史版本删除文件时未同步清理收藏，
    /// 会留下指向已删除文件的记录；此处按当前实际文件集合收敛，
    /// 避免重新导入同名文件后被误判为已收藏。
    /// - Parameter existingIds: 当前实际存在的媒体项 id 集合
    private func pruneOrphanFavorites(existingIds: Set<String>) {
        let favorites = favoriteIdsRelay.value
        guard !favorites.isEmpty else { return }
        let orphans = favorites.subtracting(existingIds)
        guard !orphans.isEmpty else { return }
        let cleaned = favorites.intersection(existingIds)
        favoriteIdsRelay.accept(cleaned)
        saveFavoriteIds(cleaned)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 清理孤儿收藏 \(orphans.count) 条，剩余 \(cleaned.count) 条")
    }

    /// 使用内存中的缩略图构建展示数据（无磁盘 I/O，主线程可安全调用）
    /// 未命中的缩略图不在此处理，由 Cell 显示时按需异步加载，
    /// 避免相册文件多时切换筛选标签一次性解码大量图片导致卡顿。
    private func buildDisplaySectionsFromMemory() -> [AlbumMediaDisplaySection] {
        let cacheManager = AlbumMediaCacheManager.shared
        let sections = dataSourceRelay.value.filtered(by: filterTypeRelay.value, favoriteIds: favoriteIdsRelay.value)

        return sections.map { section in
            let displayItems = section.items.map { item -> AlbumMediaDisplayItem in
                var displayItem = AlbumMediaDisplayItem(item: item)
                displayItem.thumbnail = cacheManager.memoryThumbnail(for: item.id)
                return displayItem
            }
            return AlbumMediaDisplaySection(
                date: section.date,
                items: displayItems,
                sortDate: section.sortDate
            )
        }
    }

    /// 刷新数据
    private func refreshData() {
        refreshRelay.accept(())
    }

    // MARK: - 公共方法

    /// 是否有导入任务进行中
    var isImporting: Bool {
        if case .importing = importStateRelay.value {
            return true
        }
        return false
    }

    /// 取消当前导入
    func cancelImport() {
        mediaService.cancelImport()
    }

    /// 根据 ID 获取媒体项
    /// - Parameter id: 媒体项 ID
    /// - Returns: 媒体项
    func getMediaItem(by id: String) -> AlbumMediaItem? {
        return dataSourceRelay.value.allItems.first { $0.id == id }
    }

    /// 获取所有媒体项
    /// - Returns: 所有媒体项
    func getAllMediaItems() -> [AlbumMediaItem] {
        return dataSourceRelay.value.allItems
    }

    /// 获取当前筛选类型下的媒体项
    /// - Returns: 筛选后的媒体项列表（按日期降序）
    func getFilteredMediaItems() -> [AlbumMediaItem] {
        let sections = dataSourceRelay.value.filtered(by: filterTypeRelay.value, favoriteIds: favoriteIdsRelay.value)
        return sections.flatMap { $0.items }
    }

    // MARK: - 收藏管理

    /// 切换收藏状态
    /// - Parameter itemId: 媒体项 ID
    /// - Returns: 切换后的收藏状态
    @discardableResult
    func toggleFavorite(itemId: String) -> Bool {
        var favorites = favoriteIdsRelay.value
        let isFav: Bool
        if favorites.contains(itemId) {
            favorites.remove(itemId)
            isFav = false
        } else {
            favorites.insert(itemId)
            isFav = true
        }
        favoriteIdsRelay.accept(favorites)
        saveFavoriteIds(favorites)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 收藏状态变更: id=\(itemId), isFavorite=\(isFav)")
        // 如果当前筛选是收藏，需要刷新展示
        if filterTypeRelay.value == .favorite {
            refreshDisplaySections()
        }
        return isFav
    }

    /// 判断是否已收藏
    /// - Parameter itemId: 媒体项 ID
    /// - Returns: 是否已收藏
    func isFavorite(itemId: String) -> Bool {
        return favoriteIdsRelay.value.contains(itemId)
    }

    // MARK: - 编辑操作

    /// 批量删除媒体项
    /// - Parameters:
    ///   - ids: 要删除的媒体项 ID 列表
    ///   - completion: 完成回调
    func deleteMediaItems(_ ids: [String], completion: @escaping (AlbumOperationResult<Void>) -> Void) {
        mediaService.deleteMediaItems(with: ids)
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                switch result {
                case .success:
                    // 从数据源中移除已删除的项
                    var dataSource = self.dataSourceRelay.value
                    dataSource.removeItems(with: ids)
                    self.dataSourceRelay.accept(dataSource)
                    // 同步清理收藏记录：媒体项以文件名为 id，若不清理，
                    // 重新导入同名文件会命中旧记录而错误显示为已收藏
                    var favorites = self.favoriteIdsRelay.value
                    for id in ids {
                        favorites.remove(id)
                    }
                    self.favoriteIdsRelay.accept(favorites)
                    self.saveFavoriteIds(favorites)
                    // 刷新展示
                    self.refreshDisplaySections()
                    // 清理已缓存的缩略图
                    for id in ids {
                        AlbumMediaCacheManager.shared.removeCache(for: id)
                    }
                case .failure:
                    break
                }
                completion(result)
            })
            .disposed(by: disposeBag)
    }

    /// 批量取消收藏
    /// - Parameter ids: 要取消收藏的媒体项 ID 列表
    func batchRemoveFavorites(_ ids: [String]) {
        var favorites = favoriteIdsRelay.value
        for id in ids {
            favorites.remove(id)
        }
        favoriteIdsRelay.accept(favorites)
        saveFavoriteIds(favorites)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 批量取消收藏: \(ids.count) 条")
        if filterTypeRelay.value == .favorite {
            refreshDisplaySections()
        }
    }

    /// 批量添加收藏
    /// - Parameter ids: 要添加收藏的媒体项 ID 列表
    func batchAddFavorites(_ ids: [String]) {
        var favorites = favoriteIdsRelay.value
        for id in ids {
            favorites.insert(id)
        }
        favoriteIdsRelay.accept(favorites)
        saveFavoriteIds(favorites)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 批量添加收藏: \(ids.count) 条")
        if filterTypeRelay.value == .favorite {
            refreshDisplaySections()
        }
    }

    /// 获取收藏数量
    var favoriteCount: Int {
        return favoriteIdsRelay.value.count
    }

    // MARK: - 收藏持久化

    private var favoriteUserDefaultsKey: String {
        let userId = currentUserId
        return "AlbumFavoriteIds_\(userId)"
    }

    /// 当前登录用户 ID
    /// 统一使用 DeviceDatabaseManager 的登录态（由 TokenManager 在登录/登出时写入），
    /// 避免依赖 JWT 解析：本工程的 accessToken 为普通串，JWT 解析会恒为 nil 而落到 0
    private var currentUserId: Int64 {
        return DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    private func loadFavoriteIds() {
        // 当前用户没有收藏数据时同样要清空，否则切换账号/登出后
        // 会残留上一个账号的收藏内容
        let ids: Set<String>
        if let data = UserDefaults.standard.data(forKey: favoriteUserDefaultsKey),
           let decoded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            ids = decoded
        } else {
            ids = []
        }
        favoriteIdsRelay.accept(ids)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 加载收藏数据: \(ids.count) 条")
    }

    /// 迁移历史收藏数据
    /// 早期版本用 JWT 解析用户 ID 会恒为 0，导致收藏统一落在 `AlbumFavoriteIds_0`。
    /// 这里在首次加载时把该桶的数据并入当前真实用户，避免升级后收藏丢失。
    private func migrateLegacyFavoritesIfNeeded() {
        let legacyKey = "AlbumFavoriteIds_0"
        let currentKey = favoriteUserDefaultsKey
        guard currentKey != legacyKey else { return }
        guard let legacyData = UserDefaults.standard.data(forKey: legacyKey),
              let legacyIds = try? JSONDecoder().decode(Set<String>.self, from: legacyData),
              !legacyIds.isEmpty else { return }

        var merged = favoriteIdsRelay.value
        let before = merged.count
        merged.formUnion(legacyIds)
        favoriteIdsRelay.accept(merged)
        saveFavoriteIds(merged)
        UserDefaults.standard.removeObject(forKey: legacyKey)
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 迁移历史收藏: 原有 \(before) 条 + 历史 \(legacyIds.count) 条 -> \(merged.count) 条")
    }

    private func saveFavoriteIds(_ ids: Set<String>) {
        if let data = try? JSONEncoder().encode(ids) {
            UserDefaults.standard.set(data, forKey: favoriteUserDefaultsKey)
            UserDefaults.standard.synchronize()
        }
    }

    /// 用户切换时重置状态
    func resetForUserChange() {
        isLoadingRelay.accept(false)
        // 重新加载当前用户的收藏数据（登录完成后 userId 才可用，需在此补一次迁移）
        loadFavoriteIds()
        migrateLegacyFavoritesIfNeeded()
        // 重置筛选为「全部」
        filterTypeRelay.accept(.all)
        // 清空旧用户数据源
        dataSourceRelay.accept(AlbumDataSource(sections: []))
        displaySectionsRelay.accept([])
        JLLogManager.logLevel(.DEBUG, content: "[AlbumViewModel] 用户变更，状态已重置")
    }

    /// 刷新展示数据（筛选变更时调用）
    private func refreshDisplaySections() {
        displaySectionsRelay.accept(buildDisplaySectionsFromMemory())
    }
}
