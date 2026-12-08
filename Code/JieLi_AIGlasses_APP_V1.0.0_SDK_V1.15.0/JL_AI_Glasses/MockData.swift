//
//  AlbumMockData.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import UIKit

/// 相册模拟数据生成器
enum AlbumMockData {

    /// 颜色数组用于生成彩色占位图
    private static let mockColors: [UIColor] = [
        UIColor.eHex("#FF6B6B"), UIColor.eHex("#4ECDC4"), UIColor.eHex("#45B7D1"),
        UIColor.eHex("#96CEB4"), UIColor.eHex("#FECA57"), UIColor.eHex("#FF9FF3"),
        UIColor.eHex("#54A0FF"), UIColor.eHex("#48DBFB"), UIColor.eHex("#1DD1A1"),
        UIColor.eHex("#FFC048"), UIColor.eHex("#FF6348"), UIColor.eHex("#7BED9F")
    ]

    /// 生成彩色占位图并保存到临时目录
    private static func generateMockThumbnail(for id: String, isVideo: Bool) -> URL? {
        let color = mockColors[abs(id.hashValue) % mockColors.count]
        let size = CGSize(width: 200, height: 200)

        UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
        defer { UIGraphicsEndImageContext() }

        // 绘制背景
        color.setFill()
        UIRectFill(CGRect(origin: .zero, size: size))

        // 如果是视频，绘制播放图标
        if isVideo {
            let context = UIGraphicsGetCurrentContext()
            context?.setFillColor(UIColor.white.cgColor)

            // 绘制三角形播放按钮
            let trianglePath = UIBezierPath()
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius: CGFloat = 30
            trianglePath.move(to: CGPoint(x: center.x + radius, y: center.y))
            trianglePath.addLine(to: CGPoint(x: center.x - radius / 2, y: center.y - radius * 0.866))
            trianglePath.addLine(to: CGPoint(x: center.x - radius / 2, y: center.y + radius * 0.866))
            trianglePath.close()
            trianglePath.fill()
        }

        guard let image = UIGraphicsGetImageFromCurrentImageContext(),
              let data = image.jpegData(compressionQuality: 0.8) else {
            JLLogManager.logLevel(.ERROR, content: "[AlbumMockData] 生成缩略图失败: \(id)")
            return nil
        }

        // 保存到临时目录
        let tempDir = FileManager.default.temporaryDirectory
        let thumbnailURL = tempDir.appendingPathComponent("\(id)_mock_thumb.jpg")

        do {
            try data.write(to: thumbnailURL)
            JLLogManager.logLevel(.DEBUG, content: "[AlbumMockData] 生成缩略图成功: \(thumbnailURL.path)")
            return thumbnailURL
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AlbumMockData] 保存缩略图失败: \(error.localizedDescription)")
            return nil
        }
    }

    /// 生成模拟的媒体项数据
    static func generateMockMediaItems() -> [AlbumMediaItem] {
        var items: [AlbumMediaItem] = []
        let calendar = Calendar.current
        let now = Date()

        // 今天的数据 - 图片
        for i in 1...5 {
            let id = "img_today_\(i)"
            let thumbnailURL = generateMockThumbnail(for: id, isVideo: false)
            let item = AlbumMediaItem(
                id: id,
                fileName: "IMG_\(1000 + i).jpg",
                filePath: "/mock/path/IMG_\(1000 + i).jpg",
                thumbnailPath: thumbnailURL?.path,
                mediaType: .image,
                fileSize: Int64(1024 * 1024 * (2 + i)),
                duration: nil,
                creationDate: now.addingTimeInterval(-Double(i) * 3600),
                modificationDate: now.addingTimeInterval(-Double(i) * 3600),
                width: 1920,
                height: 1080,
                isFromDevice: true
            )
            items.append(item)
        }

        // 今天的数据 - 视频
        for i in 1...2 {
            let id = "vid_today_\(i)"
            let thumbnailURL = generateMockThumbnail(for: id, isVideo: true)
            let item = AlbumMediaItem(
                id: id,
                fileName: "VID_\(2000 + i).mp4",
                filePath: "/mock/path/VID_\(2000 + i).mp4",
                thumbnailPath: thumbnailURL?.path,
                mediaType: .video,
                fileSize: Int64(1024 * 1024 * 15 * Int64(i)),
                duration: TimeInterval(30 + i * 15),
                creationDate: now.addingTimeInterval(-Double(i + 5) * 3600),
                modificationDate: now.addingTimeInterval(-Double(i + 5) * 3600),
                width: 1920,
                height: 1080,
                isFromDevice: true
            )
            items.append(item)
        }

        // 昨天的数据
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else {
            return items
        }

        for i in 1...4 {
            let isVideo = i == 2 || i == 4
            let id = "yesterday_\(i)"
            let thumbnailURL = generateMockThumbnail(for: id, isVideo: isVideo)
            let item = AlbumMediaItem(
                id: id,
                fileName: isVideo ? "VID_\(2100 + i).mp4" : "IMG_\(1100 + i).jpg",
                filePath: "/mock/path/\(isVideo ? "VID" : "IMG")_\(2100 + i).\(isVideo ? "mp4" : "jpg")",
                thumbnailPath: thumbnailURL?.path,
                mediaType: isVideo ? .video : .image,
                fileSize: Int64(1024 * 1024 * (isVideo ? 20 : 3)),
                duration: isVideo ? TimeInterval(45 + i * 10) : nil,
                creationDate: yesterday.addingTimeInterval(Double(i) * 7200),
                modificationDate: yesterday.addingTimeInterval(Double(i) * 7200),
                width: 1920,
                height: 1080,
                isFromDevice: false
            )
            items.append(item)
        }

        // 3天前的数据
        guard let threeDaysAgo = calendar.date(byAdding: .day, value: -3, to: now) else {
            return items
        }

        for i in 1...6 {
            let isVideo = i == 3
            let id = "3days_\(i)"
            let thumbnailURL = generateMockThumbnail(for: id, isVideo: isVideo)
            let item = AlbumMediaItem(
                id: id,
                fileName: isVideo ? "VID_2200.mp4" : "IMG_\(1200 + i).jpg",
                filePath: "/mock/path/\(isVideo ? "VID" : "IMG")_\(2200 + i).\(isVideo ? "mp4" : "jpg")",
                thumbnailPath: thumbnailURL?.path,
                mediaType: isVideo ? .video : .image,
                fileSize: Int64(1024 * 1024 * (isVideo ? 25 : 2)),
                duration: isVideo ? TimeInterval(60) : nil,
                creationDate: threeDaysAgo.addingTimeInterval(Double(i) * 5400),
                modificationDate: threeDaysAgo.addingTimeInterval(Double(i) * 5400),
                width: 1920,
                height: 1080,
                isFromDevice: i % 2 == 0
            )
            items.append(item)
        }

        // 一周前的数据
        guard let oneWeekAgo = calendar.date(byAdding: .day, value: -7, to: now) else {
            return items
        }

        for i in 1...3 {
            let id = "week_\(i)"
            let thumbnailURL = generateMockThumbnail(for: id, isVideo: false)
            let item = AlbumMediaItem(
                id: id,
                fileName: "IMG_\(1300 + i).jpg",
                filePath: "/mock/path/IMG_\(1300 + i).jpg",
                thumbnailPath: thumbnailURL?.path,
                mediaType: .image,
                fileSize: Int64(1024 * 1024 * 4),
                duration: nil,
                creationDate: oneWeekAgo.addingTimeInterval(Double(i) * 10800),
                modificationDate: oneWeekAgo.addingTimeInterval(Double(i) * 10800),
                width: 1920,
                height: 1080,
                isFromDevice: false
            )
            items.append(item)
        }

        return items.sorted { $0.creationDate > $1.creationDate }
    }

    /// 生成模拟的分组数据
    static func generateMockSections() -> [AlbumMediaSection] {
        let items = generateMockMediaItems()
        let formatter = DateFormatter()
        formatter.dateFormat = "M-d"

        let grouped = Dictionary(grouping: items) { item -> String in
            return formatter.string(from: item.creationDate)
        }

        return grouped.map { date, items in
            let sortDate = items.map { $0.creationDate }.max() ?? Date()
            return AlbumMediaSection(
                date: date,
                items: items.sorted { $0.creationDate > $1.creationDate },
                sortDate: sortDate
            )
        }.sorted { $0.sortDate > $1.sortDate }
    }
}


