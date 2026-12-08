//
//  EndpointDetector.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 静默端点检测 — 无新音频数据时自动触发结束
class EndpointDetector {
    var onEndpoint: (() -> Void)?

    private let maxCountTime = 5
    private let tickInterval: TimeInterval = 0.1
    private var tickCount = 0
    private var timer: Timer?

    /// 每次收到音频数据时调用，重置倒计时
    func feedAudio() {
        tickCount = 0
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.tickCount += 1
            if self.tickCount >= self.maxCountTime {
                self.timer?.invalidate()
                self.timer = nil
                self.onEndpoint?()
            }
        }
    }

    /// 停止检测
    func reset() {
        tickCount = 0
        timer?.invalidate()
        timer = nil
    }
}
