//
//  F2FPlaybackBubbleListView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 面对面翻译播放气泡列表（支持当前句高亮与按进度滚动）
final class F2FPlaybackBubbleListView: BaseView {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private var segments: [F2FPlaybackSegment] = []
    private var currentIndex = 0
    private var previousIndex = -1

    private let highlightColor = UIColor.eHex("#F89514")

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        tableView.register(TranslateSpeakView.self, forCellReuseIdentifier: "TranslateSpeakView")
        tableView.separatorStyle = .none
        tableView.backgroundColor = .clear
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 80
        tableView.allowsSelection = false
        tableView.dataSource = self
        tableView.delegate = self

        addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    func setSegments(_ segments: [F2FPlaybackSegment]) {
        self.segments = segments
        currentIndex = 0
        previousIndex = -1
        tableView.reloadData()
        highlight(index: 0)
    }

    func highlight(index: Int) {
        guard !segments.isEmpty else { return }
        let newIndex = max(0, min(index, segments.count - 1))
        guard newIndex != previousIndex else { return }

        var rows: [IndexPath] = []
        if previousIndex >= 0, previousIndex < segments.count {
            rows.append(IndexPath(row: previousIndex, section: 0))
        }
        rows.append(IndexPath(row: newIndex, section: 0))

        previousIndex = newIndex
        currentIndex = newIndex
        tableView.reloadRows(at: rows, with: .none)
    }

    func scroll(toProgress progress: CGFloat) {
        let progress = max(0, min(1, progress))
        let maxOffset = max(0, tableView.contentSize.height - tableView.bounds.height)
        let targetY = maxOffset * progress
        tableView.setContentOffset(CGPoint(x: 0, y: targetY), animated: false)
    }
}

// MARK: - UITableViewDataSource / Delegate

extension F2FPlaybackBubbleListView: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        segments.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "TranslateSpeakView", for: indexPath) as? TranslateSpeakView else {
            return UITableViewCell()
        }

        let segment = segments[indexPath.row]
        let isPhone = segment.speaker == .phone
        let title = isPhone ? R.string.localizable.mobileSide() : R.string.localizable.glassesSide()
        let dotColor = isPhone ? ChatMessageInfo.phoneDotColor : ChatMessageInfo.glassesDotColor

        let isHighlighted = indexPath.row == currentIndex
        let originalColor = isHighlighted ? highlightColor : UIColor.eHex("#000000", alpha: 0.9)
        let translateColor = isHighlighted ? highlightColor : UIColor.eHex("#000000", alpha: 0.5)

        cell.configTitle(title: title, color: dotColor)
        cell.configContent(original: segment.sourceText, originalColor: originalColor, translate: segment.targetText, translateColor: translateColor)
        return cell
    }
}
