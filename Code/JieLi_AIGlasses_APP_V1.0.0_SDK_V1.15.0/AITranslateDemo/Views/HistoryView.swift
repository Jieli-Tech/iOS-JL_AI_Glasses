//
//  HistoryView.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI

/// 翻译历史记录列表
///
/// 功能：
/// - 展示所有翻译记录（按时间倒序）
/// - 搜索过滤（原文/译文关键词）
/// - 编辑模式批量删除
/// - 点击跳转回顾详情
/// - 下拉刷新
struct HistoryView: View {
    @EnvironmentObject var viewModel: HistoryViewModel

    var body: some View {
        VStack(spacing: 0) {
            // 搜索栏
            searchBar

            // 内容区
            ZStack {
                if viewModel.records.isEmpty && !viewModel.isLoading {
                    emptyState
                } else {
                    recordList
                }
            }
        }
        .background(DesignTokens.Colors.bg)
        .onAppear {
            viewModel.refreshRecords()
        }
    }

    // MARK: - 搜索栏

    private var searchBar: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(DesignTokens.Colors.muted)
                .font(.system(size: DesignTokens.FontSize.body))

            TextField("搜索原文或译文", text: $viewModel.searchText)
                .font(.system(size: DesignTokens.FontSize.body))
                .foregroundColor(DesignTokens.Colors.fg)
                .autocapitalization(.none)
                .disableAutocorrection(true)

            if !viewModel.searchText.isEmpty {
                Button(action: { viewModel.searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(DesignTokens.Colors.muted)
                        .font(.system(size: DesignTokens.FontSize.body))
                }
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.Radius.medium)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.sm)
    }

    // MARK: - 空状态

    private var emptyState: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Spacer()

            Image(systemName: "clock")
                .font(.system(size: DesignTokens.IconSize.placeholder))
                .foregroundColor(DesignTokens.Colors.border)

            Text(viewModel.searchText.isEmpty ? "暂无翻译记录" : "未找到匹配的记录")
                .font(.system(size: DesignTokens.FontSize.placeholderTitle, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.fg)

            Text(viewModel.searchText.isEmpty
                 ? "开始翻译后，记录将自动保存于此"
                 : "尝试更换关键词搜索")
                .font(.system(size: DesignTokens.FontSize.bodySmall))
                .foregroundColor(DesignTokens.Colors.muted)
                .multilineTextAlignment(.center)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 记录列表

    private var recordList: some View {
        List {
            ForEach(viewModel.records) { record in
                recordRow(record)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(DesignTokens.Colors.bg)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            viewModel.deleteSingle(record.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
            }

            // 底部空间
            if viewModel.isEditing {
                Color.clear
                    .frame(height: 60)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.plain)
        .refreshable {
            viewModel.refreshRecords()
        }
        .overlay(alignment: .bottom) {
            // 编辑模式工具栏
            if viewModel.isEditing {
                editToolbar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.isEditing)
    }

    // MARK: - 单条记录行

    private func recordRow(_ record: TranslationRecord) -> some View {
        HStack(spacing: 0) {
            // 编辑模式下的选择框
            if viewModel.isEditing {
                Button(action: { viewModel.toggleSelection(record.id) }) {
                    Image(systemName: viewModel.selectedIds.contains(record.id)
                          ? "checkmark.circle.fill"
                          : "circle")
                        .font(.system(size: 22))
                        .foregroundColor(viewModel.selectedIds.contains(record.id)
                                         ? DesignTokens.Colors.accent
                                         : DesignTokens.Colors.border)
                        .padding(.leading, DesignTokens.Spacing.lg)
                        .padding(.trailing, DesignTokens.Spacing.sm)
                }
                .buttonStyle(.plain)
            }

            // 记录内容
            NavigationLink(destination: HistoryDetailView(record: record)) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    // 原文预览
                    Text(record.sourceText)
                        .font(.system(size: DesignTokens.FontSize.bodySmall, weight: .medium))
                        .foregroundColor(DesignTokens.Colors.fg)
                        .lineLimit(1)

                    // 译文预览
                    Text(record.targetText)
                        .font(.system(size: DesignTokens.FontSize.bodySmall))
                        .foregroundColor(DesignTokens.Colors.accent)
                        .lineLimit(1)

                    // 底部元信息
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Text(record.formattedDate)
                            .font(.system(size: DesignTokens.FontSize.caption))
                            .foregroundColor(DesignTokens.Colors.muted)

                        Circle()
                            .fill(DesignTokens.Colors.border)
                            .frame(width: 3, height: 3)

                        Text(record.languageDirection)
                            .font(.system(size: DesignTokens.FontSize.caption))
                            .foregroundColor(DesignTokens.Colors.muted)

                        if !record.modeDisplayName.isEmpty {
                            Text(record.modeDisplayName)
                                .font(.system(size: DesignTokens.FontSize.caption, weight: .medium))
                                .foregroundColor(DesignTokens.Colors.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(DesignTokens.Colors.accent.opacity(0.1))
                                .cornerRadius(4)
                        }

                        if record.extras.audioFilePath != nil {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 11))
                                .foregroundColor(DesignTokens.Colors.accentSecondary)
                        }
                    }
                }
                .padding(.vertical, DesignTokens.Spacing.md)
                .padding(.horizontal, DesignTokens.Spacing.lg)
            }
        }
        .background(DesignTokens.Colors.bg)
    }

    // MARK: - 编辑模式工具栏

    private var editToolbar: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            // 全选按钮
            Button(action: { viewModel.toggleSelectAll() }) {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Image(systemName: viewModel.isAllSelected
                          ? "checkmark.circle.fill"
                          : "circle")
                        .font(.system(size: 18))
                    Text(viewModel.isAllSelected ? "取消全选" : "全选")
                        .font(.system(size: DesignTokens.FontSize.bodySmall, weight: .medium))
                }
                .foregroundColor(DesignTokens.Colors.accent)
            }

            Spacer()

            // 删除按钮
            Button(action: { viewModel.showDeleteConfirm = true }) {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Image(systemName: "trash")
                        .font(.system(size: 16))
                    Text("删除 (\(viewModel.selectedIds.count))")
                        .font(.system(size: DesignTokens.FontSize.bodySmall, weight: .medium))
                }
                .foregroundColor(viewModel.selectedIds.isEmpty
                                 ? DesignTokens.Colors.muted
                                 : .red)
            }
            .disabled(viewModel.selectedIds.isEmpty)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.surface)
        .overlay(
            Rectangle()
                .fill(DesignTokens.Colors.border)
                .frame(height: 1),
            alignment: .top
        )
        .alert("确认删除", isPresented: $viewModel.showDeleteConfirm) {
            Button("取消", role: .cancel) { }
            Button("删除 \(viewModel.selectedIds.count) 条", role: .destructive) {
                viewModel.deleteSelected()
            }
        } message: {
            Text("删除后将无法恢复，确定要删除选中的 \(viewModel.selectedIds.count) 条记录吗？")
        }
    }
}
