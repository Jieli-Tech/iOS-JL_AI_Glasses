//
//  AITranslateHistoryViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

/// AI 翻译历史总览 ViewModel
final class AITranslateHistoryViewModel {

    struct Input {
        let viewDidLoad: Observable<Void>
        let selectTab: Observable<AITranslateHistoryTab>
    }

    struct Output {
        let items: Driver<[AITranslateHistoryItem]>
        let isEmpty: Driver<Bool>
    }

    private let itemsRelay = BehaviorRelay<[AITranslateHistoryItem]>(value: [])
    private let currentTab = BehaviorRelay<AITranslateHistoryTab>(value: .all)
    private var allItems: [AITranslateHistoryItem] = []
    private let disposeBag = DisposeBag()

    func transform(input: Input) -> Output {
        input.viewDidLoad
            .take(1)
            .subscribe(onNext: { [weak self] in
                self?.loadAll()
            })
            .disposed(by: disposeBag)

        input.selectTab
            .bind(to: currentTab)
            .disposed(by: disposeBag)

        currentTab
            .subscribe(onNext: { [weak self] _ in
                self?.applyFilter()
            })
            .disposed(by: disposeBag)

        return Output(
            items: itemsRelay.asDriver(),
            isEmpty: itemsRelay.map { $0.isEmpty }.asDriver(onErrorJustReturn: true)
        )
    }

    // MARK: - 数据加载

    func reload() {
        loadAll()
    }

    private func loadAll() {
        TranslationDataManager.shared.reload()
        FaceToFaceDataManager.shared.reload()

        var items: [AITranslateHistoryItem] = []

        for session in FaceToFaceDataManager.shared.allSessions {
            let first = session.completedMessages.first ?? session.messages.first
            guard let first = first else { continue }
            items.append(AITranslateHistoryItem(
                type: .faceToFace,
                sessionId: session.id,
                createdAt: session.createdAt,
                sourcePreview: first.sourceText,
                targetPreview: first.targetText
            ))
        }

        for session in TranslationDataManager.shared.allSessions {
            guard let first = session.records.first else { continue }
            items.append(AITranslateHistoryItem(
                type: .simultaneous,
                sessionId: session.id,
                createdAt: session.createdAt,
                sourcePreview: first.sourceText,
                targetPreview: first.targetText
            ))
        }

        allItems = items.sorted { $0.createdAt > $1.createdAt }
        JLLogManager.logLevel(.DEBUG, content: "[AIHistory] 加载 \(allItems.count) 条历史会话")
        applyFilter()
    }

    // MARK: - 筛选

    private func applyFilter() {
        switch currentTab.value {
        case .all:
            itemsRelay.accept(allItems)
        case .faceToFace:
            itemsRelay.accept(allItems.filter { $0.type == .faceToFace })
        case .simultaneous:
            itemsRelay.accept(allItems.filter { $0.type == .simultaneous })
        }
    }
}
