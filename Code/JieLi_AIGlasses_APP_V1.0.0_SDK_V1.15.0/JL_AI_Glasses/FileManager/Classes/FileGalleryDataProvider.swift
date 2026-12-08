//
//  FileGalleryDataProvider.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import AVFoundation
import RxSwift
import RxRelay
import RswiftResources

final class FileGalleryDataProvider: FileGalleryDataProviderProtocol {

    private let categoryRelay = BehaviorRelay<FileCategory>(value: .all)
    private let thumbnailGenerator = ThumbnailGenerator()

    var currentCategory: FileCategory { categoryRelay.value }
    var categoryChanged: Observable<FileCategory> { categoryRelay.asObservable().distinctUntilChanged() }

    var fileGroups: Observable<[FileGroup]> {
        categoryRelay.asObservable().map { _ in [] }
    }

    func setCategory(_ category: FileCategory) {
        categoryRelay.accept(category)
    }

    func filterFilesByCategory(_ files: [FileResourceModel], category: FileCategory) -> [FileResourceModel] {
        switch category {
        case .all:
            return files
        default:
            return files.filter { getFileCategory($0) == category }
        }
    }

    func groupFilesByDate(_ files: [FileResourceModel]) -> [FileGroup] {
        let calendar = Calendar.current
        let dateFormatter = DateFormatter()

        var groups: [FileGroup] = []
        let sorted = files.sorted { $0.creationDate > $1.creationDate }

        for file in sorted {
            let dayStart = calendar.startOfDay(for: file.creationDate)
            if let index = groups.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: file.creationDate) }) {
                groups[index] = FileGroup(
                    date: groups[index].date,
                    dateString: groups[index].dateString,
                    files: groups[index].files + [file]
                )
            } else {
                dateFormatter.dateFormat = R.string.localizable.yyyyMMDd()
                let dateString = dateFormatter.string(from: file.creationDate)
                groups.append(FileGroup(date: dayStart, dateString: dateString, files: [file]))
            }
        }

        return groups
    }

    func getFileCategory(_ file: FileResourceModel) -> FileCategory {
        let ext = file.fileExtension.lowercased()
        if ["png", "jpg", "jpeg", "gif", "heic", "heif", "bmp", "tiff", "webp"].contains(ext) {
            return .image
        }
        if ["mp4", "mov", "avi", "mkv", "m4v", "wmv"].contains(ext) {
            return .video
        }
        if ["pdf", "doc", "docx", "txt", "rtf", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "keynote"].contains(ext) {
            return .document
        }
        if ["mp3", "wav", "aac", "m4a", "flac", "wma", "ogg"].contains(ext) {
            return .audio
        }
        return .document
    }

    func isImageFile(_ file: FileResourceModel) -> Bool { getFileCategory(file) == .image }
    func isVideoFile(_ file: FileResourceModel) -> Bool { getFileCategory(file) == .video }
    func isDocumentFile(_ file: FileResourceModel) -> Bool { getFileCategory(file) == .document }
    func isAudioFile(_ file: FileResourceModel) -> Bool { getFileCategory(file) == .audio }

    func getVideoDuration(_ file: FileResourceModel) -> String? {
        guard isVideoFile(file) else { return nil }
        let url = URL(fileURLWithPath: file.fullSandboxPath)
        let asset = AVAsset(url: url)
        let duration = CMTimeGetSeconds(asset.duration)
        guard duration.isFinite && duration > 0 else { return nil }
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    func generateThumbnail(for file: FileResourceModel) -> Observable<Data?> {
        thumbnailGenerator.generateThumbnail(for: file)
    }
}
