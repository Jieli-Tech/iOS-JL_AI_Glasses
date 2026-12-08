//
//  KeyGestureViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import RswiftResources

/// 按键手势页 ViewModel
///
/// 预留用于后续状态更新、按钮功能更新。
final class KeyGestureViewModel {

    // MARK: - 输出（后续可替换为设备配置）

    /// 镜腿展开状态 - 短按动作
    let shortPressAction = BehaviorRelay<String>(value: R.string.localizable.takePhoto())
    /// 镜腿展开状态 - 长按1s动作
    let longPressAction = BehaviorRelay<String>(value: R.string.localizable.startStopRecording())
    /// 镜腿折叠状态 - 长按8s动作
    let foldLongPressAction = BehaviorRelay<String>(value: R.string.localizable.enterPairingMode())
    /// 镜腿折叠状态 - 连按5次再长按3s动作
    let foldResetAction = BehaviorRelay<String>(value: R.string.localizable.restoreFactorySettings())

    // MARK: - 预留更新接口

    func updateShortPressAction(_ text: String) {
        shortPressAction.accept(text)
    }

    func updateLongPressAction(_ text: String) {
        longPressAction.accept(text)
    }

    func updateFoldLongPressAction(_ text: String) {
        foldLongPressAction.accept(text)
    }

    func updateFoldResetAction(_ text: String) {
        foldResetAction.accept(text)
    }
}
