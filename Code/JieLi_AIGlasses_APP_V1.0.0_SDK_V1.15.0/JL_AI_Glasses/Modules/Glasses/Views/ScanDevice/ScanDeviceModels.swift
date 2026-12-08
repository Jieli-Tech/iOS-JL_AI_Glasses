//
//  ScanDeviceModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources
import JL_BLEKit

/// 扫描配对状态
enum ScanPairState {
    /// 搜索中
    case searching
    /// 显示设备列表
    case deviceList([JL_EntityM])
    /// 准备配对（步骤说明）- 可选设备参数
    case preparePair(JL_EntityM?)
    /// 配对中
    case pairing(JL_EntityM)
    /// 配对成功
    case paired(JL_EntityM)
    /// 配对失败
    case pairFailed(JL_EntityM, String)

    var title: String {
        switch self {
        case .searching:
            return R.string.localizable.searchingDevices()
        case .deviceList:
            return R.string.localizable.searchingDevices()
        case .preparePair:
            return R.string.localizable.preparePairing()
        case .pairing:
            return R.string.localizable.pairing()
        case .paired:
            return R.string.localizable.paired()
        case .pairFailed:
            return R.string.localizable.pairFailed()
        }
    }

    var subtitle: String? {
        switch self {
        case .searching:
            return nil
        case .deviceList:
            return R.string.localizable.pleaseSelectGlassesToPair()
        case .preparePair:
            return nil
        case .pairing:
            return nil
        case .paired:
            return nil
        case .pairFailed( _, let message):
            return message
        }
    }
}

/// 配对步骤
enum PairingStep: Int, CaseIterable {
    case step1 = 1
    case step2 = 2
    case step3 = 3

    var title: String {
        switch self {
        case .step1:
            return R.string.localizable.pleaseTurnOnTheGlassesAndConfirmTheBlueIndicatorLightIsFlashing()
        case .step2:
            return R.string.localizable.ifTheBlueIndicatorDoesNotFlashAfterTurningOnFoldTheTempleAndLongPressTheButtonFor8SecondsUntilTheBlueIndicatorFlashes()
        case .step3:
            return R.string.localizable.clickTheNextButtonBelow()
        }
    }

    var imageName: String? {
        switch self {
        case .step1, .step3:
            return nil
        case .step2:
            return "img_glasses_pairing"
        }
    }
}
