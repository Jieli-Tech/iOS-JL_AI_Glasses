//
//  InsetButton.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/19.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit

/// 图文内边距按钮
///
/// `UIButton` 的 `imageEdgeInsets` / `titleEdgeInsets` / `contentEdgeInsets`
/// 自 iOS 15 起已弃用，iOS 27 下会被忽略。本类改用布局方法实现等价效果：
/// - `contentInset`：内容整体内边距
/// - `imageTitleSpacing`：图标与标题的间距（负值表示收紧）
class InsetButton: UIButton {

    /// 内容整体内边距
    var contentInset: UIEdgeInsets = .zero {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    /// 图标与标题间距（负值收紧）
    var imageTitleSpacing: CGFloat = 0 {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        guard size.width > 0, size.height > 0 else { return size }
        var width = size.width + contentInset.left + contentInset.right
        var height = size.height + contentInset.top + contentInset.bottom
        if image(for: state) != nil, title(for: state) != nil {
            width += imageTitleSpacing
        }
        return CGSize(width: width, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard image(for: state) != nil, title(for: state) != nil else { return }

        // 居中排布：图标 + 间距 + 标题
        let imageSize = imageView?.bounds.size ?? .zero
        let titleSize = titleLabel?.bounds.size ?? .zero
        let totalWidth = imageSize.width + imageTitleSpacing + titleSize.width
        let originX = (bounds.width - totalWidth) / 2
        let centerY = bounds.midY

        imageView?.frame = CGRect(
            x: originX,
            y: centerY - imageSize.height / 2,
            width: imageSize.width,
            height: imageSize.height
        )
        titleLabel?.frame = CGRect(
            x: originX + imageSize.width + imageTitleSpacing,
            y: centerY - titleSize.height / 2,
            width: titleSize.width,
            height: titleSize.height
        )
    }
}
