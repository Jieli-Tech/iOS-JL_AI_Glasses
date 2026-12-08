//
//  ChatManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RxCocoa
import RxSwift

/// AI 对话模块对外门面：唯一入口，UI 只订阅 state / events / messages
final class ChatManager {

    /// 当前流水线状态
    let state = BehaviorRelay<ChatPipelineState>(value: .idle)

    /// 设备是否已进入 AI 对话会话
    ///
    /// 设备模式启动后流水线即为 waiting，但此时设备尚未发起进入请求，
    /// 不能据此提示用户开口；需配合本标志区分「等待设备进入」与「等待用户说话」
    let sessionActive = BehaviorRelay<Bool>(value: false)

    /// 流水线事件
    let events = PublishRelay<ChatPipelineEvent>()

    /// 实时消息列表（历史分页由 AIChatDataManager 提供）
    let messages = BehaviorRelay<[ChatTurn]>(value: [])

    private var coordinator: ChatSessionCoordinator?
    private var product: ChatAssembly.Product?
    private var currentConfig = ChatConfig.default()
    private var boundManager: JL_ManagerM?
    private var coordinatorDisposeBag = DisposeBag()

    /// 设备录制启动结果的订阅（会话结束后仍有效，用于诊断）
    private let recordDisposeBag = DisposeBag()

    // MARK: - 初始化

    init() {}

    // MARK: - 绑定设备

    /// 绑定/解绑当前会话设备（断连传 nil）
    func bind(manager: JL_ManagerM?) {
        boundManager = manager
        // 断开时先收尾：未完成轮次的失败记录要落在断开前的设备作用域，
        // 否则会被写入后续的 local 占位作用域
        if manager == nil {
            stop()
        }
        let userId = DeviceDatabaseManager.shared.currentUserId ?? 0
        let deviceUuid = manager?.mBLE_UUID ?? "local"
        AIChatDataManager.shared.scope = ChatStorageScope(userId: userId, deviceUuid: deviceUuid)
        JLLogManager.logLevel(.DEBUG, content: "[ChatManager] 绑定设备 uuid=\(deviceUuid) userId=\(userId)")
        if let product = product, let manager = manager {
            product.bridge.bind(manager: manager)
        }
    }

    // MARK: - 会话控制

    /// 启动会话：设备模式被动等待设备进入请求，本地模式直接开始拾音
    func start(mode: ChatInputMode, config: ChatConfig = ChatConfig.default()) {
        currentConfig = config
        stopCoordinatorOnly()
        coordinatorDisposeBag = DisposeBag()
        sessionActive.accept(false)

        let built = ChatAssembly.build(config: config)
        product = built
        coordinator = built.coordinator
        bindCoordinator(built.coordinator)

        let userId = DeviceDatabaseManager.shared.currentUserId ?? 0
        let deviceUuid = boundManager?.mBLE_UUID ?? "local"
        AIChatDataManager.shared.scope = ChatStorageScope(userId: userId, deviceUuid: deviceUuid)

        if let manager = boundManager {
            built.bridge.bind(manager: manager)
        }

        switch mode {
        case .device:
            state.accept(.waiting)
            JLLogManager.logLevel(.DEBUG, content: "[ChatManager] 设备模式就绪，等待设备进入请求")
        case .localMic:
            built.coordinator.startLocalSession()
        }
    }

    func stop() {
        coordinator?.stop()
        stopCoordinatorOnly()
        sessionActive.accept(false)
        state.accept(.idle)
        JLLogManager.logLevel(.DEBUG, content: "[ChatManager] 会话已停止")
    }

    func interrupt() {
        coordinator?.interrupt()
    }

    /// 本地文本调试入口
    func sendText(_ text: String) {
        coordinator?.sendText(text)
    }

    // MARK: - Coordinator 事件

    private func bindCoordinator(_ coordinator: ChatSessionCoordinator) {
        coordinator.events
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] event in
                self?.handleEvent(event)
            })
            .disposed(by: coordinatorDisposeBag)
    }

    private func handleEvent(_ event: ChatPipelineEvent) {
        events.accept(event)
        switch event {
        case .state(let pipelineState):
            state.accept(pipelineState)
            if case .idle = pipelineState {
                sessionActive.accept(false)
            }
        case .sessionStarted:
            sessionActive.accept(true)
        case .userTurn(let turn):
            var list = messages.value
            if let index = list.firstIndex(where: { $0.turnId == turn.turnId }) {
                list[index] = turn
            } else {
                list.append(turn)
            }
            messages.accept(list)
        case .assistantCommitted(let turn):
            var list = messages.value
            if let index = list.firstIndex(where: { $0.turnId == turn.turnId }) {
                list[index] = turn
            } else {
                list.append(turn)
            }
            messages.accept(list)
            persistCommitted(turn)
        case .assistantDelta, .progress, .imageCaptured, .toast, .error:
            break
        case .requestEndSessionForRecording(let request):
            endSessionAndStartDeviceRecord(request)
        }
    }

    // MARK: - 设备录制

    /// 结束 AI 对话并启动设备录制
    ///
    /// 录制与 AI 对话互斥（设备侧麦克风 / 摄像头资源），因此必须先停会话
    /// 释放实时录音通道，再下发录制命令。
    private func endSessionAndStartDeviceRecord(_ request: DeviceRecordRequest) {
        JLLogManager.logLevel(.DEBUG, content: "[ChatManager] 结束会话并启动设备录制 kind=\(request.kind) sessionId=\(request.sessionId.map { String($0) } ?? "nil")")
        stop()
        switch request.kind {
        case .audio:
            DeviceAudioRecordService.shared.start(source: .aiChat(sessionId: request.sessionId))
            awaitRecordStartResult(DeviceAudioRecordService.shared.awaitStartResult(timeout: 5))
        case .video:
            DeviceVideoRecordService.shared.start(sessionId: request.sessionId)
            awaitRecordStartResult(DeviceVideoRecordService.shared.awaitStartResult(timeout: 5))
        }
    }

    /// 录制启动结果仅用于诊断
    ///
    /// 会话此时已结束，没有可用的 UI 通道；最终状态由眼镜页卡片呈现。
    private func awaitRecordStartResult(_ result: Observable<Result<Void, DeviceRecordError>>) {
        result
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { outcome in
                switch outcome {
                case .success:
                    JLLogManager.logLevel(.DEBUG, content: "[ChatManager] 设备录制已启动")
                case .failure(let error):
                    JLLogManager.logLevel(.ERROR, content: "[ChatManager] 设备录制启动失败 error=\(error)")
                }
            })
            .disposed(by: recordDisposeBag)
    }

    private func persistCommitted(_ turn: ChatTurn) {
        AIChatDataManager.shared.appendCommittedTurn(turn)
        if let responseId = turn.responseId, !responseId.isEmpty {
            AIChatDataManager.shared.saveResponseId(turnId: turn.turnId.uuidString, responseId: responseId)
        }
    }

    private func stopCoordinatorOnly() {
        coordinator = nil
        product = nil
    }
}

// MARK: - 装配根

/// 依赖装配：所有具体实现只在此创建并注入 Coordinator
enum ChatAssembly {

    struct Product {
        let coordinator: ChatSessionCoordinator
        let bridge: ChatDeviceBridging
    }

    static func build(config: ChatConfig) -> Product {
        let bridge = ChatDeviceBridge()
        let conversationState = ChatConversationState(contextMode: config.session.contextMode)
        let vad = ChatVAD(config: config.vad)
        // 云侧凭证按请求时实时读取：设备连接时用户可能尚未扫码，
        // 构建期快照会导致后续请求一直缺凭证
        let llm = ChatLLMClient()
        let imageUploader = ChatImageUploader()
        let tts = ChatVolcTTSClient()

        let deps = ChatSessionCoordinator.Dependencies(
            bridge: bridge,
            config: config,
            conversationState: conversationState,
            audioSourceFactory: { mode, opusInput in
                ChatAudioSourceFactory.make(mode: mode, opusInput: opusInput)
            },
            vad: vad,
            asrFactory: { StreamingASRMgr() },
            llm: llm,
            tts: tts,
            ttsSinkFactory: { toDevice in
                if toDevice {
                    return DeviceTTSSink(bridge: bridge)
                }
                return LocalPlaybackSink()
            },
            imageUploader: imageUploader
        )
        let coordinator = ChatSessionCoordinator(deps: deps)
        return Product(coordinator: coordinator, bridge: bridge)
    }
}
