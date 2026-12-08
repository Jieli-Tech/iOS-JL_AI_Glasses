//
//  AlbumMediaModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import UIKit
import RswiftResources
import JLVideoTool
import JLLogHelper

// MARK: - 媒体类型枚举
enum AlbumMediaType: String, Codable, CaseIterable {
    case all = "all"
    case image = "image"
    case video = "video"
    case favorite = "favorite"

    var displayName: String {
        switch self {
        case .all:
            return R.string.localizable.all()
        case .image:
            return R.string.localizable.image()
        case .video:
            return R.string.localizable.video()
        case .favorite:
            return R.string.localizable.favorite()
        }
    }
}

// MARK: - 相册媒体项模型
struct AlbumMediaItem: Codable, Equatable, Identifiable {
    let id: String
    let fileName: String
    let filePath: String
    let thumbnailPath: String?
    let mediaType: AlbumMediaType
    let fileSize: Int64
    let duration: TimeInterval?
    let creationDate: Date
    let modificationDate: Date
    let width: CGFloat?
    let height: CGFloat?
    let isFromDevice: Bool

    /// 视频时长格式化显示
    var formattedDuration: String? {
        guard mediaType == .video, let duration = duration else { return nil }
        let totalSeconds = Int(duration)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    /// 文件大小格式化显示
    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    /// 创建日期格式化（用于分组显示）
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M-d"
        return formatter.string(from: creationDate)
    }

    /// 完整文件路径
    var fullPath: String {
        return filePath
    }

    /// 缩略图URL（本地或网络）
    var thumbnailURL: URL? {
        guard let thumbnailPath = thumbnailPath else { return nil }
        return URL(fileURLWithPath: thumbnailPath)
    }

    static func == (lhs: AlbumMediaItem, rhs: AlbumMediaItem) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - 媒体展示项（用于 CollectionView，带预加载的缩略图）
struct AlbumMediaDisplayItem {
    let item: AlbumMediaItem
    var thumbnail: UIImage?
    var formattedDuration: String?

    var id: String { item.id }
    var isVideo: Bool { item.mediaType == .video }
    var filePath: String { item.filePath }

    init(item: AlbumMediaItem) {
        self.item = item
        self.formattedDuration = item.formattedDuration
    }
}

// MARK: - 按日期分组的媒体数据
struct AlbumMediaSection: Codable, Equatable {
    let date: String
    let items: [AlbumMediaItem]
    let sortDate: Date

    static func == (lhs: AlbumMediaSection, rhs: AlbumMediaSection) -> Bool {
        lhs.date == rhs.date && lhs.items == rhs.items
    }
}

// MARK: - 展示用的分组数据（带预加载的缩略图）
struct AlbumMediaDisplaySection {
    let date: String
    let items: [AlbumMediaDisplayItem]
    let sortDate: Date
}

// MARK: - 相册数据源
struct AlbumDataSource {
    /// 按日期分组的媒体数据
    var sections: [AlbumMediaSection]

    /// 所有媒体项（扁平化）
    var allItems: [AlbumMediaItem] {
        sections.flatMap { $0.items }
    }

    /// 图片数量
    var imageCount: Int {
        allItems.filter { $0.mediaType == .image }.count
    }

    /// 视频数量
    var videoCount: Int {
        allItems.filter { $0.mediaType == .video }.count
    }

    /// 根据类型筛选
    func filtered(by type: AlbumMediaType, favoriteIds: Set<String> = []) -> [AlbumMediaSection] {
        guard type != .all else { return sections }
        if type == .favorite {
            return sections.map { section in
                let filteredItems = section.items.filter { favoriteIds.contains($0.id) }
                return AlbumMediaSection(date: section.date, items: filteredItems, sortDate: section.sortDate)
            }.filter { !$0.items.isEmpty }
        }
        return sections.map { section in
            let filteredItems = section.items.filter { $0.mediaType == type }
            return AlbumMediaSection(date: section.date, items: filteredItems, sortDate: section.sortDate)
        }.filter { !$0.items.isEmpty }
    }

    /// 获取指定ID的媒体项
    func item(with id: String) -> AlbumMediaItem? {
        return allItems.first { $0.id == id }
    }

    /// 删除指定ID的媒体项
    mutating func removeItem(with id: String) {
        sections = sections.compactMap { section in
            let newItems = section.items.filter { $0.id != id }
            guard !newItems.isEmpty else { return nil }
            return AlbumMediaSection(date: section.date, items: newItems, sortDate: section.sortDate)
        }
    }

    /// 批量删除媒体项
    mutating func removeItems(with ids: [String]) {
        let idSet = Set(ids)
        sections = sections.compactMap { section in
            let newItems = section.items.filter { !idSet.contains($0.id) }
            guard !newItems.isEmpty else { return nil }
            return AlbumMediaSection(date: section.date, items: newItems, sortDate: section.sortDate)
        }
    }

    /// 添加媒体项（自动按日期分组）
    mutating func addItems(_ items: [AlbumMediaItem]) {
        let formatter = DateFormatter()
        formatter.dateFormat = "M-d"

        let existingSections = Dictionary(grouping: allItems + items) { item -> String in
            return formatter.string(from: item.creationDate)
        }

        sections = existingSections.map { date, items in
            let sortDate = items.map { $0.creationDate }.max() ?? Date()
            return AlbumMediaSection(date: date, items: items.sorted { $0.creationDate > $1.creationDate }, sortDate: sortDate)
        }.sorted { $0.sortDate > $1.sortDate }
    }
}

// MARK: - 导入状态
enum AlbumImportState: Equatable {
    case idle
    /// 导入中状态
    /// - Parameters:
    ///   - current: 已处理文件数
    ///   - total: 总文件数
    case importing(current: Int, total: Int)
    case completed(count: Int)
    case failed(error: AlbumError)
}

// MARK: - 相册错误类型
enum AlbumError: Error, Equatable {
    case fileNotFound
    case permissionDenied
    case storageFull
    case importFailed(String)
    case deleteFailed(String)
    case loadFailed(String)
    case deviceDisconnected
    case unknown

    var localizedDescription: String {
        switch self {
        case .fileNotFound:
            return R.string.localizable.fileNotFound()
        case .permissionDenied:
            return R.string.localizable.cannotAccessFilePleaseCheckPermissions()
        case .storageFull:
            return R.string.localizable.insufficientStorageSpace()
        case .importFailed(let message):
            return message
        case .deleteFailed(let message):
            return message
        case .loadFailed(let message):
            return message
        case .deviceDisconnected:
            return R.string.localizable.externalDeviceDisconnected()
        case .unknown:
            return R.string.localizable.unknownError()
        }
    }
}

// MARK: - 相册操作结果
enum AlbumOperationResult<T> {
    case success(T)
    case failure(AlbumError)
}