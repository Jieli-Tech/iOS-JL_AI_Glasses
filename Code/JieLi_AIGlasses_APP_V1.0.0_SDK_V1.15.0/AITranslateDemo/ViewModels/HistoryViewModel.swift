
//
//  HistoryViewModel.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI
import Combine

/// 翻译历史 ViewModel
///
/// 职责：
/// - 持有 TranslationRecordManager 单例，管理记录列表
/// - 监听 `.translationRecordDidSave` 通知自动刷新
/// - 管理搜索、批量删除、编辑模式
class HistoryViewModel: ObservableObject {

    // MARK: - Published Properties

    /// 当前展示的记录列表（已按时间倒序）
    @Published var records: [TranslationRecord] = []

    /// 搜索关键词
    @Published var searchText: String = ""

    /// 是否处于编辑模式
    @Published var isEditing: Bool = false

    /// 批量选中的记录 ID 集合
    @Published var selectedIds: Set<Int64> = []

    /// 是否正在加载
    @Published var isLoading: Bool = false

    /// 是否展示清空确认弹窗
    @Published var showDeleteConfirm: Bool = false

    // MARK: - Private

    private let manager = TranslationRecordManager.shared
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init() {
        // 监听通知：新记录保存时自动刷新
        NotificationCenter.default.publisher(for: .translationRecordDidSave)
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshRecords()
            }
            .store(in: &cancellables)

        // 搜索关键词去抖
        $searchText
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .removeDuplicates()
            .sink { [weak self] keyword in
                self?.search(keyword: keyword)
            }
            .store(in: &cancellables)

        // 初始加载
        refreshRecords()
    }

    // MARK: - Public Methods

    /// 刷新记录列表（从 DB 拉取最新数据）
    func refreshRecords() {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let results: [TranslationRecord]
            if self.searchText.isEmpty {
                results = self.manager.queryAll()
            } else {
                results = self.manager.search(keyword: self.searchText)
            }
            DispatchQueue.main.async {
                self.records = results
                self.isLoading = false
            }
        }
    }

    /// 根据关键词搜索
    func search(keyword: String) {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let results: [TranslationRecord]
            if keyword.isEmpty {
                results = self.manager.queryAll()
            } else {
                results = self.manager.search(keyword: keyword)
            }
            DispatchQueue.main.async {
                self.records = results
                self.isLoading = false
            }
        }
    }

    /// 进入编辑模式
    func startEditing() {
        isEditing = true
        selectedIds = []
    }

    /// 退出编辑模式
    func cancelEditing() {
        isEditing = false
        selectedIds = []
    }

    /// 切换某个记录的选中状态
    func toggleSelection(_ id: Int64) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    /// 全选 / 取消全选
    func toggleSelectAll() {
        if selectedIds.count == records.count {
            selectedIds = []
        } else {
            selectedIds = Set(records.map(\.id))
        }
    }

    /// 是否已全选
    var isAllSelected: Bool {
        guard !records.isEmpty else { return false }
        return selectedIds.count == records.count
    }

    /// 批量删除已选记录
    func deleteSelected() {
        guard !selectedIds.isEmpty else { return }
        let idsToDelete = Array(selectedIds)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.manager.delete(ids: idsToDelete)
            DispatchQueue.main.async {
                self.cancelEditing()
                self.refreshRecords()
            }
        }
    }

    /// 删除单条记录
    func deleteSingle(_ id: Int64) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.manager.delete(ids: [id])
            DispatchQueue.main.async {
                self.refreshRecords()
            }
        }
    }
}
