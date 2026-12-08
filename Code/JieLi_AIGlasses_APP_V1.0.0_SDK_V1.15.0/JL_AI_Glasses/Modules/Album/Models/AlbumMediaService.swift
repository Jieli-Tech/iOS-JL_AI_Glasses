//
//  AlbumMediaService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import UIKit
import Photos
import RxSwift
import RxCocoa
import AVFoundation
import JLLogHelper

// MARK: - 导入冲突处理策略
enum ImportConflictResolution {
    case coverAll   // 全部覆盖
    case skipAll    // 全部跳过
}

// MARK: - 相册媒体服务协议
protocol AlbumMediaServiceProtocol {
    /// 加载所有媒体文件
    func loadMediaFiles() -> Observable<AlbumOperationResult<[AlbumMediaItem]>>

    /// 从设备导入文件（传入URL以支持安全作用域访问）
    /// - Parameters:
    ///   - urls: 要导入的文件URL列表
    ///   - conflictResolution: 冲突处理策略（nil 表示需要询问用户）
    func importFiles(from urls: [URL], conflictResolution: ImportConflictResolution?) -> Observable<AlbumImportState>

    /// 检查文件冲突
    /// - Parameter urls: 要导入的文件URL列表
    /// - Returns: 冲突的文件名列表
    func checkConflicts(for urls: [URL]) -> [String]

    /// 取消当前导入：停止后续文件拷贝，已完成文件保留，当前未写完的目标文件删除
    func cancelImport()

    /// 删除媒体文件
    func deleteMediaItems(with ids: [String]) -> Observable<AlbumOperationResult<Void>>

    /// 获取缩略图
    func getThumbnail(for item: AlbumMediaItem, size: CGSize) -> Observable<UIImage?>

    /// 检查存储空间
    func checkStorageSpace() -> Observable<AlbumOperationResult<Int64>>
}

// MARK: - 相册媒体服务实现
class AlbumMediaService: AlbumMediaServiceProtocol {
    
    static let shared = AlbumMediaService()
    
    private let fileManager = FileManager.default
    private let thumbnailCache = NSCache<NSString, UIImage>()
    private let disposeBag = DisposeBag()

    /// 导入取消标记（仅允许一个导入任务，进入新任务时复位）
    private let importStateLock = NSLock()
    private var importCancelled = false

    /// 当前登录用户 ID（从 JWT Token 解析），nil 或 0 表示未登录
    private var currentUserId: Int64 {
        guard let token = TokenManager.shared.accessToken else { return 0 }
        return JWTHelper.userId(from: token) ?? 0
    }
    
    /// 相册存储目录（按用户隔离：Documents/Album/{userId}/）
    private var albumDirectory: URL {
        let documentsPath = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let userId = currentUserId
        let albumPath: URL
        if userId > 0 {
            albumPath = documentsPath.appendingPathComponent("Album/\(userId)", isDirectory: true)
        } else {
            albumPath = documentsPath.appendingPathComponent("Album", isDirectory: true)
        }
        if !fileManager.fileExists(atPath: albumPath.path) {
            try? fileManager.createDirectory(at: albumPath, withIntermediateDirectories: true)
        }
        return albumPath
    }
    
    /// 缩略图缓存目录（按用户隔离：Caches/Thumbnails/{userId}/）
    private var thumbnailDirectory: URL {
        let cachePath = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let userId = currentUserId
        let thumbnailPath: URL
        if userId > 0 {
            thumbnailPath = cachePath.appendingPathComponent("Thumbnails/\(userId)", isDirectory: true)
        } else {
            thumbnailPath = cachePath.appendingPathComponent("Thumbnails", isDirectory: true)
        }
        if !fileManager.fileExists(atPath: thumbnailPath.path) {
            try? fileManager.createDirectory(at: thumbnailPath, withIntermediateDirectories: true)
        }
        return thumbnailPath
    }
    
    private init() {
        thumbnailCache.countLimit = 100
    }
    
    // MARK: - 加载媒体文件
    func loadMediaFiles() -> Observable<AlbumOperationResult<[AlbumMediaItem]>> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onNext(.failure(.unknown))
                observer.onCompleted()
                return Disposables.create()
            }
            
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let items = try self.scanAlbumDirectory()
                    DispatchQueue.main.async {
                        observer.onNext(.success(items))
                        observer.onCompleted()
                    }
                } catch {
                    DispatchQueue.main.async {
                        observer.onNext(.failure(.loadFailed(error.localizedDescription)))
                        observer.onCompleted()
                    }
                }
            }
            
            return Disposables.create()
        }
    }
    
    // MARK: - 扫描相册目录
    private func scanAlbumDirectory() throws -> [AlbumMediaItem] {
        let contents = try fileManager.contentsOfDirectory(at: albumDirectory, includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey])
        
        var items: [AlbumMediaItem] = []
        
        for url in contents {
            let resourceValues = try url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey])
            
            let fileName = url.lastPathComponent
            let fileExtension = url.pathExtension.lowercased()
            
            let mediaType: AlbumMediaType
            if ["jpg", "jpeg", "png", "heic", "gif", "bmp", "webp"].contains(fileExtension) {
                mediaType = .image
            } else if ["mp4", "mov", "avi", "mkv", "wmv", "flv", "m4v"].contains(fileExtension) {
                mediaType = .video
            } else {
                continue
            }
            
            var duration: TimeInterval?
            var width: CGFloat?
            var height: CGFloat?
            
            if mediaType == .video {
                let asset = AVAsset(url: url)
                duration = CMTimeGetSeconds(asset.duration)
                if let track = asset.tracks(withMediaType: .video).first {
                    let size = track.naturalSize.applying(track.preferredTransform)
                    width = abs(size.width)
                    height = abs(size.height)
                }
            } else {
                if let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) {
                    if let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [String: Any] {
                        width = properties[kCGImagePropertyPixelWidth as String] as? CGFloat
                        height = properties[kCGImagePropertyPixelHeight as String] as? CGFloat
                    }
                }
            }
            
            let thumbnailPath = thumbnailDirectory.appendingPathComponent("\(fileName).thumb").path
            
            let item = AlbumMediaItem(
                id: fileName,
                fileName: fileName,
                filePath: url.path,
                thumbnailPath: fileManager.fileExists(atPath: thumbnailPath) ? thumbnailPath : nil,
                mediaType: mediaType,
                fileSize: Int64(resourceValues.fileSize ?? 0),
                duration: duration,
                creationDate: resourceValues.creationDate ?? Date(),
                modificationDate: resourceValues.contentModificationDate ?? Date(),
                width: width,
                height: height,
                isFromDevice: false
            )
            
            items.append(item)
        }
        
        return items.sorted { $0.creationDate > $1.creationDate }
    }
    
    // MARK: - 检查文件冲突
    func checkConflicts(for urls: [URL]) -> [String] {
        return urls.compactMap { url in
            let destinationURL = self.albumDirectory.appendingPathComponent(url.lastPathComponent)
            return self.fileManager.fileExists(atPath: destinationURL.path) ? url.lastPathComponent : nil
        }
    }

    /// 取消当前导入
    func cancelImport() {
        importStateLock.lock()
        importCancelled = true
        importStateLock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[AlbumMediaService] 已请求取消导入")
    }

    private func resetImportCancellation() {
        importStateLock.lock()
        importCancelled = false
        importStateLock.unlock()
    }

    private var isImportCancelled: Bool {
        importStateLock.lock()
        defer { importStateLock.unlock() }
        return importCancelled
    }

    // MARK: - 导入文件
    func importFiles(from urls: [URL], conflictResolution: ImportConflictResolution? = nil) -> Observable<AlbumImportState> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onNext(.failed(error: .unknown))
                observer.onCompleted()
                return Disposables.create()
            }

            self.resetImportCancellation()
            DispatchQueue.global(qos: .userInitiated).async {
                var importedCount = 0
                var skippedCount = 0
                var cancelled = false
                let totalCount = urls.count
                let cacheManager = AlbumMediaCacheManager.shared
                let group = DispatchGroup()

                for (index, url) in urls.enumerated() {
                    if self.isImportCancelled {
                        cancelled = true
                        break
                    }
                    observer.onNext(.importing(current: index + 1, total: totalCount))

                    let isSecurityScoped = url.startAccessingSecurityScopedResource()
                    defer {
                        if isSecurityScoped {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }

                    let destinationURL = self.albumDirectory.appendingPathComponent(url.lastPathComponent)
                    let fileId = url.lastPathComponent
                    let fileExtension = url.pathExtension.lowercased()
                    let isVideo = ["mp4", "mov", "avi", "mkv", "wmv", "flv", "m4v"].contains(fileExtension)

                    do {
                        let fileExists = self.fileManager.fileExists(atPath: destinationURL.path)

                        // 处理文件冲突
                        if fileExists {
                            switch conflictResolution {
                            case .coverAll:
                                // 全部覆盖：删除旧文件
                                try self.fileManager.removeItem(at: destinationURL)
                            case .skipAll:
                                // 全部跳过：跳过此文件
                                skippedCount += 1
                                continue
                            case .none:
                                // 没有指定策略：默认覆盖（保持原有行为）
                                try self.fileManager.removeItem(at: destinationURL)
                            }
                        }

                        try self.fileManager.copyItem(at: url, to: destinationURL)

                        // 拷贝期间收到取消：删除未完成的目标文件并停止后续文件
                        if self.isImportCancelled {
                            try? self.fileManager.removeItem(at: destinationURL)
                            cancelled = true
                            break
                        }

                        // 预生成缓存（缩略图和时长）
                        group.enter()
                        cacheManager.pregenerateCache(
                            for: destinationURL.path,
                            fileId: fileId,
                            isVideo: isVideo
                        ) {
                            group.leave()
                        }

                        // 自动保存到系统相册
                        if AlbumAutoSaveManager.shared.isAutoSaveEnabled {
                            self.saveToSystemAlbum(fileURL: destinationURL, isVideo: isVideo)
                        }

                        importedCount += 1
                    } catch {
                        // 取消导致的拷贝失败：清理可能残留的残缺目标文件
                        if self.isImportCancelled {
                            try? self.fileManager.removeItem(at: destinationURL)
                            cancelled = true
                            break
                        }
                        JLLogManager.logLevel(.ERROR, content: "导入文件失败: \(error.localizedDescription)")
                    }
                }

                // 等待所有缓存生成完成
                group.wait()

                DispatchQueue.main.async {
                    // 如果有跳过的文件，在日志中记录
                    if skippedCount > 0 {
                        JLLogManager.logLevel(.DEBUG, content: "导入完成：成功 \(importedCount) 个，跳过 \(skippedCount) 个")
                    }
                    if cancelled {
                        JLLogManager.logLevel(.DEBUG, content: "导入已中止：已完成 \(importedCount) 个，剩余 \(totalCount - importedCount - skippedCount) 个未处理")
                    }
                    observer.onNext(.completed(count: importedCount))
                    observer.onCompleted()
                }
            }

            return Disposables.create()
        }
    }
    
    // MARK: - 自动保存到系统相册

    /// 将文件保存到系统相册
    private func saveToSystemAlbum(fileURL: URL, isVideo: Bool) {
        guard PermissionManager.shared.status(for: .photoLibraryAdd).isUsable else {
            JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 无相册写入权限，跳过: \(fileURL.lastPathComponent)")
            return
        }
        if isVideo {
            guard UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(fileURL.path) else {
                JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 视频不兼容系统相册: \(fileURL.lastPathComponent)")
                return
            }
            UISaveVideoAtPathToSavedPhotosAlbum(fileURL.path, nil, nil, nil)
            JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 视频已保存到系统相册: \(fileURL.lastPathComponent)")
        } else {
            guard let image = UIImage(contentsOfFile: fileURL.path) else {
                JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 图片读取失败: \(fileURL.lastPathComponent)")
                return
            }
            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
            JLLogManager.logLevel(.DEBUG, content: "[AlbumAutoSave] 图片已保存到系统相册: \(fileURL.lastPathComponent)")
        }
    }

    // MARK: - 生成缩略图
    private func generateThumbnail(for url: URL) {
        let thumbnailPath = thumbnailDirectory.appendingPathComponent("\(url.lastPathComponent).thumb")
        
        guard !fileManager.fileExists(atPath: thumbnailPath.path) else { return }
        
        let fileExtension = url.pathExtension.lowercased()
        let isVideo = ["mp4", "mov", "avi", "mkv", "wmv", "flv", "m4v"].contains(fileExtension)
        
        if isVideo {
            generateVideoThumbnail(for: url, outputPath: thumbnailPath)
        } else {
            generateImageThumbnail(for: url, outputPath: thumbnailPath)
        }
    }
    
    private func generateVideoThumbnail(for url: URL, outputPath: URL) {
        let asset = AVAsset(url: url)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        
        let time = CMTime(seconds: 1, preferredTimescale: 60)
        
        do {
            let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
            let image = UIImage(cgImage: cgImage)
            
            let resizedImage = image.resize(to: CGSize(width: 200, height: 200))
            if let data = resizedImage?.jpegData(compressionQuality: 0.8) {
                try data.write(to: outputPath)
            }
        } catch {
            JLLogManager.logLevel(.ERROR, content: "生成视频缩略图失败: \(error.localizedDescription)")
        }
    }
    
    private func generateImageThumbnail(for url: URL, outputPath: URL) {
        guard let image = UIImage(contentsOfFile: url.path) else { return }
        
        let resizedImage = image.resize(to: CGSize(width: 200, height: 200))
        if let data = resizedImage?.jpegData(compressionQuality: 0.8) {
            try? data.write(to: outputPath)
        }
    }
    
    // MARK: - 删除媒体文件
    func deleteMediaItems(with ids: [String]) -> Observable<AlbumOperationResult<Void>> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onNext(.failure(.unknown))
                observer.onCompleted()
                return Disposables.create()
            }

            DispatchQueue.global(qos: .userInitiated).async {
                let cacheManager = AlbumMediaCacheManager.shared
                do {
                    for id in ids {
                        let fileURL = self.albumDirectory.appendingPathComponent(id)
                        let thumbnailURL = self.thumbnailDirectory.appendingPathComponent("\(id).thumb")

                        if self.fileManager.fileExists(atPath: fileURL.path) {
                            try self.fileManager.removeItem(at: fileURL)
                        }

                        if self.fileManager.fileExists(atPath: thumbnailURL.path) {
                            try self.fileManager.removeItem(at: thumbnailURL)
                        }

                        // 清理新旧缓存
                        self.thumbnailCache.removeObject(forKey: id as NSString)
                        cacheManager.removeCache(for: id)
                    }

                    DispatchQueue.main.async {
                        observer.onNext(.success(()))
                        observer.onCompleted()
                    }
                } catch {
                    DispatchQueue.main.async {
                        observer.onNext(.failure(.deleteFailed(error.localizedDescription)))
                        observer.onCompleted()
                    }
                }
            }

            return Disposables.create()
        }
    }
    
    // MARK: - 获取缩略图
    func getThumbnail(for item: AlbumMediaItem, size: CGSize) -> Observable<UIImage?> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onNext(nil)
                observer.onCompleted()
                return Disposables.create()
            }
            
            // 检查缓存
            if let cachedImage = self.thumbnailCache.object(forKey: item.id as NSString) {
                observer.onNext(cachedImage)
                observer.onCompleted()
                return Disposables.create()
            }
            
            DispatchQueue.global(qos: .userInitiated).async {
                var image: UIImage?
                
                // 尝试加载缩略图
                if let thumbnailPath = item.thumbnailPath,
                   let thumbnailImage = UIImage(contentsOfFile: thumbnailPath) {
                    image = thumbnailImage
                } else {
                    // 生成缩略图
                    let url = URL(fileURLWithPath: item.filePath)
                    self.generateThumbnail(for: url)
                    
                    if item.mediaType == .video {
                        let asset = AVAsset(url: url)
                        let imageGenerator = AVAssetImageGenerator(asset: asset)
                        imageGenerator.appliesPreferredTrackTransform = true
                        let time = CMTime(seconds: 1, preferredTimescale: 60)
                        
                        do {
                            let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
                            image = UIImage(cgImage: cgImage)
                        } catch {
                            JLLogManager.logLevel(.ERROR, content: "生成缩略图失败: \(error.localizedDescription)")
                        }
                    } else {
                        image = UIImage(contentsOfFile: item.filePath)
                    }
                }
                
                if let image = image {
                    self.thumbnailCache.setObject(image, forKey: item.id as NSString)
                }
                
                DispatchQueue.main.async {
                    observer.onNext(image)
                    observer.onCompleted()
                }
            }
            
            return Disposables.create()
        }
    }
    
    // MARK: - 检查存储空间
    func checkStorageSpace() -> Observable<AlbumOperationResult<Int64>> {
        return Observable.create { observer in
            do {
                let fileURL = URL(fileURLWithPath: NSHomeDirectory())
                let values = try fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                if let availableSpace = values.volumeAvailableCapacityForImportantUsage {
                    observer.onNext(.success(availableSpace))
                } else {
                    observer.onNext(.failure(.unknown))
                }
            } catch {
                observer.onNext(.failure(.unknown))
            }
            observer.onCompleted()
            return Disposables.create()
        }
    }
}

// MARK: - UIImage 扩展
extension UIImage {
    func resize(to targetSize: CGSize) -> UIImage? {
        let size = self.size
        
        let widthRatio  = targetSize.width  / size.width
        let heightRatio = targetSize.height / size.height
        
        let ratio = min(widthRatio, heightRatio)
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let newImage = renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: newSize))
        }
        
        return newImage
    }
}
