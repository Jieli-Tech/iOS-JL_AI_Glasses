//
//  ChatAudioSource.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

/// 音频源抽象：统一输出 16k/16bit/mono PCM
protocol ChatAudioSource: AnyObject {

    /// PCM 数据流（16k/16bit/mono）
    var pcmChunk: PublishSubject<Data> { get }

    /// 启动音频源
    func start() throws

    /// 停止音频源
    func stop()

    /// 打断时立刻释放，不等待完成
    func interrupt()
}

/// 音频源工厂：按输入模式选择设备 Opus 源或本地麦克风源
enum ChatAudioSourceFactory {

    /// - Parameters:
    ///   - mode: 输入模式
    ///   - opusInput: 设备 Opus 数据流（device 模式必传，来自 ChatDeviceBridge 的 audioData 事件）
    static func make(mode: ChatInputMode, opusInput: Observable<Data>?) -> ChatAudioSource {
        switch mode {
        case .device:
            return ChatDeviceAudioSource(opusInput: opusInput ?? Observable.empty())
        case .localMic:
            return ChatLocalAudioSource()
        }
    }
}
