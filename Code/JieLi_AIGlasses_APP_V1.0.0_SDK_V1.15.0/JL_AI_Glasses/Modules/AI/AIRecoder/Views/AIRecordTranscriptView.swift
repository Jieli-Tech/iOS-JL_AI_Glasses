//
//  AIRecordTranscriptView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RxCocoa
import RxSwift
import SnapKit
import UIKit

/// 录音转写完成后的对话列表
final class AIRecordTranscriptView: BaseView {

    let messages = BehaviorRelay<[AIRecordDialogCellModel]>(value: [])

    private let tableView: UITableView = {
        let tv = UITableView()
        tv.register(AIRecordDialogCell.self, forCellReuseIdentifier: "AIRecordDialogCell")
        tv.separatorStyle = .none
        tv.backgroundColor = .clear
        tv.showsVerticalScrollIndicator = false
        tv.estimatedRowHeight = 72
        tv.rowHeight = UITableView.automaticDimension
        return tv
    }()

    private var models: [AIRecordDialogCellModel] = []
    private var highlightedIndex = 0
    private var isUserInteracting = false
    private var autoScrollEnabled = false

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    override func initData() {
        super.initData()
        tableView.dataSource = self
        tableView.delegate = self

        messages
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] models in
                guard let self = self else { return }
                self.models = models
                self.tableView.reloadData()
                if !models.isEmpty {
                    self.tableView.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: false)
                }
            })
            .disposed(by: disposeBag)
    }

    func setAutoScrollEnabled(_ enabled: Bool) {
        autoScrollEnabled = enabled
    }

    func setHighlightedIndex(_ index: Int) {
        guard !models.isEmpty else { return }
        let newIndex = max(0, min(index, models.count - 1))
        guard newIndex != highlightedIndex else { return }

        var reloadIndexes: [IndexPath] = []
        if highlightedIndex >= 0, highlightedIndex < models.count {
            models[highlightedIndex].isHighlighted = false
            reloadIndexes.append(IndexPath(row: highlightedIndex, section: 0))
        }
        if newIndex >= 0, newIndex < models.count {
            models[newIndex].isHighlighted = true
            reloadIndexes.append(IndexPath(row: newIndex, section: 0))
        }

        highlightedIndex = newIndex
        tableView.reloadRows(at: reloadIndexes, with: .none)
        scrollToHighlightedRowIfNeeded(animated: true)
    }

    private func scrollToHighlightedRowIfNeeded(animated: Bool) {
        guard autoScrollEnabled else { return }
        guard !isUserInteracting else { return }
        guard highlightedIndex >= 0, highlightedIndex < models.count else { return }

        let indexPath = IndexPath(row: highlightedIndex, section: 0)
        let cellRect = tableView.rectForRow(at: indexPath)
        let visibleRect = CGRect(origin: tableView.contentOffset, size: tableView.bounds.size)

        if CGRectContainsRect(visibleRect, cellRect) {
            return
        }
        if cellRect.minY < visibleRect.minY {
            tableView.scrollToRow(at: indexPath, at: .top, animated: animated)
        } else {
            tableView.scrollToRow(at: indexPath, at: .bottom, animated: animated)
        }
    }
}

// MARK: - UITableViewDataSource

extension AIRecordTranscriptView: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        models.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "AIRecordDialogCell", for: indexPath) as? AIRecordDialogCell else {
            return UITableViewCell()
        }
        let model = models[indexPath.row]
        cell.configure(with: model)
        return cell
    }
}

// MARK: - UITableViewDelegate / UIScrollViewDelegate

extension AIRecordTranscriptView: UITableViewDelegate, UIScrollViewDelegate {

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        isUserInteracting = true
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            isUserInteracting = false
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        isUserInteracting = false
    }
}
