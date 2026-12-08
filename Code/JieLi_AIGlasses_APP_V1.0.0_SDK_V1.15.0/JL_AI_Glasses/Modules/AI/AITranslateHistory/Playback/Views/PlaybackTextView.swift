//
//  PlaybackTextView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit

/// 同声传译播放正文：原文 + 译文，当前句橙色高亮
final class PlaybackTextView: BaseView {

    private let scrollView = UIScrollView()
    private let sourceLab = UILabel()
    private let targetLab = UILabel()

    private var sourceRanges: [NSRange] = []
    private var targetRanges: [NSRange] = []
    private var sourceFullText = ""
    private var targetFullText = ""
    private var currentIndex = 0

    private let highlightColor = UIColor.eHex("#F89514")
    private let sourceFont = UIFont.systemFont(ofSize: 14, weight: .medium)
    private let targetFont = UIFont.systemFont(ofSize: 13, weight: .medium)

    override func initUI() {
        super.initUI()
        backgroundColor = .eHex("#F3F4F6")
        layer.cornerRadius = 8
        layer.masksToBounds = true

        scrollView.showsVerticalScrollIndicator = true
        scrollView.alwaysBounceVertical = true
        addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        sourceLab.numberOfLines = 0
        sourceLab.font = sourceFont
        sourceLab.textColor = UIColor.eHex("#000000", alpha: 0.9)

        targetLab.numberOfLines = 0
        targetLab.font = targetFont
        targetLab.textColor = UIColor.eHex("#000000", alpha: 0.5)

        scrollView.addSubview(sourceLab)
        scrollView.addSubview(targetLab)
        sourceLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.left.right.equalToSuperview().inset(12)
            make.width.equalTo(scrollView.snp.width).offset(-24)
        }
        targetLab.snp.makeConstraints { make in
            make.top.equalTo(sourceLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(12)
            make.width.equalTo(scrollView.snp.width).offset(-24)
            make.bottom.equalToSuperview().offset(-12)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(0, scrollView.bounds.width - 24)
        if sourceLab.preferredMaxLayoutWidth != width {
            sourceLab.preferredMaxLayoutWidth = width
        }
        if targetLab.preferredMaxLayoutWidth != width {
            targetLab.preferredMaxLayoutWidth = width
        }
    }

    override var intrinsicContentSize: CGSize {
        let width = max(bounds.width, UIWindowHelper.windowBounds.width - 32) - 24
        let sourceH = sourceLab.attributedText?.boundingRect(
            with: CGSize(width: max(width, 0), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).height ?? 0
        let targetH = targetLab.attributedText?.boundingRect(
            with: CGSize(width: max(width, 0), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).height ?? 0
        let height = 12 + ceil(sourceH) + 8 + ceil(targetH) + 12
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    func setSegments(_ segments: [PlaybackSegment]) {
        var sourceParts: [String] = []
        var targetParts: [String] = []
        sourceRanges.removeAll()
        targetRanges.removeAll()

        var sourceCursor = 0
        var targetCursor = 0

        for segment in segments {
            let sourceText = segment.sourceText
            let targetText = segment.targetText
            sourceParts.append(sourceText)
            targetParts.append(targetText)
            sourceRanges.append(NSRange(location: sourceCursor, length: sourceText.utf16.count))
            targetRanges.append(NSRange(location: targetCursor, length: targetText.utf16.count))
            sourceCursor += sourceText.utf16.count + 1
            targetCursor += targetText.utf16.count + 1
        }

        sourceFullText = sourceParts.joined(separator: " ")
        targetFullText = targetParts.joined(separator: " ")
        currentIndex = 0
        highlight(index: 0)
        invalidateIntrinsicContentSize()
    }

    func highlight(index: Int) {
        currentIndex = max(0, min(index, sourceRanges.count - 1))
        sourceLab.attributedText = buildAttributed(text: sourceFullText, ranges: sourceRanges, font: sourceFont)
        targetLab.attributedText = buildAttributed(text: targetFullText, ranges: targetRanges, font: targetFont)
    }

    /// 根据播放进度比例自动滚动到底部
    func scroll(toProgress progress: CGFloat) {
        let progress = max(0, min(1, progress))
        let maxOffset = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let targetY = maxOffset * progress
        scrollView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
    }

    private func buildAttributed(text: String, ranges: [NSRange], font: UIFont) -> NSAttributedString {
        let attributed = NSMutableAttributedString(string: text)
        attributed.addAttribute(.font, value: font, range: NSRange(location: 0, length: attributed.length))
        if currentIndex >= 0 && currentIndex < ranges.count {
            let range = ranges[currentIndex]
            if range.location + range.length <= attributed.length {
                attributed.addAttribute(.foregroundColor, value: highlightColor, range: range)
            }
        }
        return attributed
    }
}
