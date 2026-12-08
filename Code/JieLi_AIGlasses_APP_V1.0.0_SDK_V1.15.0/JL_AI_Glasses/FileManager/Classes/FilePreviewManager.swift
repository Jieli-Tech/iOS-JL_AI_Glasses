//
//  FilePreviewManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import AVFoundation
import AVKit
import QuickLook
import RxSwift
import RswiftResources

final class FilePreviewManager: NSObject, FilePreviewProtocol {

    private let thumbnailGenerator = ThumbnailGenerator()

    func getPreviewType(for file: FileResourceModel) -> FilePreviewType {
        let ext = file.fileExtension.lowercased()
        if ["png", "jpg", "jpeg", "gif", "heic", "heif", "bmp", "tiff", "webp"].contains(ext) {
            return .image
        }
        if ["mp4", "mov", "avi", "mkv", "m4v"].contains(ext) {
            return .video
        }
        if ["mp3", "wav", "aac", "m4a", "flac"].contains(ext) {
            return .audio
        }
        if ["pdf", "doc", "docx", "txt", "rtf", "xls", "xlsx", "ppt", "pptx"].contains(ext) {
            return .document
        }
        return .unknown
    }

    func previewFile(_ file: FileResourceModel, from viewController: UIViewController) {
        let fileURL = URL(fileURLWithPath: file.fullSandboxPath)
        let previewType = getPreviewType(for: file)

        switch previewType {
        case .image:
            previewImage(at: fileURL, from: viewController)
        case .video:
            previewVideo(at: fileURL, from: viewController)
        case .document:
            previewDocument(at: fileURL, from: viewController)
        case .audio:
            previewAudio(at: fileURL, from: viewController)
        case .unknown:
            showUnsupportedAlert(from: viewController)
        }
    }

    func previewFiles(_ files: [FileResourceModel], initialIndex: Int, from viewController: UIViewController) {
        let urls = files.map { URL(fileURLWithPath: $0.fullSandboxPath) }
        let previewController = QLPreviewController()
        previewController.dataSource = PreviewDataSource(urls: urls)
        previewController.currentPreviewItemIndex = initialIndex
        viewController.present(previewController, animated: true)
    }

    func getImagePreviewData(for file: FileResourceModel) -> Observable<Data?> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                let url = URL(fileURLWithPath: file.fullSandboxPath)
                let data = try? Data(contentsOf: url)
                DispatchQueue.main.async { observer.onNext(data); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    func getVideoPreviewInfo(for file: FileResourceModel) -> Observable<VideoPreviewInfo> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                let url = URL(fileURLWithPath: file.fullSandboxPath)
                let asset = AVAsset(url: url)
                let duration = CMTimeGetSeconds(asset.duration)
                let durationString: String
                if duration.isFinite && duration > 0 {
                    let minutes = Int(duration) / 60
                    let seconds = Int(duration) % 60
                    durationString = String(format: "%d:%02d", minutes, seconds)
                } else {
                    durationString = "--:--"
                }

                let tracks = asset.tracks(withMediaType: .video)
                var resolution: CGSize?
                var thumbnail: Data?

                if let track = tracks.first {
                    resolution = track.naturalSize
                }

                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                let time = CMTime(seconds: 1, preferredTimescale: 600)
                if let cgImage = try? generator.copyCGImage(at: time, actualTime: nil) {
                    thumbnail = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8)
                }

                let info = VideoPreviewInfo(
                    duration: duration,
                    durationString: durationString,
                    resolution: resolution,
                    thumbnail: thumbnail
                )
                DispatchQueue.main.async { observer.onNext(info); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    // MARK: - Private preview methods

    private func previewImage(at url: URL, from viewController: UIViewController) {
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return }
        let imageVC = UIViewController()
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageVC.view = imageView
        imageVC.modalPresentationStyle = .fullScreen
        viewController.present(imageVC, animated: true)
    }

    private func previewVideo(at url: URL, from viewController: UIViewController) {
        let player = AVPlayer(url: url)
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        viewController.present(playerVC, animated: true) { player.play() }
    }

    private func previewDocument(at url: URL, from viewController: UIViewController) {
        let previewController = QLPreviewController()
        previewController.dataSource = PreviewDataSource(urls: [url])
        viewController.present(previewController, animated: true)
    }

    private func previewAudio(at url: URL, from viewController: UIViewController) {
        let player = AVPlayer(url: url)
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        viewController.present(playerVC, animated: true) { player.play() }
    }

    private func showUnsupportedAlert(from viewController: UIViewController) {
        let alert = UIAlertController(title: R.string.localizable.tip(), message: R.string.localizable.unsupportedFileType(), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: R.string.localizable.oK(), style: .default))
        viewController.present(alert, animated: true)
    }
}

// MARK: - QLPreviewController data source

private final class PreviewDataSource: NSObject, QLPreviewControllerDataSource {
    let urls: [URL]

    init(urls: [URL]) {
        self.urls = urls
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { urls.count }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        urls[index] as QLPreviewItem
    }
}
