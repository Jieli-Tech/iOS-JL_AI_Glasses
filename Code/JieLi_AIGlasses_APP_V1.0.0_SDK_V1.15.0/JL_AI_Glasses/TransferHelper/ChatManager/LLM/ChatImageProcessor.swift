//
//  ChatImageProcessor.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxSwift
import UIKit

/// 云端识图前的图片预处理
///
/// 职责：限制最长边、压缩字节数，并按阈值决定 Base64 内联或 Files API 上传。
enum ChatImageProcessor {

    /// 预处理图片并返回可直接编码进 LLM 请求的 content part
    static func prepare(data: Data,
                        mimeType: String,
                        config: ChatConfig.Image,
                        uploader: ChatImageUploading) -> Observable<ChatContentPart> {
        let maxPixelSize = config.imagePixelLimit ?? 2048
        let inlineMaxBase64Bytes = config.base64MaxBytes
        let maxUploadBytes = config.requestBodyMaxBytes
        return Observable.create { observer in
            let bag = CompositeDisposable()
            let work = DispatchWorkItem {
                guard !bag.isDisposed else { return }

                guard let image = UIImage(data: data) else {
                    JLLogManager.logLevel(.ERROR, content: "[AIChatImage] 图片解码失败 bytes=\(data.count) mime=\(mimeType)")
                    observer.onError(ChatError.deviceReadFailed)
                    return
                }

                guard let compressed = compress(image,
                                                maxPixelSize: maxPixelSize,
                                                maxBytes: maxUploadBytes) else {
                    let text = "[AIChatImage] 图片压缩后仍超限 original=\(data.count)B limit=\(maxUploadBytes)B"
                    JLLogManager.logLevel(.ERROR, content: text)
                    observer.onError(ChatError.imageTooLarge)
                    return
                }
                guard !bag.isDisposed else { return }

                let base64Bytes = base64Length(for: compressed.count)
                let compressLog = "[AIChatImage] 压缩完成 original=\(data.count)B compressed=\(compressed.count)B "
                    + "base64≈\(base64Bytes)B maxEdge=\(maxPixelSize) inlineLimit=\(inlineMaxBase64Bytes)B"
                JLLogManager.logLevel(.DEBUG, content: compressLog)

                if base64Bytes <= inlineMaxBase64Bytes {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatImage] 走 Base64 内联 base64≈\(base64Bytes)B")
                    observer.onNext(.image(data: compressed, mimeType: "image/jpeg"))
                    observer.onCompleted()
                    return
                }

                let uploadText = "[AIChatImage] 超过内联阈值，走 Files API compressed=\(compressed.count)B"
                JLLogManager.logLevel(.DEBUG, content: uploadText)
                let uploadDisposable = uploader.upload(compressed, mimeType: "image/jpeg")
                    .subscribe(onNext: { uploaded in
                        observer.onNext(.uploadedImage(data: compressed,
                                                       mimeType: "image/jpeg",
                                                       uploaded: uploaded))
                        observer.onCompleted()
                    }, onError: { error in
                        observer.onError(error)
                    })
                _ = bag.insert(uploadDisposable)
            }
            DispatchQueue.global(qos: .userInitiated).async(execute: work)
            _ = bag.insert(Disposables.create { work.cancel() })
            return bag
        }
    }

    // MARK: - Private

    /// 按最长边缩放后逐级降低 JPEG 质量，直到满足字节上限
    private static func compress(_ image: UIImage, maxPixelSize: Int, maxBytes: Int) -> Data? {
        let pixelLimit = max(256, maxPixelSize)
        let scales: [CGFloat] = [1.0, 0.75, 0.5]
        let qualities: [CGFloat] = [0.85, 0.7, 0.55, 0.4]

        for scale in scales {
            let targetEdge = max(256, Int(CGFloat(pixelLimit) * scale))
            let resized = resize(image, maxPixelSize: targetEdge)
            for quality in qualities {
                if let data = resized.jpegData(compressionQuality: quality), data.count <= maxBytes {
                    return data
                }
            }
        }
        return nil
    }

    /// 等比缩放到最长边不超过 maxPixelSize；已满足时仅规范尺寸
    private static func resize(_ image: UIImage, maxPixelSize: Int) -> UIImage {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let maxSide = max(pixelWidth, pixelHeight)
        guard maxSide > 0 else { return image }

        let ratio = min(1.0, CGFloat(maxPixelSize) / maxSide)
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * ratio)),
            height: max(1, floor(pixelHeight * ratio))
        )
        if targetSize.width == pixelWidth, targetSize.height == pixelHeight {
            return image
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Base64 编码后的字符数（含 padding）
    private static func base64Length(for byteCount: Int) -> Int {
        return ((byteCount + 2) / 3) * 4
    }
}
