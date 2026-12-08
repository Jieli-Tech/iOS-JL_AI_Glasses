//
//  FeedbackViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift
import RxRelay
import RswiftResources

// MARK: Media Item Model

struct FeedbackMediaItem {
    let image: UIImage
    let identifier: String

    init(image: UIImage) {
        self.image = image
        self.identifier = UUID().uuidString
    }
}

// MARK: Submit Error

enum FeedbackSubmitError: LocalizedError {
    case emptyDescription
    case descriptionTooLong
    case emptyMedia

    var errorDescription: String? {
        switch self {
        case .emptyDescription:
            return R.string.localizable.pleaseEnterAProblemDescription()
        case .descriptionTooLong:
            return R.string.localizable.theProblemDescriptionCannotExceed200Characters()
        case .emptyMedia:
            return R.string.localizable.pleaseAddAPhotoOrVideo()
        }
    }
}

// MARK: ViewModel

final class FeedbackViewModel {

    // MARK: Constants

    static let maxCharCount = 200
    static let maxMediaCount = 6

    static let categories: [String] = [
        R.string.localizable.glassesSystem(),
        R.string.localizable.glassesFunctions(),
        R.string.localizable.appFeatures(),
        R.string.localizable.chargingCase(),
        R.string.localizable.hardwareIssue(),
        R.string.localizable.interactionIssue(),
        R.string.localizable.other()
    ]

    // MARK: Input

    let deviceName = BehaviorRelay<String>(value: "JL Glass")
    let selectedCategory = BehaviorRelay<String>(value: R.string.localizable.glassesSystem())
    let descriptionText = BehaviorRelay<String>(value: "")
    let mediaItems = BehaviorRelay<[FeedbackMediaItem]>(value: [])
    let submitTap = PublishRelay<Void>()

    // MARK: Output

    /// 提交校验失败
    let submitError = PublishRelay<FeedbackSubmitError>()
    /// 提交成功（服务端接口未接入，当前为本地假成功）
    let submitSuccess = PublishRelay<Void>()

    /// 字符计数文字（"18/200" 格式）
    var charCountText: String {
        let count = descriptionText.value.count
        return "\(count)/\(FeedbackViewModel.maxCharCount)"
    }

    var canSubmit: Bool {
        let text = descriptionText.value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !text.isEmpty
            && text.count <= FeedbackViewModel.maxCharCount
            && !mediaItems.value.isEmpty
    }

    /// 防止成功提示期间重复提交
    private var isSubmitting = false

    // MARK: Init

    private let disposeBag = DisposeBag()

    init() {
        bindInternal()
    }

    private func bindInternal() {
        submitTap
            .subscribe(onNext: { [weak self] _ in
                self?.handleSubmit()
            })
            .disposed(by: disposeBag)
    }

    // MARK: Actions

    func addMediaItem(_ image: UIImage) {
        var items = mediaItems.value
        guard items.count < FeedbackViewModel.maxMediaCount else { return }
        items.append(FeedbackMediaItem(image: image))
        mediaItems.accept(items)
    }

    func removeMediaItem(at index: Int) {
        var items = mediaItems.value
        guard index < items.count else { return }
        items.remove(at: index)
        mediaItems.accept(items)
    }

    func updateDeviceName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        deviceName.accept(trimmed)
        JLLogManager.logLevel(.DEBUG, content: "[Feedback] 设备名称已修改: \(trimmed)")
    }

    func selectCategory(_ category: String) {
        selectedCategory.accept(category)
        JLLogManager.logLevel(.DEBUG, content: "[Feedback] 问题分类已选择: \(category)")
    }

    private func handleSubmit() {
        guard !isSubmitting else { return }

        let text = descriptionText.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            JLLogManager.logLevel(.DEBUG, content: "[Feedback] 提交校验失败: 问题描述为空")
            submitError.accept(.emptyDescription)
            return
        }
        guard text.count <= FeedbackViewModel.maxCharCount else {
            JLLogManager.logLevel(.DEBUG, content: "[Feedback] 提交校验失败: 描述超过 \(FeedbackViewModel.maxCharCount) 字")
            submitError.accept(.descriptionTooLong)
            return
        }
        guard !mediaItems.value.isEmpty else {
            JLLogManager.logLevel(.DEBUG, content: "[Feedback] 提交校验失败: 未添加图片/视频")
            submitError.accept(.emptyMedia)
            return
        }

        isSubmitting = true
        JLLogManager.logLevel(.DEBUG, content: "[Feedback] 提交反馈:")
        JLLogManager.logLevel(.DEBUG, content: "  设备: \(deviceName.value)")
        JLLogManager.logLevel(.DEBUG, content: "  分类: \(selectedCategory.value)")
        JLLogManager.logLevel(.DEBUG, content: "  内容: \(text)")
        JLLogManager.logLevel(.DEBUG, content: "  媒体数量: \(mediaItems.value.count)")
        // 服务端反馈接口尚未接入：先返回本地假成功，接口就绪后替换为真实提交
        submitSuccess.accept(())
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.isSubmitting = false
        }
    }
}
