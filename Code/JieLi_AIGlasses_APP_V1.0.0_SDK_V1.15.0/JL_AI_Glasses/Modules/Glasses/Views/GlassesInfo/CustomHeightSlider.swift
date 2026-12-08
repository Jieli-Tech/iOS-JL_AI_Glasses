//
//  CustomHeightSlider.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit

/// 自定义高度滑块
/// 支持设置进度条轨道高度
class CustomHeightSlider: UISlider {

    /// 轨道高度，默认 4.0
    var trackHeight: CGFloat = 4.0 {
        didSet {
            setNeedsLayout()
            updateTrackImages()
        }
    }

    /// 圆角半径，默认 4.0
    var trackCornerRadius: CGFloat = 0.0 {
        didSet {
            updateTrackImages()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        // 初始化时设置默认高度
        updateTrackImages()
    }

    /// 重写轨道区域方法，控制轨道高度
    override func trackRect(forBounds bounds: CGRect) -> CGRect {
        let defaultRect = super.trackRect(forBounds: bounds)
        let trackY = defaultRect.midY - trackHeight / 2
        return CGRect(x: defaultRect.origin.x, y: trackY, width: defaultRect.width, height: trackHeight)
    }

    /// 重写 thumb 区域方法，确保 thumb 垂直居中
    override func thumbRect(forBounds bounds: CGRect, trackRect rect: CGRect, value: Float) -> CGRect {
        let defaultRect = super.thumbRect(forBounds: bounds, trackRect: rect, value: value)
        // 保持 thumb 垂直居中
        return defaultRect
    }

    /// 更新轨道图片
    private func updateTrackImages() {
        // 创建指定高度的轨道图片
        let minTrackImage = createTrackImage(color: minimumTrackTintColor ?? .eHex("#3D9AFF"), height: trackHeight)
        let maxTrackImage = createTrackImage(color: maximumTrackTintColor ?? .eHex("#E5E5E5"), height: trackHeight)

        setMinimumTrackImage(minTrackImage, for: .normal)
        setMaximumTrackImage(maxTrackImage, for: .normal)
    }

    /// 创建指定颜色和高度的圆角轨道图片
    private func createTrackImage(color: UIColor?, height: CGFloat) -> UIImage? {
        let safeColor = color ?? .lightGray
        // 使用足够宽度以确保圆角渲染正确
        let width: CGFloat = max(height * 3, trackCornerRadius * 4)
        let cornerRadius = min(trackCornerRadius, height / 2)

        UIGraphicsBeginImageContextWithOptions(CGSize(width: width, height: height), false, UIWindowHelper.screenScale)
        defer { UIGraphicsEndImageContext() }

        // 绘制圆角矩形
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let path = UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius)

        safeColor.setFill()
        path.fill()

        guard let image = UIGraphicsGetImageFromCurrentImageContext() else { return nil }

        // 返回可拉伸的图片 - 只保留中间的点作为拉伸区域，保留圆角
        let capInset = cornerRadius
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: capInset, bottom: 0, right: capInset), resizingMode: .stretch)
    }

    /// 重写 layoutSubviews 确保轨道高度正确
    override func layoutSubviews() {
        super.layoutSubviews()
        // 强制更新轨道区域
        setNeedsDisplay()
    }
}
