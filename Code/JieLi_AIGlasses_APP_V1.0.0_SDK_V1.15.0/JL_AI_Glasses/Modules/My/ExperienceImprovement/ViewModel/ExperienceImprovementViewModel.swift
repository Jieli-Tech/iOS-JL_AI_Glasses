//
//  ExperienceImprovementViewModel.swift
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

final class ExperienceImprovementViewModel {

    // MARK: Input

    /// 用户体验计划开关
    let userExperienceSwitch = BehaviorRelay<Bool>(value: false)

    /// JL AI 改进计划开关
    let jlAIImprovementSwitch = BehaviorRelay<Bool>(value: false)

    // MARK: Output

    /// 用户体感计划按钮标题（有链接文字版本）
    let userExperienceAttributedText: NSAttributedString = {
        let desc = R.string.localizable.shareHowYouUseAppFeaturesToHelpJLProvideBetterServicesAllAnalysisFollowsThe()
        let link = R.string.localizable.userExperiencePlan()
        let fullText = desc + link
        let attributed = NSMutableAttributedString(string: fullText)
        let linkRange = (fullText as NSString).range(of: link)
        attributed.addAttribute(.foregroundColor,
                                value: UIColor.eHex("#3D9AFF"),
                                range: linkRange)
        attributed.addAttribute(.font,
                                value: UIFont.systemFont(ofSize: 11),
                                range: NSRange(location: 0, length: fullText.count))
        return attributed
    }()

    /// JL AI 改进计划按钮标题
    let jlAIAttributedText: NSAttributedString = {
        let desc = R.string.localizable.enablingMeansSharingRecordingsAndTranscriptsOfYourVoiceAssistantInteractionsToHelpJLProvideBetterServicesAllAnalysisFollowsThe()
        let link = R.string.localizable.jlaiImprovementPlan()
        let fullText = desc + link
        let attributed = NSMutableAttributedString(string: fullText)
        let linkRange = (fullText as NSString).range(of: link)
        attributed.addAttribute(.foregroundColor,
                                value: UIColor.eHex("#3D9AFF"),
                                range: linkRange)
        attributed.addAttribute(.font,
                                value: UIFont.systemFont(ofSize: 11),
                                range: NSRange(location: 0, length: fullText.count))
        return attributed
    }()

    private let disposeBag = DisposeBag()

    // MARK: Methods

    /// 切换用户体验计划开关
    func toggleUserExperience(_ isOn: Bool) {
        userExperienceSwitch.accept(isOn)
        JLLogManager.logLevel(.DEBUG, content: "[Experience] 用户体验计划: \(isOn ? "开启" : "关闭")")
    }

    /// 切换 JL AI 改进计划开关
    func toggleJLAIImprovement(_ isOn: Bool) {
        jlAIImprovementSwitch.accept(isOn)
        JLLogManager.logLevel(.DEBUG, content: "[Experience] JL AI 改进计划: \(isOn ? "开启" : "关闭")")
    }

    /// 点击链接文字 - 打开用户体验计划详情
    func openUserExperiencePlan() {
        JLLogManager.logLevel(.DEBUG, content: "[Experience] 点击：用户体验计划详情")
        // TODO: 跳转到用户体验计划详情页
    }

    /// 点击链接文字 - 打开 JL AI 改进计划详情
    func openJLAIImprovementPlan() {
        JLLogManager.logLevel(.DEBUG, content: "[Experience] 点击：JL AI 改进计划详情")
        // TODO: 跳转到 JL AI 改进计划详情页
    }
}
