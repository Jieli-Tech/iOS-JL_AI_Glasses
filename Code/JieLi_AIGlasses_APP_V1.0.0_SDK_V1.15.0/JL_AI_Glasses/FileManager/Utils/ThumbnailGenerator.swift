//
//  ThumbnailGenerator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import AVFoundation
import RxSwift

final class ThumbnailGenerator {

    func generateThumbnail(for file: FileResourceModel) -> Observable<Data?> {
        Observable.create { observer in
            let fileURL = URL(fileURLWithPath: file.fullSandboxPath)
            let ext = file.fileExtension.lowercased()

            DispatchQueue.global(qos: .background).async {
                let imageExtensions = ["png", "jpg", "jpeg", "gif", "heic", "heif", "bmp", "tiff"]
                let videoExtensions = ["mp4", "mov", "avi", "mkv", "m4v"]

                if imageExtensions.contains(ext) {
                    let data = self.thumbnailForImage(at: fileURL)
                    DispatchQueue.main.async { observer.onNext(data); observer.onCompleted() }
                } else if videoExtensions.contains(ext) {
                    self.thumbnailForVideo(at: fileURL) { data in
                        DispatchQueue.main.async { observer.onNext(data); observer.onCompleted() }
                    }
                } else {
                    DispatchQueue.main.async { observer.onNext(nil); observer.onCompleted() }
                }
            }

            return Disposables.create()
        }
    }

    private func thumbnailForImage(at url: URL) -> Data? {
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        let maxDimension: CGFloat = 200
        let scale = min(maxDimension / image.size.width, maxDimension / image.size.height, 1.0)
        if scale < 1.0 {
            let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            UIGraphicsBeginImageContextWithOptions(newSize, false, 0)
            image.draw(in: CGRect(origin: .zero, size: newSize))
            let thumbnail = UIGraphicsGetImageFromCurrentImageContext()
            UIGraphicsEndImageContext()
            return thumbnail?.jpegData(compressionQuality: 0.8)
        }
        return image.jpegData(compressionQuality: 0.8)
    }

    private func thumbnailForVideo(at url: URL, completion: @escaping (Data?) -> Void) {
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 200, height: 200)

        let time = CMTime(seconds: 0, preferredTimescale: 600)
        generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { _, image, _, _, _ in
            if let cgImage = image {
                let uiImage = UIImage(cgImage: cgImage)
                completion(uiImage.jpegData(compressionQuality: 0.8))
            } else {
                completion(nil)
            }
        }
    }
}
