//
//  OTAUpgradeViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import JLLogHelper

/// OTA 升级 ViewModel：管状态 + 模拟升级流程
final class OTAUpgradeViewModel {

    // MARK: - Output

    /// 当前页面状态
    let state = BehaviorRelay<OTAUpgradeState>(value: .checking)
    /// 下载进度 0...100
    let progress = BehaviorRelay<Int>(value: 0)
    /// 版本信息（发现新版本时赋值）
    let versionInfo = BehaviorRelay<OTAVersionInfo?>(value: nil)

    // MARK: - Mock Config

    /// 模拟是否有新版本（可切换测试）
    var mockHasNewVersion = true
    /// 模拟升级是否成功（可切换测试）
    var mockUpgradeSuccess = true

    /// 模拟版本信息数据
    var mockVersionInfo: OTAVersionInfo {
        OTAVersionInfo(
            currentVersion: "v1.3.4",
            latestVersion: "v2.0.0",
            updateSize: "13.5MB",
            changelog: "·优化某某功能\n·升级某某资源内容\n·优化了某部分的功能，对某功能进行了修改"
        )
    }

    // MARK: - Private

    private let disposeBag = DisposeBag()
    private var progressTimer: Disposable?

    // MARK: - Actions

    /// Step1 → Step2：检查更新（模拟）
    func checkForUpdate() {
        state.accept(.checking)

        // 模拟网络请求延迟
        Observable<Int>.timer(.milliseconds(1200), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let self else { return }
                if self.mockHasNewVersion {
                    self.versionInfo.accept(self.mockVersionInfo)
                    self.state.accept(.haveNewVersion)
                    JLLogManager.logLevel(.DEBUG, content: "OTA: 检查更新 → 发现新版本")
                } else {
                    self.state.accept(.noNewVersion)
                    JLLogManager.logLevel(.DEBUG, content: "OTA: 检查更新 → 已是最新版本")
                }
            })
            .disposed(by: disposeBag)

        JLLogManager.logLevel(.DEBUG, content: "OTA: 开始检查更新...")
    }

    /// Step2 → Step3：开始下载升级（模拟进度）
    func startUpdate() {
        state.accept(.updating)
        progress.accept(0)

        // 模拟进度 0→100，每 80ms +1，总计约 8 秒
        progressTimer?.dispose()
        progressTimer = Observable<Int>.interval(.milliseconds(80), scheduler: MainScheduler.instance)
            .take(101) // 0...100
            .subscribe(onNext: { [weak self] value in
                self?.progress.accept(value)
                if value == 100 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                        guard let self else { return }
                        if self.mockUpgradeSuccess {
                            self.state.accept(.success)
                            JLLogManager.logLevel(.DEBUG, content: "OTA: 升级完成 → 成功")
                        } else {
                            self.state.accept(.failed)
                            JLLogManager.logLevel(.DEBUG, content: "OTA: 升级完成 → 失败")
                        }
                    }
                }
            })

        JLLogManager.logLevel(.DEBUG, content: "OTA: 开始下载升级包...")
    }

    /// Step4 → 回到 Step1：确认结果后重置
    func confirmResult() {
        state.accept(.checking)
        progress.accept(0)
        JLLogManager.logLevel(.DEBUG, content: "OTA: 确认结果，回到检查页")
    }

    /// 停止模拟（页面消失时清理）
    func stopSimulation() {
        progressTimer?.dispose()
        progressTimer = nil
        JLLogManager.logLevel(.DEBUG, content: "OTA: 停止模拟升级")
    }
}
