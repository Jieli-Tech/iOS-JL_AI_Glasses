//
//  AIChatViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/7.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RswiftResources
import RxCocoa
import RxRelay
import RxSwift
import UIKit

/// AI 对话页 ViewModel：列表展示 / 历史分页 / 反馈；会话编排统一由 ChatManager 负责
final class AIChatViewModel {

    struct Input {
        let viewDidLoad: Observable<Void>
        let loadMore: Observable<Void>
        let copyTapped: Observable<String>
        let likeTapped: Observable<String>
        let unlikeTapped: Observable<String>
    }

    struct Output {
        let rows: Driver<[AIChatRow]>
        let isEmpty: Driver<Bool>
        let toast: Driver<AIChatToastType>
        let isLoadingMore: Driver<Bool>
    }

    /// 单页条数
    private let pageSize = 20
    private var isLoadingMore = false

    private let messagesRelay = BehaviorRelay<[AIChatMessage]>(value: [])
    private let loadingMoreRelay = BehaviorRelay<Bool>(value: false)
    private let rowsRelay = BehaviorRelay<[AIChatRow]>(value: [])
    private let toastRelay = PublishRelay<AIChatToastType>()
    /// 加载气泡文案（随拍照 / 回读 / 图片分析阶段变化）
    private let loadingTextRelay = BehaviorRelay<String>(value: R.string.localizable.thinking())
    /// 是否有进行中的处理进度；用于在没有用户消息时也展示状态气泡
    private let progressActiveRelay = BehaviorRelay<Bool>(value: false)
    /// 用户回合提示（可说话 / 正在聆听）
    private let turnPromptRelay = BehaviorRelay<AIChatTurnPrompt?>(value: nil)

    private let disposeBag = DisposeBag()
    private var chatDisposeBag = DisposeBag()
    private var deviceChatDisposeBag = DisposeBag()

    // MARK: - 绑定

    func transform(input: Input) -> Output {
        input.viewDidLoad
            .take(1)
            .subscribe(onNext: { [weak self] in
                self?.loadHistoryAndBindChat()
            })
            .disposed(by: disposeBag)

        input.loadMore
            .subscribe(onNext: { [weak self] in
                self?.loadPreviousPage()
            })
            .disposed(by: disposeBag)

        input.copyTapped
            .subscribe(onNext: { [weak self] messageId in
                self?.handleCopy(messageId: messageId)
            })
            .disposed(by: disposeBag)

        input.likeTapped
            .subscribe(onNext: { [weak self] messageId in
                self?.handleFeedback(messageId: messageId, target: .like)
            })
            .disposed(by: disposeBag)

        input.unlikeTapped
            .subscribe(onNext: { [weak self] messageId in
                self?.handleFeedback(messageId: messageId, target: .unlike)
            })
            .disposed(by: disposeBag)

        Observable.combineLatest(
            messagesRelay.asObservable(),
            loadingMoreRelay.asObservable(),
            loadingTextRelay.asObservable(),
            progressActiveRelay.asObservable(),
            turnPromptRelay.asObservable()
        )
        .map { messages, isLoading, loadingText, progressActive, turnPrompt in
            Self.makeRows(
                from: messages,
                isLoadingMore: isLoading,
                loadingText: loadingText,
                progressActive: progressActive,
                turnPrompt: turnPrompt
            )
        }
        .subscribe(onNext: { [weak self] rows in
            self?.rowsRelay.accept(rows)
        })
        .disposed(by: disposeBag)

        let isEmpty = Observable.combineLatest(messagesRelay.asObservable(), progressActiveRelay.asObservable())
            .map { messages, progressActive in
                messages.isEmpty && !progressActive
            }

        return Output(
            rows: rowsRelay.asDriver(),
            isEmpty: isEmpty.asDriver(onErrorJustReturn: true),
            toast: toastRelay.asDriver(onErrorJustReturn: .copied),
            isLoadingMore: loadingMoreRelay.asDriver()
        )
    }

    // MARK: - 历史加载与实时订阅

    private func loadHistoryAndBindChat() {
        deviceChatDisposeBag = DisposeBag()
        BleManager.shared.currentChatManagerObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] manager in
                self?.bindChatManager(manager)
            })
            .disposed(by: deviceChatDisposeBag)
    }

    /// 活跃设备的 AI 对话实例变化：切换设备/断开时重新绑定
    private func bindChatManager(_ manager: ChatManager?) {
        chatDisposeBag = DisposeBag()
        turnPromptRelay.accept(nil)
        guard let manager = manager else {
            // 设备断开：保留已加载历史，实时链路断开
            JLLogManager.logLevel(.DEBUG, content: "[AIChat] 活跃设备 AI 对话实例已回收")
            return
        }
        let history = AIChatDataManager.shared.loadLatest(pageSize: pageSize)
        let historyMessages = history.flatMap { Self.messages(from: $0) }
        messagesRelay.accept(historyMessages)

        manager.events
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] event in
                self?.handleChatEvent(event)
            })
            .disposed(by: chatDisposeBag)

        // 用户回合提示：仅在设备已进入对话会话时展示
        Observable.combineLatest(manager.state.asObservable(), manager.sessionActive.asObservable())
            .map { state, isActive -> AIChatTurnPrompt? in
                guard isActive else { return nil }
                switch state {
                case .waiting:
                    return .readyToSpeak
                case .recording:
                    return .listening
                default:
                    return nil
                }
            }
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] prompt in
                self?.turnPromptRelay.accept(prompt)
            })
            .disposed(by: chatDisposeBag)

        // 进入页面前已产生的实时 turn 一并补齐
        for turn in manager.messages.value {
            upsertTurn(turn, committed: turn.status == .committed)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 已绑定 AI 对话实例，历史加载 \(history.count) 轮")
    }

    private func handleChatEvent(_ event: ChatPipelineEvent) {
        switch event {
        case .sessionStarted:
            finishProgress()
        case .userTurn(let turn):
            upsertTurn(turn, committed: false)
        case .assistantDelta(let text, let token):
            appendAssistantDelta(text, token.id)
        case .assistantCommitted(let turn):
            upsertTurn(turn, committed: true)
            finishProgress()
        case .progress(let stage):
            loadingTextRelay.accept(Self.progressText(for: stage))
            progressActiveRelay.accept(true)
        case .toast(let type):
            if Self.isTerminalToast(type) {
                finishProgress()
            }
            toastRelay.accept(Self.mapToast(type))
        case .error(let error):
            finishProgress()
            toastRelay.accept(Self.mapError(error))
        case .state(let state):
            if case .idle = state {
                finishProgress()
            }
        case .imageCaptured, .requestEndSessionForRecording:
            break
        }
    }

    /// 进度收尾：隐藏状态气泡并复位为默认文案，避免下一轮沿用上一轮的拍照文案
    private func finishProgress() {
        progressActiveRelay.accept(false)
        loadingTextRelay.accept(R.string.localizable.thinking())
    }

    private static func isTerminalToast(_ type: ChatToastType) -> Bool {
        switch type {
        case .interrupted, .sessionEnded, .deviceFailure:
            return true
        case .deviceUnavailable:
            return false
        }
    }

    private static func progressText(for stage: ChatProgressStage) -> String {
        switch stage {
        case .thinking:
            return R.string.localizable.thinking()
        case .preparingCapture:
            return R.string.localizable.preparingToTakeAPhoto()
        case .waitingDeviceResponse:
            return R.string.localizable.waitingForTheDeviceToRespond()
        case .waitingDevicePhoto:
            return R.string.localizable.waitingForThePhotoFromTheDevice()
        case .readingPhoto:
            return R.string.localizable.retrievingThePhotoFromTheDevice()
        case .analyzingPhoto:
            return R.string.localizable.analyzingThePhoto()
        }
    }

    private func upsertTurn(_ turn: ChatTurn, committed: Bool) {
        var list = messagesRelay.value
        let user = Self.userMessage(from: turn)
        let assistantId = turn.turnId.uuidString + "_a"
        // 被打断的旧应答占位：最后一条未定稿 assistant 且不是本轮，移除
        if let last = list.last, last.role == .assistant, last.content.isEmpty, last.messageId != assistantId {
            list.removeLast()
        }
        if let index = list.lastIndex(where: { $0.messageId == user.messageId }) {
            list[index] = user
        } else {
            list.append(user)
        }
        let persistedAssistantFeedback = list.last(where: { $0.messageId == assistantId })?.feedback
        let assistant = Self.assistantMessage(
            from: turn,
            content: committed ? turn.assistantText : "",
            isPending: !committed,
            persistedFeedback: persistedAssistantFeedback
        )
        if let index = list.lastIndex(where: { $0.messageId == assistant.messageId }) {
            list[index] = assistant
        } else {
            list.append(assistant)
        }
        messagesRelay.accept(list)
    }

    private func appendAssistantDelta(_: String, _: UUID) {
        // 正式提交前统一显示“思考中…”，不把流式碎片写入列表；
        // assistantCommitted 到达后再一次性替换为最终答复。
    }

    // MARK: - 历史分页

    private func loadPreviousPage() {
        guard !isLoadingMore, let first = messagesRelay.value.first else { return }
        isLoadingMore = true
        loadingMoreRelay.accept(true)
        let cursor = String(first.createdAt.timeIntervalSince1970)
        let olderTurns = AIChatDataManager.shared.loadBefore(cursor: cursor, pageSize: pageSize)
        let olderMessages = olderTurns.flatMap { Self.messages(from: $0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            if !olderMessages.isEmpty {
                var list = self.messagesRelay.value
                list.insert(contentsOf: olderMessages, at: 0)
                self.messagesRelay.accept(list)
            }
            self.isLoadingMore = false
            self.loadingMoreRelay.accept(false)
        }
    }

    // MARK: - 操作

    private func handleCopy(messageId: String) {
        let list = messagesRelay.value
        guard let message = list.first(where: { $0.messageId == messageId }) else { return }
        UIPasteboard.general.string = message.content
        toastRelay.accept(.copied)
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 复制 messageId=\(messageId)")
    }

    private func handleFeedback(messageId: String, target: AIChatFeedback) {
        var list = messagesRelay.value
        guard let index = list.firstIndex(where: { $0.messageId == messageId }) else { return }
        let oldFeedback = list[index].feedback
        let newFeedback: AIChatFeedback = oldFeedback == target ? .none : target
        list[index].feedback = newFeedback
        messagesRelay.accept(list)
        AIChatDataManager.shared.updateFeedback(messageId: messageId, feedback: Self.mapFeedback(newFeedback))

        switch (target, newFeedback) {
        case (.like, .like):
            toastRelay.accept(.liked)
        case (.like, .none):
            toastRelay.accept(.likeRemoved)
        case (.unlike, .unlike):
            toastRelay.accept(.disliked)
        case (.unlike, .none):
            toastRelay.accept(.dislikeRemoved)
        default:
            break
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 反馈 messageId=\(messageId) \(newFeedback)")
    }

    // MARK: - 编辑删除

    /// 可勾选的消息 id：排除进行中轮次（pending 应答定稿前，同轮消息不允许删除）
    func selectableMessageIds() -> [String] {
        let messages = messagesRelay.value
        let activeTurnIds = Set(messages
            .filter { $0.role == .assistant && $0.isPending }
            .map { Self.turnId(fromMessageId: $0.messageId) })
        return messages
            .filter { !activeTurnIds.contains(Self.turnId(fromMessageId: $0.messageId)) }
            .map { $0.messageId }
    }

    /// 删除指定消息：更新内存列表 + 落库（含图片文件清理）
    func deleteMessages(_ messageIds: [String]) {
        guard !messageIds.isEmpty else { return }
        let removed = Set(messageIds)
        messagesRelay.accept(messagesRelay.value.filter { !removed.contains($0.messageId) })
        AIChatDataManager.shared.deleteMessages(messageIds: messageIds)
        JLLogManager.logLevel(.DEBUG, content: "[AIChat] 删除消息 count=\(messageIds.count)")
    }

    /// messageId 结构为 turnId + "_u" / "_a"
    private static func turnId(fromMessageId messageId: String) -> String {
        guard messageId.count > 2 else { return messageId }
        return String(messageId.dropLast(2))
    }

    // MARK: - DEBUG 辅助

    func clearMessages() {
        messagesRelay.accept([])
        loadingMoreRelay.accept(false)
        isLoadingMore = false
    }

    func reloadFromChatManager() {
        bindChatManager(BleManager.shared.currentChatManager)
    }

    // MARK: - 映射

    private static func messages(from turn: ChatTurn) -> [AIChatMessage] {
        [
            userMessage(from: turn),
            assistantMessage(from: turn, content: turn.assistantText, isPending: false)
        ]
    }

    private static func userMessage(from turn: ChatTurn) -> AIChatMessage {
        let image = turn.userContent.compactMap { part -> UIImage? in
            switch part {
            case .image(let data, _):
                return UIImage(data: data)
            case .uploadedImage(let data, _, _):
                return UIImage(data: data)
            case .text:
                return nil
            }
        }.first
        return AIChatMessage(
            messageId: turn.turnId.uuidString + "_u",
            role: .user,
            content: turn.userText,
            createdAt: turn.createdAt,
            conversationId: turn.conversationId,
            isPending: false,
            feedback: .none,
            image: image
        )
    }

    private static func assistantMessage(
        from turn: ChatTurn,
        content: String,
        isPending: Bool,
        persistedFeedback: AIChatFeedback? = nil
    ) -> AIChatMessage {
        let feedback: AIChatFeedback
        if isPending {
            feedback = .none
        } else if turn.feedback != .none {
            feedback = Self.mapChatFeedback(turn.feedback)
        } else {
            feedback = persistedFeedback ?? .none
        }
        return AIChatMessage(
            messageId: turn.turnId.uuidString + "_a",
            role: .assistant,
            content: content,
            createdAt: turn.createdAt,
            conversationId: turn.conversationId,
            isPending: isPending,
            feedback: feedback,
            image: nil
        )
    }

    private static func mapToast(_ type: ChatToastType) -> AIChatToastType {
        switch type {
        case .sessionEnded:
            return .sessionEnded
        case .interrupted:
            return .interrupted
        case .deviceUnavailable:
            return .deviceUnavailable
        case .deviceFailure:
            return .deviceFailure
        }
    }

    /// 会话错误 → 用户可见提示（错误不再静默丢弃，否则只剩「已打断」无法定位原因）
    private static func mapError(_ error: ChatError) -> AIChatToastType {
        switch error {
        case .missingLLMKey, .missingASRKey, .missingTTSKey:
            return .authRequired
        case .network:
            return .networkError
        case .llmTimeout:
            return .requestTimeout
        case .deviceImageTimeout:
            return .deviceImageTimeout
        case .deviceReadFailed:
            return .deviceReadFailed
        case .imageTooLarge:
            return .imageTooLarge
        case .serverRejected:
            return .serverRejected
        case .sessionChanged:
            return .interrupted
        case .deviceBusy, .toolLimit:
            return .unknownError
        }
    }

    private static func mapChatFeedback(_ feedback: ChatFeedback) -> AIChatFeedback {
        switch feedback {
        case .none:
            return .none
        case .like:
            return .like
        case .unlike:
            return .unlike
        }
    }

    private static func mapFeedback(_ feedback: AIChatFeedback) -> ChatFeedback {
        switch feedback {
        case .none:
            return .none
        case .like:
            return .like
        case .unlike:
            return .unlike
        }
    }

    // MARK: - 行组装

    private static func makeRows(from messages: [AIChatMessage],
                                 isLoadingMore: Bool,
                                 loadingText: String,
                                 progressActive: Bool,
                                 turnPrompt: AIChatTurnPrompt?) -> [AIChatRow] {
        var rows: [AIChatRow] = []
        if isLoadingMore {
            rows.append(.loadingMore)
        }
        var previousConversationId: String?
        var hasPendingAssistant = false
        for message in messages {
            if previousConversationId != message.conversationId {
                rows.append(.time(timeFormatter.string(from: message.createdAt)))
            }
            if message.role == .assistant && message.isPending {
                rows.append(.loading(text: loadingText))
                hasPendingAssistant = true
            } else {
                rows.append(.message(message))
            }
            previousConversationId = message.conversationId
        }
        // 设备主动拍照等场景在用户消息生成前就要给出状态反馈
        if progressActive && !hasPendingAssistant {
            rows.append(.loading(text: loadingText))
        }
        if let turnPrompt = turnPrompt {
            rows.append(.turnPrompt(turnPrompt))
        }
        if !messages.isEmpty {
            rows.append(.footer)
        }
        return rows
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm"
        return formatter
    }()
}
