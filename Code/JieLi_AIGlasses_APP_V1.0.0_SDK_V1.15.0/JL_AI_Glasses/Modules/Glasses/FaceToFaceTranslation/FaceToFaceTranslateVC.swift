//
//  FaceToFaceTranslateVC.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa
import RxRelay
import Toast_Swift
import JLLogHelper

class FaceToFaceTranslateVC: BaseViewController {

    /// 从语言选择页传入的语言配置
    var languageViewModel: SimultaneousLanguageViewModel?

    private let vm = FaceToFaceTranslateViewModel()
    private let bottomView = FaceToFaceTraBottomView()
    private let timeHeaderView = TimeHeaderView()
    private let chatView = ChatDialogView()
    private var exitAlert: FaceToFaceExitAlertView?
    private var timer: Timer?
    private var elapsedSeconds = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        canNotPushBack = true
        configureViewModel()
        bindViewModel()
        startTimer()
        JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 页面进入")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopTimer()
    }

    private func configureViewModel() {
        // 语言选择页：sourceLangBtn 对应“眼镜端”，targetLangBtn 对应“手机端”
        // 引擎方向：手机端=源语言，眼镜端=目标语言，因此需要互换语言页的 source/target
        let glassesCode = languageViewModel?.sourceLanguage.value?.code ?? "en"
        let phoneCode = languageViewModel?.targetLanguage.value?.code ?? "zh"
        vm.configure(sourceCode: phoneCode, targetCode: glassesCode)

        let glassesName = languageViewModel?.sourceLanguage.value?.name ?? ""
        let phoneName = languageViewModel?.targetLanguage.value?.name ?? ""
        timeHeaderView.configText(glassesName, phoneName)
        JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 语言配置 手机=\(phoneCode)(\(phoneName)) 眼镜=\(glassesCode)(\(glassesName))")
    }

    private func bindViewModel() {
        let input = FaceToFaceTranslateViewModel.Input(
            viewDidLoad: Observable.just(()),
            pressEvent: bottomView.pressEvent.asObservable(),
            deviceSpeakTap: bottomView.deviceTap.asObservable(),
            backAction: Observable.never()
        )
        let output = vm.transform(input: input)

        output.messages
            .drive(onNext: { [weak self] list in
                self?.chatView.messages.accept(list)
            })
            .disposed(by: disposeBag)

        output.errorMessage
            .emit(onNext: { [weak self] msg in
                self?.view.makeToast(msg)
            })
            .disposed(by: disposeBag)

        output.pcmForSpectrogram
            .emit(onNext: { [weak self] pcm in
                self?.bottomView.spectogramView.appendPCMData(from: pcm)
            })
            .disposed(by: disposeBag)

        output.deviceSpeaking
            .drive(onNext: { [weak self] speaking in
                self?.bottomView.setDeviceSpeaking(speaking)
            })
            .disposed(by: disposeBag)

        // 返回按钮改为自定义退出弹窗
        navigationView.leftBtn.removeTarget(nil, action: nil, for: .allEvents)
        navigationView.leftBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.showExitAlert()
            })
            .disposed(by: disposeBag)
    }

    private func showExitAlert() {
        guard exitAlert == nil else { return }
        let alert = FaceToFaceExitAlertView()
        exitAlert = alert
        view.addSubview(alert)
        alert.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        alert.onCancel = { [weak self] in
            guard let self = self else { return }
            self.exitAlert?.dismiss()
            self.exitAlert = nil
            JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 退出弹窗取消")
        }

        alert.onConfirm = { [weak self] in
            guard let self = self else { return }
            self.exitAlert?.dismiss()
            self.exitAlert = nil
            JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 退出弹窗确认")
            self.exitAndPop()
        }
    }

    private func exitAndPop() {
        stopTimer()
        vm.terminate()
        navigationController?.popViewController(animated: true)
        JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 页面退出")
    }

    // MARK: - 会话计时

    private func startTimer() {
        stopTimer()
        elapsedSeconds = 0
        timeHeaderView.setTime(time: formatTime(elapsedSeconds))
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.elapsedSeconds += 1
            self.timeHeaderView.setTime(time: self.formatTime(self.elapsedSeconds))
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 会话计时开始")
    }

    private func stopTimer() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        JLLogManager.logLevel(.DEBUG, content: "[F2FVC] 会话计时停止")
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = .eHex("#FFFFFF")
        view.addSubview(timeHeaderView)
        view.addSubview(chatView)
        view.addSubview(bottomView)

        timeHeaderView.configSwitch(R.image.translation_icon_change_16()!)

        // 头部左侧=眼镜端，右侧=手机端（与语言选择页/设计稿一致）
        if let glassesIcon = R.image.translation_icon_glasses(),
           let phoneIcon = R.image.translation_icon_phone() {
            timeHeaderView.configImage(glassesIcon, phoneIcon)
        }

        bottomView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(16)
            make.height.equalTo(48)
        }

        timeHeaderView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.titleLab.snp.centerY).offset(-10)
            make.centerX.equalTo(navigationView.snp.centerX)
        }

        chatView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(timeHeaderView.snp.bottom).offset(4)
            make.bottom.equalTo(bottomView.snp.top).offset(-4)
        }
    }
}
