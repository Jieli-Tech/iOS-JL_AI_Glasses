//
//  AlbumMediaCache.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import ImageIO
import UIKit
import JLLogHelper
import JLVideoTool

// MARK: - 媒体缓存信息
struct MediaCacheInfo: Codable {
    let fileId: String
    let filePath: String
    let thumbnailPath: String?
    let duration: TimeInterval?
    let formattedDuration: String?
    let mediaType: String
    let cacheDate: Date

    enum CodingKeys: String, CodingKey {
        case fileId
        case filePath
        case thumbnailPath
        case duration
        case formattedDuration
        case mediaType
        case cacheDate
    }
}

// MARK: - 媒体缓存管理器
/// 职责：管理媒体文件的缩略图和时长缓存
/// 1. 在导入时预生成缩略图和获取时长
/// 2. 提供缓存查询接口
/// 3. 自动清理过期缓存
class AlbumMediaCacheManager {

    static let shared = AlbumMediaCacheManager()

    private let fileManager = FileManager.default
    private let cacheLock = NSLock()

    /// 缓存信息存储目录（按用户隔离：Caches/MediaCacheInfo/{userId}/）
    private var cacheInfoDirectory: URL {
        let cachePath = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let userId = currentUserId
        let infoPath: URL
        if userId > 0 {
            infoPath = cachePath.appendingPathComponent("MediaCacheInfo/\(userId)", isDirectory: true)
        } else {
            infoPath = cachePath.appendingPathComponent("MediaCacheInfo", isDirectory: true)
        }
        if !fileManager.fileExists(atPath: infoPath.path) {
            try? fileManager.createDirectory(at: infoPath, withIntermediateDirectories: true)
        }
        return infoPath
    }

    /// 缩略图缓存目录（按用户隔离：Caches/MediaThumbnails/{userId}/）
    private var thumbnailCacheDirectory: URL {
        let cachePath = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let userId = currentUserId
        let thumbnailPath: URL
        if userId > 0 {
            thumbnailPath = cachePath.appendingPathComponent("MediaThumbnails/\(userId)", isDirectory: true)
        } else {
            thumbnailPath = cachePath.appendingPathComponent("MediaThumbnails", isDirectory: true)
        }
        if !fileManager.fileExists(atPath: thumbnailPath.path) {
            try? fileManager.createDirectory(at: thumbnailPath, withIntermediateDirectories: true)
        }
        return thumbnailPath
    }

    /// 内存缓存
    private var memoryCache: [String: MediaCacheInfo] = [:]
    private var thumbnailMemoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 400
        cache.totalCostLimit = 64 * 1024 * 1024 // 64MB
        return cache
    }()

    /// 缩略图按需加载队列：限制并发，避免一次性生成/解码大量缩略图
    private let thumbnailQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.zh-jieli.album.thumbnail"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 4
        return queue
    }()

    /// 正在加载中的缩略图请求（相同 fileId 合并为一次任务）
    private var inflightThumbnailRequests: [String: [(UIImage?) -> Void]] = [:]
    /// 生成失败的 fileId（避免滚动时对同一文件反复重试）
    private var failedThumbnailIds: Set<String> = []
    private let inflightLock = NSLock()

    /// 当前登录用户 ID（从 JWT Token 解析），nil 或 0 表示未登录
    private var currentUserId: Int64 {
        guard let token = TokenManager.shared.accessToken else { return 0 }
        return JWTHelper.userId(from: token) ?? 0
    }

    private init() {
        loadCacheInfoFromDisk()
    }

    // MARK: - 缓存信息持久化

    private func cacheInfoFilePath(for fileId: String) -> URL {
        return cacheInfoDirectory.appendingPathComponent("\(fileId).json")
    }

    private func thumbnailFilePath(for fileId: String) -> URL {
        return thumbnailCacheDirectory.appendingPathComponent("\(fileId).jpg")
    }

    private func loadCacheInfoFromDisk() {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        do {
            let contents = try fileManager.contentsOfDirectory(at: cacheInfoDirectory, includingPropertiesForKeys: nil)
            for url in contents where url.pathExtension == "json" {
                if let data = try? Data(contentsOf: url),
                   let info = try? JSONDecoder().decode(MediaCacheInfo.self, from: data) {
                    memoryCache[info.fileId] = info
                }
            }
            JLLogManager.logLevel(.DEBUG, content: "[AlbumMediaCache] 从磁盘加载缓存信息: \(memoryCache.count) 条")
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 加载缓存信息失败: \(error.localizedDescription)")
        }
    }

    private func saveCacheInfoToDisk(_ info: MediaCacheInfo) {
        let fileURL = cacheInfoFilePath(for: info.fileId)
        do {
            let data = try JSONEncoder().encode(info)
            try data.write(to: fileURL)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 保存缓存信息失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 公共接口

    /// 获取缓存信息
    func getCacheInfo(for fileId: String) -> MediaCacheInfo? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return memoryCache[fileId]
    }

    /// 获取缩略图（优先内存缓存，其次磁盘缓存）
    func getThumbnail(for fileId: String) -> UIImage? {
        // 检查内存缓存
        if let cachedImage = thumbnailMemoryCache.object(forKey: fileId as NSString) {
            return cachedImage
        }

        // 检查磁盘缓存
        guard let image = thumbnailFromDisk(for: fileId) else { return nil }
        storeThumbnailInMemory(image, for: fileId)
        return image
    }

    /// 仅查询内存缓存（无任何磁盘 I/O，可在主线程安全调用）
    func memoryThumbnail(for fileId: String) -> UIImage? {
        return thumbnailMemoryCache.object(forKey: fileId as NSString)
    }

    /// 异步获取缩略图：内存缓存 → 磁盘缓存 → 按需生成
    /// - 相同 fileId 的并发请求会合并为一次加载，避免重复解码
    /// - completion 主线程回调
    func loadThumbnail(for item: AlbumMediaItem, completion: @escaping (UIImage?) -> Void) {
        if let cachedImage = thumbnailMemoryCache.object(forKey: item.id as NSString) {
            DispatchQueue.main.async {
                completion(cachedImage)
            }
            return
        }

        inflightLock.lock()
        if failedThumbnailIds.contains(item.id) {
            inflightLock.unlock()
            DispatchQueue.main.async {
                completion(nil)
            }
            return
        }
        if inflightThumbnailRequests[item.id] != nil {
            inflightThumbnailRequests[item.id]?.append(completion)
            inflightLock.unlock()
            return
        }
        inflightThumbnailRequests[item.id] = [completion]
        inflightLock.unlock()

        thumbnailQueue.addOperation { [weak self] in
            guard let self = self else { return }

            var image = self.thumbnailFromDisk(for: item.id)
            if let diskImage = image {
                self.storeThumbnailInMemory(diskImage, for: item.id)
            } else {
                image = self.generateAndStoreThumbnail(for: item)
            }

            DispatchQueue.main.async {
                self.inflightLock.lock()
                let completions = self.inflightThumbnailRequests.removeValue(forKey: item.id) ?? []
                if image == nil {
                    self.failedThumbnailIds.insert(item.id)
                }
                self.inflightLock.unlock()
                completions.forEach { $0(image) }
            }
        }
    }

    /// 从磁盘读取已缓存的缩略图
    private func thumbnailFromDisk(for fileId: String) -> UIImage? {
        let thumbnailPath = thumbnailFilePath(for: fileId)
        guard fileManager.fileExists(atPath: thumbnailPath.path),
              let image = UIImage(contentsOfFile: thumbnailPath.path) else {
            return nil
        }
        return image
    }

    /// 按需生成缩略图并落盘缓存
    private func generateAndStoreThumbnail(for item: AlbumMediaItem) -> UIImage? {
        let image: UIImage?
        if item.mediaType == .video {
            image = generateVideoThumbnail(at: item.filePath)
        } else {
            image = downsampledImage(at: item.filePath, maxPixelSize: 400)
        }

        guard let thumbnail = image else { return nil }
        storeThumbnailInMemory(thumbnail, for: item.id)

        guard let data = thumbnail.jpegData(compressionQuality: 0.8) else {
            return thumbnail
        }

        let thumbnailURL = thumbnailFilePath(for: item.id)
        do {
            try data.write(to: thumbnailURL)
            let cacheInfo = MediaCacheInfo(
                fileId: item.id,
                filePath: item.filePath,
                thumbnailPath: thumbnailURL.path,
                duration: item.duration,
                formattedDuration: item.formattedDuration,
                mediaType: item.mediaType.rawValue,
                cacheDate: Date()
            )
            cacheLock.lock()
            memoryCache[item.id] = cacheInfo
            cacheLock.unlock()
            saveCacheInfoToDisk(cacheInfo)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 按需生成缩略图保存失败: \(error.localizedDescription)")
        }

        return thumbnail
    }

    /// 生成视频首帧缩略图（同步等待底层异步回调，仅在后台线程调用）
    private func generateVideoThumbnail(at filePath: String) -> UIImage? {
        var thumbnail: UIImage?
        let semaphore = DispatchSemaphore(value: 0)
        JLVideoThumbnailGenerator.generateThumbnail(fromVideo: filePath) { image, error in
            if let error = error {
                JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 生成视频缩略图失败: \(error.localizedDescription), path: \(filePath)")
            }
            thumbnail = image
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 15)
        return thumbnail
    }

    /// 图片降采样，避免解码整张大图导致内存与耗时膨胀
    private func downsampledImage(at filePath: String, maxPixelSize: CGFloat) -> UIImage? {
        let url = URL(fileURLWithPath: filePath)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    /// 写入内存缓存（附带解码内存成本，便于 NSCache 按内存压力淘汰）
    private func storeThumbnailInMemory(_ image: UIImage, for fileId: String) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        thumbnailMemoryCache.setObject(image, forKey: fileId as NSString, cost: cost)
    }

    /// 预生成缓存（用于导入时调用）
    /// - Parameters:
    ///   - filePath: 文件路径
    ///   - fileId: 文件ID
    ///   - isVideo: 是否是视频
    ///   - completion: 完成回调
    func pregenerateCache(for filePath: String, fileId: String, isVideo: Bool, completion: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else {
                completion()
                return
            }

            var thumbnail: UIImage?
            var duration: TimeInterval?
            var formattedDuration: String?
            let group = DispatchGroup()

            if isVideo {
                // 视频：使用 JLVideoThumbnailGenerator 获取视频信息和缩略图（新接口）
                group.enter()
                JLVideoThumbnailGenerator.getVideoInfo(withThumbnail: filePath) { [weak self] info, error in
                    guard let self = self else {
                        group.leave()
                        return
                    }

                    if let error = error {
                        JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 预生成视频缓存失败: \(error.localizedDescription), path: \(filePath)")
                    } else if let info = info {
                        thumbnail = info.thumbnail
                        duration = info.duration
                        formattedDuration = info.formattedDuration()
                        JLLogManager.logLevel(.DEBUG, content: "[AlbumMediaCache] 视频缓存生成成功: \(filePath), duration: \(formattedDuration ?? "unknown")")
                    }
                    group.leave()
                }
            } else {
                // 图片：生成缩略图
                group.enter()
                if let image = UIImage(contentsOfFile: filePath) {
                    thumbnail = image.resize(to: CGSize(width: 200, height: 200))
                }
                group.leave()
            }

            group.wait()

            // 保存缩略图到磁盘
            var thumbnailPath: String?
            if let thumbnail = thumbnail {
                let thumbnailURL = self.thumbnailFilePath(for: fileId)
                if let data = thumbnail.jpegData(compressionQuality: 0.8) {
                    do {
                        try data.write(to: thumbnailURL)
                        thumbnailPath = thumbnailURL.path
                        // 同时更新内存缓存
                        self.storeThumbnailInMemory(thumbnail, for: fileId)
                    } catch {
                        JLLogManager.logLevel(.ERROR, content: "[AlbumMediaCache] 保存缩略图失败: \(error.localizedDescription)")
                    }
                }
            }

            // 保存缓存信息
            let cacheInfo = MediaCacheInfo(
                fileId: fileId,
                filePath: filePath,
                thumbnailPath: thumbnailPath,
                duration: duration,
                formattedDuration: formattedDuration,
                mediaType: isVideo ? "video" : "image",
                cacheDate: Date()
            )

            self.cacheLock.lock()
            self.memoryCache[fileId] = cacheInfo
            self.cacheLock.unlock()

            self.inflightLock.lock()
            self.failedThumbnailIds.remove(fileId)
            self.inflightLock.unlock()

            self.saveCacheInfoToDisk(cacheInfo)

            JLLogManager.logLevel(.DEBUG, content: "[AlbumMediaCache] 缓存生成完成: \(fileId), isVideo: \(isVideo)")

            DispatchQueue.main.async {
                completion()
            }
        }
    }

    /// 批量预生成缓存
    func pregenerateCacheBatch(for items: [(filePath: String, fileId: String, isVideo: Bool)], progressHandler: ((Int, Int) -> Void)? = nil, completion: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else {
                completion()
                return
            }

            let total = items.count
            let group = DispatchGroup()

            for (index, item) in items.enumerated() {
                group.enter()
                self.pregenerateCache(for: item.filePath, fileId: item.fileId, isVideo: item.isVideo) {
                    progressHandler?(index + 1, total)
                    group.leave()
                }
            }

            group.wait()

            DispatchQueue.main.async {
                completion()
            }
        }
    }

    /// 删除缓存
    func removeCache(for fileId: String) {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        // 移除内存缓存
        memoryCache.removeValue(forKey: fileId)
        thumbnailMemoryCache.removeObject(forKey: fileId as NSString)
        inflightLock.lock()
        failedThumbnailIds.remove(fileId)
        inflightLock.unlock()

        // 移除磁盘缓存
        let infoURL = cacheInfoFilePath(for: fileId)
        let thumbnailURL = thumbnailFilePath(for: fileId)

        try? fileManager.removeItem(at: infoURL)
        try? fileManager.removeItem(at: thumbnailURL)
    }

    /// 清理过期缓存（超过7天未访问的缓存）
    func cleanExpiredCache() {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        let now = Date()
        let expirationInterval: TimeInterval = 7 * 24 * 60 * 60 // 7天

        let expiredKeys = memoryCache.compactMap { key, value -> String? in
            return now.timeIntervalSince(value.cacheDate) > expirationInterval ? key : nil
        }

        for key in expiredKeys {
            removeCache(for: key)
        }

        JLLogManager.logLevel(.DEBUG, content: "[AlbumMediaCache] 清理过期缓存: \(expiredKeys.count) 条")
    }

    /// 获取缓存统计信息
    func getCacheStats() -> (memoryCount: Int, diskCount: Int) {
        cacheLock.lock()
        let memoryCount = memoryCache.count
        cacheLock.unlock()

        var diskCount = 0
        if let contents = try? fileManager.contentsOfDirectory(at: cacheInfoDirectory, includingPropertiesForKeys: nil) {
            diskCount = contents.filter { $0.pathExtension == "json" }.count
        }

        return (memoryCount, diskCount)
    }
}
