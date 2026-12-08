//
//  TrackpadGesturesViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import RswiftResources

/// 触控板手势页 Tab
enum TrackpadGestureTab: Int {
    case media = 0
    case call = 1
}

/// 触控板手势行模型
struct TrackpadGestureRow {
    enum RowKind {
        case header(String)
        case item(title: String, value: String, showsArrow: Bool)
        case note(String)
    }
    let kind: RowKind
}

/// 触控板手势页 ViewModel（预留状态/按钮功能更新）
final class TrackpadGesturesViewModel {

    let selectedTab = BehaviorRelay<TrackpadGestureTab>(value: .media)
    let mediaRows = BehaviorRelay<[TrackpadGestureRow]>(value: [])
    let callRows = BehaviorRelay<[TrackpadGestureRow]>(value: [])

    init() {
        configureDefaults()
    }

    private func configureDefaults() {
        mediaRows.accept([
            .init(kind: .item(title: R.string.localizable.singleFingerDoubleTap(), value: R.string.localizable.playPause(), showsArrow: false)),
            .init(kind: .item(title: R.string.localizable.singleFingerTripleTap(), value: R.string.localizable.nextTrack(), showsArrow: false)),
            .init(kind: .item(title: R.string.localizable.singleFingerLongPress(), value: R.string.localizable.wakeVoiceAssistant(), showsArrow: true)),
            .init(kind: .item(title: R.string.localizable.twoFingerLongPress(), value: R.string.localizable.playRecommendedPlaylist(), showsArrow: true)),
            .init(kind: .note(R.string.localizable.whileOnlineMusicIsPlayingTwoFingerLongPressCanExitMusic())),
            .init(kind: .item(title: R.string.localizable.singleFingerSwipeForwardBackward(), value: R.string.localizable.adjustVolume(), showsArrow: true)),
            .init(kind: .note(R.string.localizable.swipeForwardIncreasesVolumeBackwardDecreasesVolume()))
        ])

        callRows.accept([
            .init(kind: .header(R.string.localizable.incomingCall())),
            .init(kind: .item(title: R.string.localizable.singleFingerDoubleTap(), value: R.string.localizable.answer(), showsArrow: false)),
            .init(kind: .item(title: R.string.localizable.singleFingerLongPress(), value: R.string.localizable.reject(), showsArrow: false)),
            .init(kind: .header(R.string.localizable.callInProgress())),
            .init(kind: .item(title: R.string.localizable.singleFingerDoubleTap(), value: R.string.localizable.hangUp(), showsArrow: false))
        ])
    }

    // MARK: - 预留更新接口

    func updateMediaRows(_ rows: [TrackpadGestureRow]) {
        mediaRows.accept(rows)
    }

    func updateCallRows(_ rows: [TrackpadGestureRow]) {
        callRows.accept(rows)
    }
}
