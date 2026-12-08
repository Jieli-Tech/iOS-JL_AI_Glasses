//
//  AITranslateHistoryTabBar.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa

/// AI 翻译历史 Tab 栏（复用通用 SegmentTabBar）
final class AITranslateHistoryTabBar: BaseView {

    let selectedTab = BehaviorRelay<AITranslateHistoryTab>(value: .all)

    private let segmentBar = SegmentTabBar()

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(segmentBar)
        segmentBar.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        segmentBar.setTitles(AITranslateHistoryTab.allCases.map { title(for: $0) })
    }

    override func initData() {
        super.initData()

        segmentBar.selectedIndex
            .observe(on: MainScheduler.asyncInstance)
            .map { AITranslateHistoryTab(rawValue: $0) ?? .all }
            .distinctUntilChanged()
            .bind(to: selectedTab)
            .disposed(by: disposeBag)

        selectedTab
            .observe(on: MainScheduler.asyncInstance)
            .map { $0.rawValue }
            .distinctUntilChanged()
            .bind(to: segmentBar.selectedIndex)
            .disposed(by: disposeBag)
    }

    private func title(for tab: AITranslateHistoryTab) -> String {
        switch tab {
        case .all:
            return R.string.localizable.all()
        case .faceToFace:
            return R.string.localizable.faceToFaceTranslation()
        case .simultaneous:
            return R.string.localizable.simultaneousInterpretation()
        }
    }
}
