//
//  AIRecordDetailViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import RswiftResources
import SnapKit
import Toast_Swift
import UIKit
import ZIPFoundation

/// 录音详情页（未转文字状态下进入）
final class AIRecordDetailViewController: BaseViewController {

    /// 数据变化（重命名/删除）后通知上一页刷新
    var onDataChanged: (() -> Void)?

    private var item: AITranslateRecordItem
    private let vm: AIRecordDetailViewModel
    private var moreMenuView: AIRecordMoreMenuView?
    private var waitingView: AIRecordWaitingView?
    private var transcribeCoordinator: AIRecordTranscribeCoordinator?
    private var transcribeBag = DisposeBag()
    private var isTranscriptMode = false
    private var transcriptDuration: TimeInterval = 0

    private let headerView = AIRecordDetailHeaderView()
    private let waveformView = WaveformView()
    private let transcriptView = AIRecordTranscriptView()
    private let controlBar = AIRecordPlaybackControlBar()
    private let playbackVM = RecognitionPlaybackViewModel()

    private let turnTextButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_turn_text(), for: .normal)
        btn.contentMode = .scaleAspectFit
        return btn
    }()

    private let navTitleLabel: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.transcribe()
        lab.font = UIFont(name: "PingFangSC-Semibold", size: 14) ?? .systemFont(ofSize: 14, weight: .semibold)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    /// 图片 + 文字整体可点击（通过 Tap 手势统一响应，避免 UIButton 图文布局的截断问题）
    private lazy var navTitleContainer: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [turnTextButton, navTitleLabel])
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.isUserInteractionEnabled = true
        turnTextButton.isUserInteractionEnabled = false
        return stack
    }()

    // MARK: - Init

    init(item: AITranslateRecordItem) {
        self.item = item
        vm = AIRecordDetailViewModel(item: item)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func initData() {
        super.initData()
        // 进入详情时同步一次最新状态，避免外部刚完成转写仍展示旧页面
        if let latest = AIRecordDataManager.shared.loadItems().first(where: { $0.id == item.id }) {
            item = latest
        }
        bindExternalTranscription()
        navigationView.title = ""

        navigationView.addSubview(navTitleContainer)
        navTitleContainer.snp.makeConstraints { make in
            make.centerY.equalTo(navigationView.titleLab)
            make.right.equalTo(navigationView.rightBtn.snp.left).offset(-16)
        }

        turnTextButton.snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }

        navigationView.rightBtn.isHidden = false
        navigationView.rightBtn.setImage(R.image.icon_more(), for: .normal)
        navigationView.rightBtn.contentMode = .scaleAspectFit
        navigationView.rightInsetBase = 30
        navigationView.rightBtn.snp.updateConstraints { make in
            make.right.equalToSuperview().inset(30)
        }

        navTitleContainer.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(turnTextTapped)))
        navigationView.rightBtn.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = UIColor.eHex("#FFFFFF")

        view.addSubview(headerView)
        view.addSubview(waveformView)
        view.addSubview(transcriptView)
        view.addSubview(controlBar)

        headerView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.equalToSuperview()
        }

        waveformView.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.height.equalTo(410)
            make.top.equalTo(headerView.snp.bottom).offset(42)
        }

        transcriptView.snp.makeConstraints { make in
            make.top.equalTo(headerView.snp.bottom).offset(8)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(controlBar.snp.top).offset(-8)
        }

        controlBar.snp.makeConstraints { make in
            make.height.equalTo(106)
            make.left.right.bottom.equalToSuperview()
        }

        headerView.configure(title: item.title, date: item.date, time: item.time)

        if item.isTranscribed, !item.recognitionSessionId.isEmpty {
            waveformView.isHidden = true
            transcriptView.isHidden = false
            switchToTranscriptMode(sessionId: item.recognitionSessionId)
        } else {
            transcriptView.isHidden = true
            setupBindings()
            vm.load()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        vm.stopAndCleanup()
        playbackVM.stop()
    }

    // MARK: - Bindings

    private func setupBindings() {
        waveformView.samplesPerSecond = vm.samplesPerSecond
        waveformView.onScrub = { [weak self] time in
            self?.vm.seek(to: time)
        }

        vm.amplitudesRelay
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] amplitudes in
                self?.waveformView.samples = amplitudes
            })
            .disposed(by: disposeBag)

        vm.currentTimeRelay
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] currentTime in
                self?.waveformView.currentTime = currentTime
            })
            .disposed(by: disposeBag)

        Observable.combineLatest(vm.currentTimeRelay, vm.durationRelay, vm.progressRelay, vm.isPlayingRelay)
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] current, duration, progress, isPlaying in
                self?.controlBar.configure(
                    currentTime: self?.formatTime(current) ?? "00:00",
                    totalTime: self?.formatTime(duration) ?? "00:00",
                    progress: progress,
                    isPlaying: isPlaying
                )
            })
            .disposed(by: disposeBag)

        vm.errorRelay
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] message in
                self?.showError(message)
            })
            .disposed(by: disposeBag)

        bindControlBarToWaveform()
    }

    private func bindControlBarToWaveform() {
        controlBar.onPlayPause = { [weak self] in
            self?.vm.togglePlayPause()
        }
        controlBar.onRewind = { [weak self] in
            self?.vm.seekBackward15()
        }
        controlBar.onForward = { [weak self] in
            self?.vm.seekForward15()
        }
        controlBar.onSeek = { [weak self] progress in
            self?.vm.seek(toProgress: progress)
        }
    }

    private func bindControlBarToTranscript() {
        Observable.combineLatest(playbackVM.currentTimeRelay, playbackVM.totalDurationRelay, playbackVM.isPlayingRelay)
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] current, duration, isPlaying in
                guard let self = self else { return }
                self.transcriptDuration = duration
                let progress: Float = duration > 0 ? Float(current / duration) : 0
                self.controlBar.configure(
                    currentTime: self.formatTime(current),
                    totalTime: self.formatTime(duration),
                    progress: progress,
                    isPlaying: isPlaying
                )
            })
            .disposed(by: transcribeBag)

        playbackVM.currentSegmentIndexRelay
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] index in
                self?.transcriptView.setHighlightedIndex(index)
            })
            .disposed(by: transcribeBag)

        playbackVM.isPlayingRelay
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] isPlaying in
                self?.transcriptView.setAutoScrollEnabled(isPlaying)
            })
            .disposed(by: transcribeBag)

        controlBar.onPlayPause = { [weak self] in
            self?.playbackVM.togglePlayPause()
        }
        controlBar.onRewind = { [weak self] in
            self?.playbackVM.seekBackward15()
        }
        controlBar.onForward = { [weak self] in
            self?.playbackVM.seekForward15()
        }
        controlBar.onSeek = { [weak self] progress in
            guard let self = self else { return }
            let target = self.transcriptDuration * Double(progress)
            self.playbackVM.seek(to: target)
        }
    }

    // MARK: - 导航按钮

    @objc private func turnTextTapped() {
        guard !RecognitionEngine.shared.isRecognizing else {
            view.makeToast(R.string.localizable.transcribingPleaseWaitForTheCurrentTaskToFinish())
            return
        }
        if item.isTranscribed {
            showResetConfirmView()
        } else {
            showConvertTranslateView()
        }
    }

    private func showResetConfirmView() {
        let resetView = AIRecordResetConfirmView()
        resetView.onConfirm = { [weak self] in
            self?.showConvertTranslateView()
        }
        resetView.show()
    }

    // MARK: - 外部转写

    private func bindExternalTranscription() {
        RecognitionEngine.shared.events
            .observe(on: MainScheduler.asyncInstance)
            .filter { [weak self] event in
                guard let self = self else { return false }
                return event.recordItemId == self.item.id
            }
            .subscribe(onNext: { [weak self] event in
                self?.handleExternalRecognition(event)
            })
            .disposed(by: disposeBag)
    }

    private func handleExternalRecognition(_ event: RecognitionEvent) {
        switch event.state {
        case .persisted:
            // 本页发起的转写由 handleTranscribe 处理；这里只处理外部完成
            guard transcribeCoordinator == nil, !isTranscriptMode else { return }
            promptUpdateAfterExternalTranscription(sessionId: event.sessionId)
        default:
            break
        }
    }

    private func promptUpdateAfterExternalTranscription(sessionId: String) {
        let alert = UIAlertController(
            title: R.string.localizable.audioTranscriptionAlreadyCompleted(),
            message: R.string.localizable.transcriptionIsCompleteUpdateTheCurrentPage(),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.confirm(), style: .default) { [weak self] _ in
            self?.applyExternalTranscription(sessionId: sessionId)
        })
        present(alert, animated: true)
    }

    private func applyExternalTranscription(sessionId: String) {
        // 刷新前先停止当前音频播放，避免新旧内容同时播放
        vm.stopAndCleanup()
        playbackVM.stop()

        if let latest = AIRecordDataManager.shared.loadItems().first(where: { $0.id == item.id }) {
            item = latest
        }
        isTranscriptMode = false
        transcribeBag = DisposeBag()
        switchToTranscriptMode(sessionId: sessionId)
        onDataChanged?()
    }

    // MARK: - 转写流程

    private func showConvertTranslateView() {
        guard !RecognitionEngine.shared.isRecognizing else {
            view.makeToast(R.string.localizable.transcribingPleaseWaitForTheCurrentTaskToFinish())
            return
        }
        let convertView = ConvertTranslateView()
        convertView.onSubmit = { [weak self] config in
            self?.startTranscription(config: config)
        }
        convertView.show()
    }

    private func startTranscription(config: ConvertTranslateConfig) {
        let coordinator = AIRecordTranscribeCoordinator(item: item)
        transcribeCoordinator = coordinator

        showWaitingView(estimatedUploadSeconds: coordinator.estimatedUploadSeconds)

        transcribeBag = DisposeBag()
        coordinator.state
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] state in
                self?.handleTranscribe(state: state)
            })
            .disposed(by: transcribeBag)

        coordinator.start(config: config)
    }

    private func handleTranscribe(state: AIRecordTranscribeState) {
        switch state {
        case .transcribing, .idle:
            break

        case .finished:
            dismissWaitingView()
            onDataChanged?()
            showTranscribeSuccess()
            if let sessionId = transcribeCoordinator?.sessionId, !sessionId.isEmpty {
                switchToTranscriptMode(sessionId: sessionId)
            }

        case .failed(let message):
            dismissWaitingView()
            view.makeToast(message)
        }
    }

    private func showTranscribeSuccess() {
        let toast = StatusToastView()
        toast.show(
            in: view,
            message: R.string.localizable.recordingTranscribedSuccessfully(),
            icon: R.image.toast_icon_sucess(),
            position: .bottom,
            duration: 2.0
        )
    }

    private func switchToTranscriptMode(sessionId: String) {
        guard !isTranscriptMode else { return }
        isTranscriptMode = true

        vm.stopAndCleanup()
        waveformView.isHidden = true
        transcriptView.isHidden = false

        if let session = AIRecordDataManager.shared.session(with: sessionId) {
            let models = AIRecordDialogModelFactory.makeModels(session: session)
            transcriptView.messages.accept(models)
        } else {
            JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 找不到识别会话 \(sessionId)")
        }

        transcribeBag = DisposeBag()
        bindControlBarToTranscript()
        playbackVM.load(sessionId: sessionId)
    }

    private func showWaitingView(estimatedUploadSeconds: Int) {
        guard waitingView == nil else { return }
        let waiting = AIRecordWaitingView()
        waiting.onClose = { [weak self] in
            self?.transcribeCoordinator?.cancel()
            self?.waitingView = nil
        }
        waiting.updateEstimatedUploadSeconds(estimatedUploadSeconds)
        waiting.show()
        waitingView = waiting
    }

    private func dismissWaitingView() {
        waitingView?.dismiss()
        waitingView = nil
    }

    @objc private func moreTapped() {
        guard let window = AppDelegate.getKeyWindow() else { return }
        let anchorRect = navigationView.rightBtn.convert(navigationView.rightBtn.bounds, to: window)

        let menu = AIRecordMoreMenuView()
        menu.onExport = { [weak self] in
            self?.exportCurrentItem()
        }
        menu.onRename = { [weak self] in
            self?.renameCurrentItem()
        }
        menu.onDelete = { [weak self] in
            self?.deleteCurrentItem()
        }
        menu.show(in: window, anchorRect: anchorRect)
        moreMenuView = menu
    }

    // MARK: - 导出

    private func exportCurrentItem() {
        let exportView = AIRecordExportView()
        exportView.onAudio = { [weak self] in
            self?.exportAudioFile()
        }
        exportView.onDocument = { [weak self] in
            self?.exportDocument()
        }
        exportView.onZip = { [weak self] in
            self?.exportZip()
        }
        exportView.show()
    }

    private func exportAudioFile() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let wavURL = try self.makeWAVExportURL()
                DispatchQueue.main.async {
                    self.presentShare(url: wavURL)
                }
            } catch {
                self.handleExportError(error)
            }
        }
    }

    private func exportDocument() {
        guard let session = currentTranscriptSession() else {
            view.makeToast(R.string.localizable.notTranscribedYet())
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let data = try AIRecordDocxExporter.makeDocxData(session: session, item: self.item)
                let docxURL = self.makeTempURL(ext: "docx")
                try data.write(to: docxURL, options: .atomic)
                DispatchQueue.main.async {
                    self.presentShare(url: docxURL)
                }
            } catch {
                self.handleExportError(error)
            }
        }
    }

    private func exportZip() {
        guard let session = currentTranscriptSession() else {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                do {
                    let wavURL = try self.makeWAVExportURL()
                    let zipURL = try self.makeZipURL(entries: [wavURL])
                    DispatchQueue.main.async {
                        self.view.makeToast(R.string.localizable.audioOnly())
                        self.presentShare(url: zipURL)
                    }
                } catch {
                    self.handleExportError(error)
                }
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let wavURL = try self.makeWAVExportURL()
                let docxData = try AIRecordDocxExporter.makeDocxData(session: session, item: self.item)
                let docxURL = self.makeTempURL(ext: "docx")
                try docxData.write(to: docxURL, options: .atomic)
                let zipURL = try self.makeZipURL(entries: [wavURL, docxURL])
                DispatchQueue.main.async {
                    self.presentShare(url: zipURL)
                }
            } catch {
                self.handleExportError(error)
            }
        }
    }

    // MARK: - 导出辅助

    private func currentTranscriptSession() -> RecognitionSession? {
        let sessionId: String
        if !item.recognitionSessionId.isEmpty {
            sessionId = item.recognitionSessionId
        } else if let coordinatorSessionId = transcribeCoordinator?.sessionId, !coordinatorSessionId.isEmpty {
            sessionId = coordinatorSessionId
        } else {
            return nil
        }
        return AIRecordDataManager.shared.session(with: sessionId)
    }

    private func resolveAudioURLForExport() throws -> URL {
        if let url = item.audioURL, FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        if let fallback = Bundle.main.url(forResource: "output", withExtension: "pcm") {
            return fallback
        }
        throw AIRecordError.itemNotFound
    }

    private func makeWAVExportURL() throws -> URL {
        let audioURL = try resolveAudioURLForExport()
        let pcm = try PCMAudioDecoder.decodeToPCM16kMono(url: audioURL)
        let wavData = PCMAudioDecoder.makeWAVData(pcm: pcm)
        let wavURL = makeTempURL(ext: "wav")
        try wavData.write(to: wavURL, options: .atomic)
        return wavURL
    }

    private func makeZipURL(entries: [URL]) throws -> URL {
        let zipURL = makeTempURL(ext: "zip")
        let archive = try Archive(url: zipURL, accessMode: .create)
        for entryURL in entries {
            try archive.addEntry(with: entryURL.lastPathComponent, fileURL: entryURL)
        }
        return zipURL
    }

    private func makeTempURL(ext: String) -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        let fileName = sanitizedFileName(self.item.title) + "-\(Int(Date().timeIntervalSince1970 * 1000)).\(ext)"
        return directory.appendingPathComponent(fileName)
    }

    private func sanitizedFileName(_ name: String) -> String {
        let allowed = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: allowed).joined(separator: "-")
        return cleaned.isEmpty ? "recording" : cleaned
    }

    private func presentShare(url: URL) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if UIDevice.current.userInterfaceIdiom == .pad {
            if let pop = activity.popoverPresentationController {
                pop.sourceView = navigationView.rightBtn
                pop.sourceRect = navigationView.rightBtn.bounds
            }
        }
        present(activity, animated: true)
    }

    private func handleExportError(_ error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 导出失败: \(error.localizedDescription)")
        DispatchQueue.main.async {
            self.view.makeToast(R.string.localizable.exportFailed())
        }
    }

    // MARK: - 重命名

    private func renameCurrentItem() {
        let renameView = AIRecordRenameView()
        renameView.onConfirm = { [weak self] newTitle in
            guard let self = self else { return }
            guard !newTitle.isEmpty else {
                self.view.makeToast(R.string.localizable.pleaseEnterANewName())
                return
            }
            self.performRename(newTitle)
        }
        renameView.show(currentTitle: item.title)
    }

    private func performRename(_ newTitle: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let updated = try AIRecordDataManager.shared.renameItem(id: self.item.id, newTitle: newTitle)
                DispatchQueue.main.async {
                    self.item = updated
                    self.headerView.configure(title: updated.title, date: updated.date, time: updated.time)
                    self.onDataChanged?()
                }
            } catch AIRecordError.nameConflict {
                DispatchQueue.main.async { self.showError(R.string.localizable.nameAlreadyExists()) }
            } catch AIRecordError.nameEmpty {
                DispatchQueue.main.async { self.showError(R.string.localizable.pleaseEnterANewName()) }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 重命名失败: \(error.localizedDescription)")
                DispatchQueue.main.async { self.showError(R.string.localizable.renameFailed()) }
            }
        }
    }

    // MARK: - 删除

    private func deleteCurrentItem() {
        let confirmView = AIRecordDeleteConfirmView()
        confirmView.onConfirm = { [weak self] in
            self?.performDelete()
        }
        confirmView.show()
    }

    private func performDelete() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                try AIRecordDataManager.shared.deleteItem(id: self.item.id)
                DispatchQueue.main.async {
                    self.onDataChanged?()
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[RecordDetail] 删除失败: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.view.makeToast(R.string.localizable.deleteFailed())
                }
            }
        }
    }

    // MARK: - Helpers

    private func formatTime(_ time: TimeInterval) -> String {
        let total = max(0, Int(time.rounded(.down)))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func showError(_ message: String) {
        view.makeToast(message)
    }
}
