//
//  AIAuthScanViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RswiftResources
import RxCocoa
import RxSwift

/// 扫码错误弹窗内容
struct AIAuthScanAlert {
    let title: String
    let message: String
}

/// AI 认证扫码页 ViewModel
final class AIAuthScanViewModel {

    struct Input {
        /// 扫码捕获到的原始字符串
        let capturedCode: Observable<String>
    }

    struct Output {
        /// 页面提示（toast 文案）
        let toast: Driver<String>
        /// 扫码失败弹窗
        let alert: Driver<AIAuthScanAlert>
        /// 扫码入库成功，通知页面退出
        let finish: Driver<Void>
    }

    private enum ParsedCode {
        case valid(AIAuthMessage)
        case invalid
        case expired
    }

    private let toastRelay = PublishRelay<String>()
    private let alertRelay = PublishRelay<AIAuthScanAlert>()
    private let finishRelay = PublishRelay<Void>()
    private let disposeBag = DisposeBag()

    func transform(input: Input) -> Output {
        input.capturedCode
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] code in
                self?.handleCapturedCode(code)
            })
            .disposed(by: disposeBag)

        return Output(
            toast: toastRelay.asDriver(onErrorDriveWith: .empty()),
            alert: alertRelay.asDriver(onErrorDriveWith: .empty()),
            finish: finishRelay.asDriver(onErrorDriveWith: .empty())
        )
    }

    // MARK: - Private

    private func handleCapturedCode(_ code: String) {
        switch parseCode(code) {
        case .invalid:
            JLLogManager.logLevel(.DEBUG, content: "[AIAuthScan] 二维码格式或内容校验失败")
            alertRelay.accept(AIAuthScanAlert(
                title: R.string.localizable.invalidQRCode(),
                message: R.string.localizable.qrCodeContentCannotBeRecognized()
            ))
        case .expired:
            JLLogManager.logLevel(.DEBUG, content: "[AIAuthScan] 二维码已过期，拒绝入库")
            alertRelay.accept(AIAuthScanAlert(
                title: R.string.localizable.qrCodeExpired(),
                message: R.string.localizable.pleaseObtainANewAuthQRCodeAndScanAgain()
            ))
        case .valid(let message):
            saveAndFinish(message)
        }
    }

    private func saveAndFinish(_ message: AIAuthMessage) {
        guard AIAuthStore.shared.save(message) else {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthScan] 认证信息保存失败")
            alertRelay.accept(AIAuthScanAlert(
                title: R.string.localizable.failedToSaveAuthInfo(),
                message: R.string.localizable.pleaseTryAgain()
            ))
            return
        }
        // 入库后必须确认凭证已实际生效，避免过期或异常数据被误判为授权成功
        guard TranslateKeyManager.shared.refreshFromAuthStore() else {
            AIAuthStore.shared.clear()
            JLLogManager.logLevel(.ERROR, content: "[AIAuthScan] 凭证应用失败，已清理本次入库")
            alertRelay.accept(AIAuthScanAlert(
                title: R.string.localizable.qrCodeExpired(),
                message: R.string.localizable.pleaseObtainANewAuthQRCodeAndScanAgain()
            ))
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIAuthScan] 认证信息保存成功")
        toastRelay.accept(R.string.localizable.scanSucceededAuthInfoSaved())
        // 仅在凭证确认生效后广播，供认证门禁（AIAuthGate）等监听方放行
        NotificationCenter.default.post(name: .aiAuthScanSucceeded, object: nil)
        finishRelay.accept(())
    }

    /// 解析扫码内容：Base64 → JSON → AIAuthMessage，并校验格式与有效期
    private func parseCode(_ code: String) -> ParsedCode {
        guard let data = Data(base64Encoded: code),
              let message = try? JSONDecoder().decode(AIAuthMessage.self, from: data),
              message.isWellFormed else {
            return .invalid
        }
        guard message.isExpired() == false else { return .expired }
        return .valid(message)
    }
}
