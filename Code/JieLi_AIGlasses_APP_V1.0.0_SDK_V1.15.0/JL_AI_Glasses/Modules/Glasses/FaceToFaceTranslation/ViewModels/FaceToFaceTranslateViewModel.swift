//
//  FaceToFaceTranslateViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa

/// 面对面翻译页面 ViewModel
final class FaceToFaceTranslateViewModel: NSObject {

    struct Input {
        let viewDidLoad: Observable<Void>
        let pressEvent: Observable<F2FPressEvent>
        let deviceSpeakTap: Observable<Void>
        let backAction: Observable<Void>
    }

    struct Output {
        let messages: Driver<[ChatMessageInfo]>
        let errorMessage: Signal<String>
        let pcmForSpectrogram: Signal<Data>
        let deviceSpeaking: Driver<Bool>
    }

    private let engine = FaceToFaceTranslateEngine()
    private let disposeBag = DisposeBag()

    func configure(sourceCode: String, targetCode: String) {
        engine.configure(sourcePhoneCode: sourceCode, targetGlassesCode: targetCode)
    }

    func transform(input: Input) -> Output {
        input.viewDidLoad
            .take(1)
            .subscribe(onNext: { [weak self] _ in
                self?.engine.enter()
            })
            .disposed(by: disposeBag)

        input.pressEvent
            .subscribe(onNext: { [weak self] event in
                self?.engine.handlePress(event)
            })
            .disposed(by: disposeBag)

        input.deviceSpeakTap
            .subscribe(onNext: { [weak self] in
                self?.engine.toggleDeviceSpeaking()
            })
            .disposed(by: disposeBag)

        input.backAction
            .subscribe(onNext: { [weak self] in
                self?.terminate()
            })
            .disposed(by: disposeBag)

        return Output(
            messages: engine.messagesRelay.asDriver(),
            errorMessage: engine.errorRelay.asSignal(),
            pcmForSpectrogram: engine.phonePCMRelay.asSignal(),
            deviceSpeaking: engine.deviceSpeakingRelay.asDriver()
        )
    }

    func terminate() {
        engine.terminate()
    }
}
