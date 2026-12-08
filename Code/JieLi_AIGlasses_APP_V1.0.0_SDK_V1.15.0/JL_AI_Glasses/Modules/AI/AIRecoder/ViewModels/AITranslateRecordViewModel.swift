//
//  AITranslateRecordViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper
import JL_BLEKit

/// AI 录音记录页 ViewModel
final class AITranslateRecordViewModel {

    let selectedType = BehaviorRelay<AITranslateRecordType>(value: .all)
    let allRecords = BehaviorRelay<[AITranslateRecordItem]>(value: [])

    private let syncVM = AIRecordDeviceFileSyncViewModel.shared
    var transferState: BehaviorRelay<AIRecordTransferState> {
        syncVM.transferState
    }
    var isBrowsingFiles: BehaviorRelay<Bool> {
        syncVM.isBrowsingFiles
    }
    var isDownloading: BehaviorRelay<Bool> {
        syncVM.isDownloading
    }

    let transcribeState = BehaviorRelay<AIRecordTranscribeState>(value: .idle)
    /// 正在转写的录音记录 ID，用于列表 cell 的转写中状态
    let transcribingItemId = BehaviorRelay<String?>(value: nil)
    private(set) var transcribeCoordinator: AIRecordTranscribeCoordinator?
    private var transcribeBag = DisposeBag()

    /// 按当前 Tab 过滤后的记录
    let filteredRecords: Driver<[AITranslateRecordItem]>

    private let filteredRecordsRelay = BehaviorRelay<[AITranslateRecordItem]>(value: [])
    private let disposeBag = DisposeBag()

    init() {
        filteredRecords = filteredRecordsRelay.asDriver()

        Observable.combineLatest(allRecords, selectedType)
            .map { records, type -> [AITranslateRecordItem] in
                if type == .all {
                    return records
                }
                return records.filter { $0.type == type }
            }
            .bind(to: filteredRecordsRelay)
            .disposed(by: disposeBag)

        syncVM.didChange
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] in
                self?.reload()
            })
            .disposed(by: disposeBag)

        if RecognitionEngine.shared.isRecognizing {
            transcribingItemId.accept(RecognitionEngine.shared.currentRecordItemId)
        }
        RecognitionEngine.shared.events
            .observe(on: MainScheduler.asyncInstance)
            .subscribe(onNext: { [weak self] event in
                guard let self = self else { return }
                switch event.state {
                case .streaming, .merging:
                    if !event.recordItemId.isEmpty {
                        self.transcribingItemId.accept(event.recordItemId)
                    }
                case .persisted, .noSpeech, .failed, .idle:
                    if self.transcribingItemId.value == event.recordItemId {
                        self.transcribingItemId.accept(nil)
                    }
                }
            })
            .disposed(by: disposeBag)

        // 页面存在时收到设备新增录音，立即触发同步并更新状态栏
        GlassesDeviceInitViewModel.shared.resourceInfo
            .filter { $0.operation == AVCaptureOperation.audioRecord }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self = self else { return }
                JLLogManager.logLevel(.DEBUG, content: "[AIRecord] 收到设备新增录音，触发同步")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.syncVM.autoSyncAndDownload()
                }
            })
            .disposed(by: disposeBag)

        loadItems()
    }

    // MARK: - 数据加载

    func loadItems() {
        allRecords.accept(AIRecordDataManager.shared.loadItems())
    }

    func reload() {
        loadItems()
    }

    // MARK: - 设备文件同步

    func startDeviceSync() {
        syncVM.startSync()
    }

    /// 是否已有任意转写任务进行中
    var isTranscriptionBusy: Bool {
        RecognitionEngine.shared.isRecognizing
    }

    func downloadPendingFiles() {
        syncVM.downloadPendingFiles()
    }

    // MARK: - 转文字 / 翻译

    func startTranscribe(item: AITranslateRecordItem, config: ConvertTranslateConfig) {
        let coordinator = AIRecordTranscribeCoordinator(item: item)
        transcribeCoordinator = coordinator
        transcribeState.accept(.idle)

        transcribeBag = DisposeBag()
        coordinator.state
            .observe(on: MainScheduler.asyncInstance)
            .bind(to: transcribeState)
            .disposed(by: transcribeBag)

        coordinator.start(config: config)
    }

    func cancelTranscribe() {
        transcribeCoordinator?.cancel()
        transcribeCoordinator = nil
        transcribeState.accept(.idle)
    }

    /// 删除指定记录（编辑模式删除用）
    func deleteItems(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        do {
            try AIRecordDataManager.shared.deleteItems(ids)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIRecord] 删除失败: \(error.localizedDescription)")
        }
        reload()
    }
}
