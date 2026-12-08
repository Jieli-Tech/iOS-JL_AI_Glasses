//
//  ImagePreviewView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit

class ImagePreviewView: BaseView {

    // MARK: - 回调

    var onSingleTap: (() -> Void)?
    var onLongPress: ((UIImage?) -> Void)?

    // MARK: - Subviews

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.minimumZoomScale = 1.0
        sv.maximumZoomScale = 3.0
        sv.showsHorizontalScrollIndicator = false
        sv.showsVerticalScrollIndicator = false
        sv.contentInsetAdjustmentBehavior = .never
        sv.bouncesZoom = true
        return sv
    }()

    private let imageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.clipsToBounds = true
        return iv
    }()

    private lazy var doubleTapGesture: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        gesture.numberOfTapsRequired = 2
        return gesture
    }()

    private var singleTapGesture: UITapGestureRecognizer?
    private var longPressGesture: UILongPressGestureRecognizer?

    // MARK: - Lifecycle

    override func initUI() {
        super.initUI()
        backgroundColor = .black

        scrollView.delegate = self
        addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        scrollView.addSubview(imageView)
        scrollView.addGestureRecognizer(doubleTapGesture)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scrollView.zoomScale == scrollView.minimumZoomScale else { return }
        updateImageFrame()
        updateContentInset()
    }

    // MARK: - Public

    func loadImage(from url: URL) {
        guard let image = UIImage(contentsOfFile: url.path) else { return }
        loadImage(image)
    }

    func loadImage(_ image: UIImage) {
        imageView.image = image
        scrollView.setZoomScale(1.0, animated: false)
        updateImageFrame()
        updateContentInset()
    }

    func setInteractionHandlers(onSingleTap: (() -> Void)?,
                                onLongPress: ((UIImage?) -> Void)?) {
        self.onSingleTap = onSingleTap
        self.onLongPress = onLongPress

        if singleTapGesture == nil {
            let gesture = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            gesture.require(toFail: doubleTapGesture)
            scrollView.addGestureRecognizer(gesture)
            singleTapGesture = gesture
        }
        if longPressGesture == nil {
            let gesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
            gesture.minimumPressDuration = 0.5
            scrollView.addGestureRecognizer(gesture)
            longPressGesture = gesture
        }
    }

    func resetZoom() {
        scrollView.setZoomScale(1.0, animated: false)
    }

    // MARK: - Private

    private func updateImageFrame() {
        guard let image = imageView.image else {
            imageView.frame = scrollView.bounds
            scrollView.contentSize = scrollView.bounds.size
            return
        }
        let viewSize = scrollView.bounds.size
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        let imageSize = image.size
        let widthRatio = viewSize.width / imageSize.width
        let heightRatio = viewSize.height / imageSize.height
        let scale = min(widthRatio, heightRatio)
        let scaledSize = CGSize(
            width: imageSize.width * scale,
            height: imageSize.height * scale
        )
        imageView.frame = CGRect(origin: .zero, size: scaledSize)
        scrollView.contentSize = scaledSize
    }

    private func updateContentInset() {
        let offsetX = max((scrollView.bounds.width - scrollView.contentSize.width) * 0.5, 0)
        let offsetY = max((scrollView.bounds.height - scrollView.contentSize.height) * 0.5, 0)
        scrollView.contentInset = UIEdgeInsets(top: offsetY, left: offsetX, bottom: offsetY, right: offsetX)
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > scrollView.minimumZoomScale {
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let targetScale: CGFloat = min(scrollView.maximumZoomScale, 2.0)
            let rect = zoomRect(for: targetScale, center: point)
            scrollView.zoom(to: rect, animated: true)
        }
    }

    @objc private func handleSingleTap(_: UITapGestureRecognizer) {
        onSingleTap?()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onLongPress?(imageView.image)
    }

    /// Calculate zoom rect centered on tap point
    private func zoomRect(for scale: CGFloat, center: CGPoint) -> CGRect {
        let width = scrollView.frame.width / scale
        let height = scrollView.frame.height / scale
        return CGRect(
            x: center.x - width / 2,
            y: center.y - height / 2,
            width: width,
            height: height
        )
    }
}

// MARK: - UIScrollViewDelegate

extension ImagePreviewView: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        updateContentInset()
    }
}
