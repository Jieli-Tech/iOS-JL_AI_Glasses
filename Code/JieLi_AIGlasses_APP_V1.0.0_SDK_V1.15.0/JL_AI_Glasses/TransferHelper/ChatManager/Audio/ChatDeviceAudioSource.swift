//
//  ChatDeviceAudioSource.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLAudioUnitKit
import JLLogHelper
import RxSwift

/// 设备音频源：设备 Opus 流 → JLOpusDecoder → 16k/16bit/mono PCM
final class ChatDeviceAudioSource: NSObject, ChatAudioSource {

    let pcmChunk = PublishSubject<Data>()

    private let opusInput: Observable<Data>
    private var disposeBag = DisposeBag()
    private var opusDecoder: JLOpusDecoder?
    private var inputFrameCount = 0
    private var outputFrameCount = 0

    // MARK: - 初始化

    init(opusInput: Observable<Data>) {
        self.opusInput = opusInput
        super.init()
    }

    // MARK: - ChatAudioSource

    func start() throws {
        disposeBag = DisposeBag()

        let format = JLOpusFormat.defaultFormats()
        format.hasDataHeader = false
        let decoder = JLOpusDecoder(decoder: format, delegate: self)
        opusDecoder = decoder

        opusInput
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] opusData in
                guard let self = self, let decoder = self.opusDecoder, !opusData.isEmpty else {
                    return
                }
                self.inputFrameCount += 1
                if self.inputFrameCount <= 3 {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] Opus 输入 #\(self.inputFrameCount) len=\(opusData.count)")
                }
                decoder.opusDecoderInputData(opusData)
            })
            .disposed(by: disposeBag)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 设备 Opus 音频源已启动")
    }

    func stop() {
        disposeBag = DisposeBag()
        inputFrameCount = 0
        outputFrameCount = 0
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 设备 Opus 音频源已停止")
    }

    func interrupt() {
        disposeBag = DisposeBag()
        opusDecoder?.delegate = nil
        opusDecoder?.opusOnRelease()
        opusDecoder = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] 设备 Opus 音频源已打断释放")
    }
}

// MARK: - JLOpusDecoderDelegate

extension ChatDeviceAudioSource: JLOpusDecoderDelegate {

    func opusDecoder(_ decoder: JLOpusDecoder, data: Data?, error: Error?) {
        if let error = error {
            JLLogManager.logLevel(.ERROR, content: "[AIChatAudio] Opus 解码失败: \(error.localizedDescription)")
            return
        }
        guard let pcmData = data, !pcmData.isEmpty else { return }
        outputFrameCount += 1
        if outputFrameCount <= 3 {
            JLLogManager.logLevel(.DEBUG, content: "[AIChatAudio] Opus 输出 PCM #\(outputFrameCount) len=\(pcmData.count)")
        }
        pcmChunk.onNext(pcmData)
    }
}
