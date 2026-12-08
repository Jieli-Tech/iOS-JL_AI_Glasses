//
//  ChatLocalAudioSource.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift

/// 本地麦克风音频源：手机内置麦克风 → 16k/16bit/mono PCM
final class ChatLocalAudioSource: ChatAudioSource {

    let pcmChunk = PublishSubject<Data>()

    private let recorder = JLAudioRecoder.shared

    // MARK: - ChatAudioSource

    func start() throws {
        try recorder.startRecording(frameCallback: { [weak self] data in
            self?.pcmChunk.onNext(data)
        }, config: .default)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 本地麦克风音频源已启动")
    }

    func stop() {
        recorder.stop()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 本地麦克风音频源已停止")
    }

    func interrupt() {
        recorder.stop()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 本地麦克风音频源已打断释放")
    }
}
