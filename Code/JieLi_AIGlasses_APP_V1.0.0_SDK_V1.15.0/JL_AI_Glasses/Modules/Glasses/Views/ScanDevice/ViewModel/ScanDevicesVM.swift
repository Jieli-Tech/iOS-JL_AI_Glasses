//
//  ScanDevicesVM.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import JL_BLEKit
import JLLogHelper
import RxSwift
import RxCocoa

class ScanDevicesVM: NSObject {

    let devices = BehaviorRelay<[JL_EntityM]>(value: [])
    let pairingState = BehaviorRelay<ScanPairState>(value: .preparePair(nil))
    let disposeBag = DisposeBag()

    private var searchTimeoutTimer: Timer?
    private var isScanning = false

    /// 当前正在配对的设备（配对过程中设备可能已从发现列表/已连接列表中移除，
    /// 用固定引用保证失败回调仍能定位到实体）
    private var pendingPairEntity: JL_EntityM?

    override init() {
        super.init()
        setupBleCallbacks()
    }

    private func setupBleCallbacks() {
        registerDeviceCallback()

        // 使用 RxSwift 监听连接状态
        BleManager.shared.connectionStateObservable
            .subscribe(onNext: { [weak self] event in
                guard let self = self else { return }
                // 蓝牙不可用：无论是否还持有设备实体，都必须让扫描/配对界面收尾
                if event.status == .bleOFF {
                    self.handleBluetoothOff()
                    return
                }
                // 根据 UUID 查找对应的设备（优先使用配对时记录的实体，避免列表已被清理导致查找失败）
                if let entity = self.resolveEntity(for: event.uuid) {
                    switch event.status {
                    case .paired:
                        self.pendingPairEntity = nil
                        self.pairingState.accept(.paired(entity))
                    case .connectFail:
                        self.pendingPairEntity = nil
                        self.pairingState.accept(.pairFailed(entity, R.string.localizable.connectionFailed()))
                    case .disconnectOk:
                        // 配对过程中断开，说明配对未完成，落到失败态而不是停留在「配对中」
                        if case .pairing = self.pairingState.value {
                            self.pendingPairEntity = nil
                            self.pairingState.accept(.pairFailed(entity, R.string.localizable.connectionFailed()))
                        }
                    case .pairFail:
                        self.pendingPairEntity = nil
                        self.pairingState.accept(.pairFailed(entity, R.string.localizable.pairFailed()))
                    case .pairTimeout:
                        self.pendingPairEntity = nil
                        self.pairingState.accept(.pairFailed(entity, R.string.localizable.connectionTimeout()))
                    default:
                        break
                    }
                }
            })
            .disposed(by: disposeBag)
    }

    /// 蓝牙不可用：停止扫描并让界面回到可重试状态
    private func handleBluetoothOff() {
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = nil
        isScanning = false
        switch pairingState.value {
        case .pairing(let entity):
            pendingPairEntity = nil
            pairingState.accept(.pairFailed(entity, R.string.localizable.connectionFailed()))
        case .searching, .deviceList:
            pendingPairEntity = nil
            pairingState.accept(.preparePair(nil))
        default:
            break
        }
    }

    /// 注册设备发现回调
    /// 每次 resetAll 时重新注册，防止被 GlassesProductView/GlassesViewController 等组件覆盖后清掉
    private func registerDeviceCallback() {
        BleManager.shared.onDevicesUpdated = { [weak self] entities in
            guard let self = self else { return }
            self.devices.accept(entities)
            if !entities.isEmpty {
                self.searchTimeoutTimer?.invalidate()
                // 配对流程进行中（配对中/已配对/失败），忽略新的设备发现，避免覆盖配对状态
                switch self.pairingState.value {
                case .pairing, .paired, .pairFailed:
                    break
                default:
                    self.pairingState.accept(.deviceList(entities))
                }
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "ScanDevicesVM 已注册设备发现回调")
    }

    /// 解析连接状态事件对应的设备实体
    /// 依次尝试：已连接列表 -> 发现列表 -> 配对时记录的实体
    private func resolveEntity(for uuid: String) -> JL_EntityM? {
        if let entity = BleManager.shared.connectedDevices.first(where: { $0.mUUID == uuid }) {
            return entity
        }
        if let entity = BleManager.shared.discoverDevices.first(where: { $0.mUUID == uuid }) {
            return entity
        }
        if let entity = pendingPairEntity, entity.mUUID == uuid {
            return entity
        }
        return nil
    }

    /// 开始扫描
    func startScan(timeout: TimeInterval = 10.0) {
        // 兜底拦截：扫描依赖蓝牙，未开启时直接引导去系统设置，不进入「搜索中」假状态
        guard !BluetoothUnavailableAlert.presentIfNeeded() else {
            JLLogManager.logLevel(.DEBUG, content: "[ScanDevicesVM] 蓝牙不可用，已拦截扫描")
            return
        }
        guard !isScanning else { return }
        isScanning = true
        devices.accept([])
        pairingState.accept(.searching)
        BleManager.shared.scan()

        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.stopScan()
            if self.devices.value.isEmpty {
                // 保持 searching 状态，让 UI 显示手动配对选项
            }
        }
    }

    /// 停止扫描
    func stopScan() {
        isScanning = false
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = nil
        BleManager.shared.stopScan()
    }

    /// 当前选中的设备
    private(set) var selectedDevice: JL_EntityM?

    /// 选择设备（仅记录，状态切换由 View 层处理）
    func selectDevice(_ entity: JL_EntityM) {
        selectedDevice = entity
    }

    /// 开始配对
    func startPairing(_ entity: JL_EntityM) {
        // 先停止扫描，防止 onDevicesUpdated 持续推送设备列表，覆盖配对状态
        stopScan()
        pendingPairEntity = entity
        pairingState.accept(.pairing(entity))
        BleManager.shared.connect(to: entity)
    }

    /// 进入准备配对步骤
    func showPreparePair() {
        pairingState.accept(.preparePair(nil))
    }

    /// 重试配对
    func retryPairing(_ entity: JL_EntityM) {
        pendingPairEntity = entity
        pairingState.accept(.pairing(entity))
        BleManager.shared.connect(to: entity)
    }

    /// 重置到搜索状态
    func resetToSearch() {
        startScan()
    }

    /// 重置所有状态（每次启动配对/添加设备时调用）
    func resetAll() {
        JLLogManager.logLevel(.DEBUG, content: "ScanDevicesVM 重置所有状态")
        // 停止扫描
        stopScan()
        // 清空设备列表
        devices.accept([])
        // 重置配对状态
        pairingState.accept(.preparePair(nil))
        // 清空选中设备
        selectedDevice = nil
        // 清空配对中的设备引用
        pendingPairEntity = nil
        // 清空 BleManager 的发现设备列表
        BleManager.shared.discoverDevices = []
        // 重新注册设备发现回调（可能被 GlassesProductView/GlassesViewController 清掉了）
        registerDeviceCallback()
        JLLogManager.logLevel(.DEBUG, content: "ScanDevicesVM 重置完成")
    }
}
