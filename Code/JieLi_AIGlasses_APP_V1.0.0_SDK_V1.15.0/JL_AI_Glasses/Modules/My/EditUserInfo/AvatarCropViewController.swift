//
//  AvatarCropViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SnapKit
import UIKit
import RswiftResources

/// 头像裁剪预览页（page_edit_head_step1）
///
/// - 图片铺满全屏，可任意缩放拖动
/// - 居中圆形裁剪框：直径 = 屏宽 - 32pt，带白色环线
/// - 裁剪框外区域使用高斯模糊蒙版
/// - 最小缩放保证图片始终覆盖裁剪区域
final class AvatarCropViewController: BaseViewController {

    // MARK: - Properties

    private let originalImage: UIImage
    private var onCrop: ((UIImage) -> Void)?

    /// 裁剪圆环直径（左右各 16pt padding）
    private var cropDiameter: CGFloat { view.bounds.width - 32 }

    // MARK: - UI

    private let previewScrollView = UIScrollView()
    private let previewImageView = UIImageView()

    /// 高斯模糊蒙层（覆盖裁剪框外区域）
    private let blurEffectView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))

    /// 裁剪圆环（白色描边）
    private let ringLayer = CAShapeLayer()

    /// 底部按钮栏
    private let bottomBar = UIView()
    private let cancelBtn = UIButton(type: .custom)
    private let confirmBtn = UIButton(type: .custom)

    /// 初始最小缩放比例（运行时计算）
    private var calculatedMinZoom: CGFloat = 1.0
    private var didSetupImage = false

    // MARK: - Init

    init(image: UIImage, onCrop: @escaping (UIImage) -> Void) {
        self.originalImage = image
        self.onCrop = onCrop
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.backgroundColor = .black
        setupViews()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateCropOverlay()
        if !didSetupImage {
            didSetupImage = true
            setupImageLayout()
        }
    }

    // MARK: - Layout

    private func setupViews() {
        // 图片 ScrollView — 铺满全屏
        previewScrollView.delegate = self
        previewScrollView.showsHorizontalScrollIndicator = false
        previewScrollView.showsVerticalScrollIndicator = false
        previewScrollView.isUserInteractionEnabled = true
        // TODO(iOS27): 可考虑移除 iOS 15 以下兼容分支
        if #available(iOS 13.0, *) {
            previewScrollView.contentInsetAdjustmentBehavior = .never
        }
        view.addSubview(previewScrollView)
        previewScrollView.snp.makeConstraints { $0.edges.equalToSuperview() }

        previewImageView.image = originalImage
        previewImageView.contentMode = .scaleAspectFill
        previewImageView.clipsToBounds = true
        previewScrollView.addSubview(previewImageView)

        // 高斯模糊蒙层 — 裁剪框外模糊
        blurEffectView.isUserInteractionEnabled = false
        view.addSubview(blurEffectView)
        blurEffectView.snp.makeConstraints { $0.edges.equalToSuperview() }

        // 白色圆环
        ringLayer.fillColor = UIColor.clear.cgColor
        ringLayer.strokeColor = UIColor.white.cgColor
        ringLayer.lineWidth = 2
        blurEffectView.layer.addSublayer(ringLayer)

        // 底部按钮栏
        bottomBar.backgroundColor = .clear
        view.addSubview(bottomBar)
        bottomBar.snp.makeConstraints { mk in
            mk.left.right.bottom.equalToSuperview()
            mk.height.equalTo(80 + view.safeAreaInsets.bottom)
        }

        cancelBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        cancelBtn.setTitleColor(.white, for: .normal)
        cancelBtn.titleLabel?.font = .systemFont(ofSize: 18)
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        bottomBar.addSubview(cancelBtn)
        cancelBtn.snp.makeConstraints { mk in
            mk.left.equalToSuperview().offset(30)
            mk.top.equalToSuperview().offset(20)
        }

        confirmBtn.setTitle(R.string.localizable.confirm(), for: .normal)
        confirmBtn.setTitleColor(.white, for: .normal)
        confirmBtn.titleLabel?.font = .systemFont(ofSize: 18, weight: .medium)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        bottomBar.addSubview(confirmBtn)
        confirmBtn.snp.makeConstraints { mk in
            mk.right.equalToSuperview().offset(-30)
            mk.top.equalToSuperview().offset(20)
        }
    }

    // MARK: - Overlay Update

    /// 更新高斯模糊蒙版及白色圆环
    private func updateCropOverlay() {
        let diameter = cropDiameter
        let circleRect = CGRect(
            x: (view.bounds.width - diameter) / 2,
            y: (view.bounds.height - diameter) / 2,
            width: diameter,
            height: diameter
        )

        // 模糊蒙版：全屏模糊，裁剪圆内透明
        let maskPath = UIBezierPath(rect: blurEffectView.bounds)
        maskPath.append(UIBezierPath(ovalIn: circleRect))
        let maskLayer = CAShapeLayer()
        maskLayer.path = maskPath.cgPath
        maskLayer.fillRule = .evenOdd
        blurEffectView.layer.mask = maskLayer

        // 白色圆环
        ringLayer.path = UIBezierPath(ovalIn: circleRect).cgPath
        ringLayer.frame = blurEffectView.bounds
    }

    /// 计算最小缩放 + 初始居中偏移
    ///
    /// 图片以 scaleAspectFill 铺满整个 ScrollView 后，再放大到
    /// 裁剪圆直径刚好可被图片完整覆盖的最小倍数。
    /// imageView.frame = 图片原始尺寸 × minZoom，初始偏移居中。
    private func setupImageLayout() {
        let imageSize = originalImage.size
        let scrollSize = previewScrollView.bounds.size
        guard imageSize.width > 0, imageSize.height > 0,
              scrollSize.width > 0, scrollSize.height > 0 else { return }

        let diameter = cropDiameter

        // 图片 aspectFill 时的显示比例：取较大的那个比值
        let fillScale = max(scrollSize.width / imageSize.width,
                            scrollSize.height / imageSize.height)

        // 在 fillScale 下，图片的两个维度都需要 ≥ 裁剪圆直径
        let minZoomW = diameter / (imageSize.width * fillScale)
        let minZoomH = diameter / (imageSize.height * fillScale)
        calculatedMinZoom = max(minZoomW, minZoomH, 1.0)

        let zoomedW = imageSize.width * fillScale * calculatedMinZoom
        let zoomedH = imageSize.height * fillScale * calculatedMinZoom

        // imageView 占满完整像素尺寸
        previewImageView.frame = CGRect(x: 0, y: 0, width: zoomedW, height: zoomedH)
        previewScrollView.contentSize = CGSize(width: zoomedW, height: zoomedH)
        previewScrollView.minimumZoomScale = 0.2
        previewScrollView.maximumZoomScale = 3.0
        previewScrollView.zoomScale = calculatedMinZoom

        // 初始偏移居中
        let offsetX = (zoomedW - scrollSize.width) / 2
        let offsetY = (zoomedH - scrollSize.height) / 2
        previewScrollView.contentOffset = CGPoint(x: offsetX, y: offsetY)
    }

    // MARK: - Actions

    @objc private func cancelTapped() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func confirmTapped() {
        guard let cropped = cropImage() else {
            navigationController?.popViewController(animated: true)
            return
        }
        onCrop?(cropped)
        navigationController?.popViewController(animated: true)
    }

    // MARK: - Crop

    /// 将裁剪圆在 view 中的位置映射到原始图片像素坐标后裁剪
    private func cropImage() -> UIImage? {
        let diameter = cropDiameter
        let centerInView = CGPoint(x: view.bounds.midX, y: view.bounds.midY)

        // 裁剪圆心 + 半径 → imageView 坐标系（scroll/zoom/inset 全部由 convert 处理）
        let centerInIV = previewScrollView.convert(centerInView, to: previewImageView)
        let radiusInIV = (diameter / 2) / previewScrollView.zoomScale

        let cropInIV = CGRect(
            x: centerInIV.x - radiusInIV,
            y: centerInIV.y - radiusInIV,
            width: radiusInIV * 2,
            height: radiusInIV * 2
        )

        // imageView.bounds 中以 aspectFill 渲染 → 映射回原始图片像素
        let imgSize = originalImage.size
        let ivSize = previewImageView.bounds.size
        let renderScale = max(ivSize.width / imgSize.width, ivSize.height / imgSize.height)
        let renderW = imgSize.width * renderScale
        let renderH = imgSize.height * renderScale
        let renderX = (ivSize.width - renderW) / 2
        let renderY = (ivSize.height - renderH) / 2

        let pixelScale = originalImage.scale
        let pixelRect = CGRect(
            x: (cropInIV.origin.x - renderX) / renderScale * pixelScale,
            y: (cropInIV.origin.y - renderY) / renderScale * pixelScale,
            width: cropInIV.size.width / renderScale * pixelScale,
            height: cropInIV.size.height / renderScale * pixelScale
        )

        guard let cg = originalImage.cgImage else { return nil }

        // clamp to valid image bounds
        let imgPixelRect = CGRect(x: 0, y: 0,
                                   width: imgSize.width * pixelScale,
                                   height: imgSize.height * pixelScale)
        let clamped = pixelRect.intersection(imgPixelRect)
        guard clamped.width > 1, clamped.height > 1 else { return nil }

        guard let croppedCG = cg.cropping(to: clamped) else { return nil }
        let cropped = UIImage(cgImage: croppedCG, scale: pixelScale,
                               orientation: originalImage.imageOrientation)

        return circularImage(from: cropped)
    }

    private func circularImage(from image: UIImage) -> UIImage? {
        let size = min(image.size.width, image.size.height)
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        UIGraphicsBeginImageContextWithOptions(rect.size, false, image.scale)
        defer { UIGraphicsEndImageContext() }

        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        ctx.addEllipse(in: rect)
        ctx.clip()

        let drawX = (size - image.size.width) / 2
        let drawY = (size - image.size.height) / 2
        image.draw(in: CGRect(x: drawX, y: drawY, width: image.size.width, height: image.size.height))

        return UIGraphicsGetImageFromCurrentImageContext()
    }
}

// MARK: - UIScrollViewDelegate

extension AvatarCropViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return previewImageView
    }

    /// 每次缩放后，通过 contentInset 让 image 在缩小后仍可自由拖拽。
    /// contentInset 撑大可滚动区域，使 image 四角均能触及裁剪圆中心。
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let imgW = previewImageView.frame.width
        let imgH = previewImageView.frame.height
        let svW = scrollView.bounds.width
        let svH = scrollView.bounds.height

        // 可滚动区域至少保证 image 四角能拖到裁剪圆中心
        let minMarginX = max(0, (svW - imgW) / 2 + cropDiameter / 2)
        let minMarginY = max(0, (svH - imgH) / 2 + cropDiameter / 2)

        scrollView.contentInset = UIEdgeInsets(
            top: minMarginY, left: minMarginX,
            bottom: minMarginY, right: minMarginX
        )
    }
}
