//
//  SimultaneousViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JLLogHelper
import Toast_Swift

final class SimultaneousViewController: BaseViewController {

    // MARK: - 属性

    /// 从 SimultaneousLanguageViewController 传入的语言选择结果（初始化时使用）
    var languageViewModel: SimultaneousLanguageViewModel?
    private let vm = SimultaneousViewModel()
    /// 保存当前语言配置用于弹窗中编辑
    private let currentLangVM = SimultaneousLanguageViewModel()

    // MARK: - 子视图

    private let spectrogramView = SpectrogramView()
    private let timeHeaderView = TimeHeaderView()
    private let bottomView = SimulTraBottomView()
    private let subTable = UITableView()
    private let speakBtn = UIButton()

    private var backActionTriggered = false

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        configureViewModel()
        bindViewModel()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // 侧滑返回触发 terminate
        if !backActionTriggered, isMovingFromParent {
            vm.terminate()
        }
    }

    // MARK: - UI 初始化

    override func initUI() {
        super.initUI()
        view.backgroundColor = .eHex("#FFFFFF")

        speakBtn.setImage(R.image.icon_voice(), for: .normal)
        timeHeaderView.configImage(
            R.image.translation_icon_glasses()!,
            R.image.translation_icon_phone()!
        )
        if let vm = languageViewModel {
            timeHeaderView.configText(
                vm.targetLanguage.value?.name ?? "",
                vm.sourceLanguage.value?.name ?? ""
            )
        }

        spectrogramView.layer.cornerRadius = 4
        spectrogramView.layer.masksToBounds = true

        subTable.register(TranslateSimuCell.self, forCellReuseIdentifier: "TranslateSimuCell")
        subTable.separatorStyle = .none
        subTable.rowHeight = UITableView.automaticDimension
        subTable.estimatedRowHeight = 60
        subTable.keyboardDismissMode = .interactive
        subTable.allowsSelection = false
        subTable.backgroundColor = .clear

        view.addSubview(timeHeaderView)
        view.addSubview(spectrogramView)
        view.addSubview(subTable)
        view.addSubview(bottomView)
        view.addSubview(speakBtn)

        timeHeaderView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.titleLab.snp.centerY).offset(-10)
            make.centerX.equalTo(navigationView.snp.centerX)
        }

        speakBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.width.height.equalTo(26)
            make.centerY.equalTo(timeHeaderView.snp.centerY)
        }

        spectrogramView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(16)
            make.top.equalTo(timeHeaderView.snp.bottom).offset(4)
            make.height.equalTo(40)
        }

        subTable.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(spectrogramView.snp.bottom).offset(8)
            make.bottom.equalTo(bottomView.snp.top).offset(-4)
        }

        bottomView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.height.equalTo(60)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).inset(4)
        }
    }

    // MARK: - 配置 VM

    private func configureViewModel() {
        guard let langVM = languageViewModel else { return }
        // 同步初始语言到弹窗编辑 VM
        if let src = langVM.sourceLanguage.value { currentLangVM.selectSourceLanguage(src) }
        if let tgt = langVM.targetLanguage.value { currentLangVM.selectTargetLanguage(tgt) }
        currentLangVM.switchMode(langVM.translationMode.value)

        vm.configure(
            sourceCode: langVM.sourceLanguage.value?.code ?? "zh",
            targetCode: langVM.targetLanguage.value?.code ?? "en",
            mode: langVM.translationMode.value
        )
    }

    // MARK: - 绑定

    private func bindViewModel() {
        let input = SimultaneousViewModel.Input(
            viewDidLoad: Observable.just(()),
            togglePlayPause: bottomView.controlBtn.rx.tap.asObservable(),
            stopSession: bottomView.stopBtn.rx.tap.asObservable(),
            backAction: navigationView.leftBtn.rx.tap.asObservable(),
            toggleAudioOutput: speakBtn.rx.tap.asObservable()
        )

        let output = vm.transform(input: input)

        // 翻译内容 → TableView
        output.sessions
            .drive(subTable.rx.items(
                cellIdentifier: "TranslateSimuCell",
                cellType: TranslateSimuCell.self
            )) { [weak self] _, session, cell in
                guard let self = self else { return }
                cell.configContent(
                    completedOriginal: session.completedSourceText,
                    completedTranslate: session.completedTargetText,
                    currentOriginal: session.currentSource,
                    currentTranslate: session.currentTarget,
                    isDefinite: session.isCurrentDefinite
                )
            }
            .disposed(by: disposeBag)

        // 自动滚底
        output.sessions
            .skip(1)
            .drive(onNext: { [weak self] sessions in
                guard let self = self, !sessions.isEmpty else { return }
                let last = IndexPath(row: sessions.count - 1, section: 0)
                self.subTable.scrollToRow(at: last, at: .bottom, animated: true)
            })
            .disposed(by: disposeBag)

        // 播放/暂停图标切换
        output.isTranslating
            .drive(onNext: { [weak self] translating in
                let icon = translating ? R.image.icon_pause() : R.image.icon_play()
                self?.bottomView.controlBtn.setImage(icon, for: .normal)
            })
            .disposed(by: disposeBag)

        // 音频下发开关图标
        output.audioOutputEnabled
            .drive(onNext: { [weak self] enabled in
                let icon = enabled ? R.image.icon_voice() : R.image.icon_mute()
                self?.speakBtn.setImage(icon, for: .normal)
            })
            .disposed(by: disposeBag)

        // 计时器
        output.elapsedTime
            .drive(onNext: { [weak self] time in
                self?.timeHeaderView.setTime(time: time)
            })
            .disposed(by: disposeBag)

        // 声波
        output.pcmForSpectrogram
            .emit(onNext: { [weak self] pcmData in
                self?.spectrogramView.appendPCMData(from: pcmData)
            })
            .disposed(by: disposeBag)

        // 错误提示
        output.errorMessage
            .emit(onNext: { [weak self] msg in
                self?.view.makeToast(msg)
            })
            .disposed(by: disposeBag)

        // 语言切换
        timeHeaderView.onLanguageSwitchTapped = { [weak self] in
            self?.showLanguagePopup()
        }

        // 停止 → 退出到 MainViewController
        bottomView.stopBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.backActionTriggered = true
                self?.vm.terminate()
                self?.navigationController?.popToRootViewController(animated: true)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 语言切换弹窗

    private func showLanguagePopup() {
        // 暂停当前会话
        vm.pauseTranslation()

        let langVC = SimultaneousLanguageViewController()
        langVC.isPresentedAsPopup = true
        // 同步当前语言到弹窗 VM
        langVC.setInitialLanguages(
            sourceLanguage: currentLangVM.sourceLanguage.value,
            targetLanguage: currentLangVM.targetLanguage.value,
            mode: currentLangVM.translationMode.value
        )
        langVC.onConfirm = { [weak self] sourceCode, targetCode, mode in
            guard let self = self else { return }
            self.handleLanguageChanged(sourceCode: sourceCode, targetCode: targetCode, mode: mode)
        }

        // 底部弹出样式（iOS 13+ pageSheet）
        langVC.modalPresentationStyle = .pageSheet
        present(langVC, animated: true)
    }

    private func handleLanguageChanged(sourceCode: String, targetCode: String, mode: SimultaneousLanguageViewModel.TranslationMode) {
        JLLogManager.logLevel(.DEBUG, content: "[SimulVC] 语言切换: \(sourceCode)→\(targetCode), mode=\(mode)")
        // 更新弹窗编辑 VM
        if let src = TranslationLanguage.availableLanguages.first(where: { $0.code == sourceCode }) {
            currentLangVM.selectSourceLanguage(src)
        }
        if let tgt = TranslationLanguage.availableLanguages.first(where: { $0.code == targetCode }) {
            currentLangVM.selectTargetLanguage(tgt)
        }
        currentLangVM.switchMode(mode)

        // 更新主 VM
        vm.configure(sourceCode: sourceCode, targetCode: targetCode, mode: mode)

        // 刷新头部语言标签
        let srcName = currentLangVM.sourceLanguage.value?.name ?? ""
        let tgtName = currentLangVM.targetLanguage.value?.name ?? ""
        timeHeaderView.configText(tgtName, srcName)

        // 自动重启翻译
        vm.startTranslation()
    }
}
