//
//  PermissionManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/10/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVFAudio
import AVFoundation
import CoreBluetooth
import EventKit
import Foundation
import Photos
import UIKit

/// 系统隐私权限统一调度
///
/// 业务入口统一使用 `require`：
/// ```swift
/// PermissionManager.shared.require([.camera], from: self) { [weak self] in
///     self?.presentCamera()
/// }
/// ```
/// 已授权直接回调；未决定触发系统请求；拒绝后统一弹窗引导去系统设置。
final class PermissionManager {

    static let shared = PermissionManager()

    private init() {}

    /// 一次权限校验的上下文，避免递归函数参数过多
    private struct RequirementContext {
        let permissions: [AppPermission]
        let presenter: UIViewController?
        let showsDeniedAlert: Bool
        let onDenied: (() -> Void)?
        let onGranted: () -> Void
    }

    // MARK: - 状态

    /// 查询权限状态
    func status(for permission: AppPermission) -> PermissionStatus {
        switch permission {
        case .camera:
            return cameraStatus()
        case .microphone:
            return microphoneStatus()
        case .photoLibrary:
            return photoLibraryStatus()
        case .photoLibraryAdd:
            return photoLibraryAddStatus()
        case .reminders:
            return reminderStatus()
        case .bluetooth:
            return bluetoothStatus()
        }
    }

    // MARK: - 请求

    /// 请求单个权限，完成回调保证在主线程
    ///
    /// 蓝牙没有主动请求 API，直接返回当前状态；首次授权由 `CBCentralManager` 实例触发。
    func request(_ permission: AppPermission, completion: @escaping (PermissionStatus) -> Void) {
        switch permission {
        case .camera:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                self?.finishRequest(.camera, completion: completion)
            }
        case .microphone:
            requestMicrophone(completion: completion)
        case .photoLibrary:
            requestPhotoLibraryRead(completion: completion)
        case .photoLibraryAdd:
            requestPhotoLibraryAdd(completion: completion)
        case .reminders:
            requestReminders(completion: completion)
        case .bluetooth:
            DispatchQueue.main.async {
                completion(self.status(for: .bluetooth))
            }
        }
    }

    // MARK: - 统一调度

    /// 依次检查并请求权限，全部可用后回调 `onGranted`
    ///
    /// - Parameters:
    ///   - permissions: 需要同时满足的权限，按顺序串行请求
    ///   - presenter: 弹窗承接页面；传 nil 时自动取当前顶层控制器
    ///   - showsDeniedAlert: 失败时是否展示统一引导弹窗；扫码页等自有引导场景传 false
    ///   - onDenied: 失败回调，弹窗展示后执行
    ///   - onGranted: 全部可用回调，主线程执行
    func require(_ permissions: [AppPermission],
                 from presenter: UIViewController? = nil,
                 showsDeniedAlert: Bool = true,
                 onDenied: (() -> Void)? = nil,
                 onGranted: @escaping () -> Void) {
        let context = RequirementContext(
            permissions: permissions,
            presenter: presenter,
            showsDeniedAlert: showsDeniedAlert,
            onDenied: onDenied,
            onGranted: onGranted
        )
        check(index: 0, context: context)
    }

    /// 已拒绝/受限时弹统一引导弹窗
    ///
    /// - Returns: `true` 表示权限不可用且已触发引导，调用方应中止动作
    @discardableResult
    func presentDeniedAlertIfNeeded(for permission: AppPermission,
                                    from presenter: UIViewController? = nil) -> Bool {
        switch status(for: permission) {
        case .denied, .restricted:
            PermissionAlertPresenter.present(for: permission, from: presenter)
            return true
        default:
            return false
        }
    }

    // MARK: - Private

    private func check(index: Int, context: RequirementContext) {
        guard index < context.permissions.count else {
            DispatchQueue.main.async {
                context.onGranted()
            }
            return
        }

        let permission = context.permissions[index]
        switch status(for: permission) {
        case .authorized, .limited:
            check(index: index + 1, context: context)
        case .notDetermined:
            // 蓝牙没有主动请求 API，首次授权由 CBCentralManager 实例触发，直接放行
            if permission == .bluetooth {
                check(index: index + 1, context: context)
                return
            }
            request(permission) { [weak self] result in
                guard let self = self else { return }
                if result.isUsable {
                    self.check(index: index + 1, context: context)
                } else {
                    self.handleDenied(permission,
                                      presenter: context.presenter,
                                      showsDeniedAlert: context.showsDeniedAlert,
                                      justRequested: true,
                                      onDenied: context.onDenied)
                }
            }
        case .denied, .restricted:
            handleDenied(permission,
                         presenter: context.presenter,
                         showsDeniedAlert: context.showsDeniedAlert,
                         justRequested: false,
                         onDenied: context.onDenied)
        }
    }

    private func handleDenied(_ permission: AppPermission,
                              presenter: UIViewController?,
                              showsDeniedAlert: Bool,
                              justRequested: Bool,
                              onDenied: (() -> Void)?) {
        DispatchQueue.main.async {
            if showsDeniedAlert {
                // 系统权限弹窗刚关闭、或入口 ActionSheet 正在收起时，
                // 立即 present 可能被丢弃，留出转场时间
                PermissionAlertPresenter.present(for: permission,
                                                 from: presenter,
                                                 delay: justRequested ? 0.4 : 0.3)
            }
            onDenied?()
        }
    }

    private func finishRequest(_ permission: AppPermission,
                               completion: @escaping (PermissionStatus) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            completion(self.status(for: permission))
        }
    }
}

// MARK: - 各权限状态

extension PermissionManager {

    private func cameraStatus() -> PermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    private func microphoneStatus() -> PermissionStatus {
        if #available(iOS 17.0, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted:
                return .authorized
            case .denied:
                return .denied
            case .undetermined:
                return .notDetermined
            @unknown default:
                return .denied
            }
        }

        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            return .authorized
        case .denied:
            return .denied
        case .undetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    private func photoLibraryStatus() -> PermissionStatus {
        if #available(iOS 14.0, *) {
            return mapPhotoStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        }
        return mapPhotoStatus(PHPhotoLibrary.authorizationStatus())
    }

    private func photoLibraryAddStatus() -> PermissionStatus {
        if #available(iOS 14.0, *) {
            return mapPhotoStatus(PHPhotoLibrary.authorizationStatus(for: .addOnly))
        }
        return mapPhotoStatus(PHPhotoLibrary.authorizationStatus())
    }

    private func mapPhotoStatus(_ status: PHAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        default:
            if #available(iOS 14.0, *), status == .limited {
                return .limited
            }
            return .denied
        }
    }

    private func reminderStatus() -> PermissionStatus {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        if #available(iOS 17.0, *) {
            return mapReminderStatus(status)
        }
        return mapLegacyReminderStatus(status)
    }

    @available(iOS 17.0, *)
    private func mapReminderStatus(_ status: EKAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .fullAccess:
            return .authorized
        case .writeOnly:
            return .limited
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        default:
            return .denied
        }
    }

    private func mapLegacyReminderStatus(_ status: EKAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorized:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        default:
            return .denied
        }
    }

    private func bluetoothStatus() -> PermissionStatus {
        if #available(iOS 13.1, *) {
            switch CBCentralManager.authorization {
            case .allowedAlways:
                return .authorized
            case .denied:
                return .denied
            case .restricted:
                return .restricted
            case .notDetermined:
                return .notDetermined
            @unknown default:
                return .denied
            }
        }
        return .authorized
    }

    // MARK: - 各权限请求

    private func requestMicrophone(completion: @escaping (PermissionStatus) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { [weak self] _ in
                self?.finishRequest(.microphone, completion: completion)
            }
            return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] _ in
            self?.finishRequest(.microphone, completion: completion)
        }
    }

    private func requestPhotoLibraryRead(completion: @escaping (PermissionStatus) -> Void) {
        if #available(iOS 14.0, *) {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] _ in
                self?.finishRequest(.photoLibrary, completion: completion)
            }
            return
        }
        PHPhotoLibrary.requestAuthorization { [weak self] _ in
            self?.finishRequest(.photoLibrary, completion: completion)
        }
    }

    private func requestPhotoLibraryAdd(completion: @escaping (PermissionStatus) -> Void) {
        if #available(iOS 14.0, *) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] _ in
                self?.finishRequest(.photoLibraryAdd, completion: completion)
            }
            return
        }
        PHPhotoLibrary.requestAuthorization { [weak self] _ in
            self?.finishRequest(.photoLibraryAdd, completion: completion)
        }
    }

    private func requestReminders(completion: @escaping (PermissionStatus) -> Void) {
        // EventKit 会缓存授权状态，每次请求使用新实例
        let store = EKEventStore()
        if #available(iOS 17.0, *) {
            store.requestFullAccessToReminders { [weak self] _, _ in
                self?.finishRequest(.reminders, completion: completion)
            }
            return
        }
        store.requestAccess(to: .reminder) { [weak self] _, _ in
            self?.finishRequest(.reminders, completion: completion)
        }
    }
}
