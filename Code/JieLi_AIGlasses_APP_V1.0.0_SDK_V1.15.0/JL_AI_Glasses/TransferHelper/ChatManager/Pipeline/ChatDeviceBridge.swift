//
//  ChatDeviceBridge.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JL_BLEKit
import JLLogHelper
import RxSwift

// MARK: - 设备事件

/// 设备侧异步事件（桥只做解包与转发，不做状态判断）
enum ChatDeviceEvent {
    /// 设备请求进入 AI 对话
    case requestEnter(sessionId: UInt8, config: JLAIChatConfig)
    /// 设备请求退出 AI 对话
    case requestExit(reason: JLAIChatExitReason)
    /// 对话状态变化
    case stateChanged(status: JLAIChatStatus)
    /// 设备实时录音数据（OPUS，需由上游解码）
    case audioData(Data)
    /// 设备主动开始录音
    case recordStartByDevice(params: JLRecordParams)
    /// 设备主动停止录音
    case recordStopByDevice(param: JLSpeechRecognition)
    /// 录音状态变化
    case recordStatus(JL_SpeakType)
    /// 拍照资源信息
    case resourceInfo(JLAVCaptureModel)
    /// 设备主动发起拍照请求
    case captureRequest(opSN: UInt8, sessionId: UInt8)
    /// 文件读回进度/结果
    case fileRead(result: JL_FileContentResult, data: Data?, progress: Float)
}

// MARK: - 设备桥抽象

/// 设备桥抽象：封装全部 BLEKit 调用，仅由 Coordinator 依赖，UI 不直接触碰
protocol ChatDeviceBridging: AnyObject {

    /// 设备事件流
    var events: Observable<ChatDeviceEvent> { get }

    /// 绑定当前会话设备（切换设备/断连后重新调用）
    func bind(manager: JL_ManagerM)

    /// 复位（断连清理）
    func reset()

    /// 设备是否支持 AI 对话（0xD9 type=0x09 aiFunc.supportChat）
    func supportsAIChat() -> Bool

    /// 设备是否支持拍照（0xD9 type=0x05 videoFunc.supportPhoto）
    func supportsPhotoCapture() -> Bool

    // MARK: AI 对话命令

    func chatEnter(sessionId: UInt8, timeout: UInt16, config: JLAIChatConfig?, result: JL_CMD_RESPOND?)
    func chatGetState(result: @escaping (JL_CMDStatus, JLAIChatStatus?) -> Void)
    func chatExit(result: JL_CMD_RESPOND?)
    func replyEnter(accept: Bool, config: JLAIChatConfig?, result: JL_CMD_RESPOND?)
    func replyExit(result: JL_CMD_RESPOND?)
    func notifyAction(_ action: JLAIChatAction, start: Bool, result: JL_CMD_RESPOND?)

    // MARK: 实时录音

    func startDeviceAudio(params: JLRecordParams, result: JL_CMD_RESPOND?)
    func stopDeviceAudio(reason: JLSpeakDownReason, result: JL_CMD_RESPOND?)

    // MARK: 大数据下发

    func sendAIText(_ text: String, textType: JLBDTTextType, supplier: JLBDTSupplier)
    func sendTTSAudio(_ audio: Data, completion: ((JL_BigDataStatus) -> Void)?)

    // MARK: 拍照 / 录像 / 大文件回读

    func capturePhoto(sessionId: UInt8, result: JL_CMD_RESPOND?)
    /// 回复设备主动发起的拍照请求（result: 0x00 接受，其余为拒绝原因）
    func replyCaptureResponse(opSN: UInt8, result: UInt8)
    func controlPlayback(action: String) -> Observable<String>
    func startVideoRecord(sessionId: UInt8, result: JL_CMD_RESPOND?)
    func stopVideoRecord(sessionId: UInt8, reason: JLAVRecordStopReason, result: JL_CMD_RESPOND?)
    func readResource(_ model: JLAVCaptureModel)
    func cancelFileRead()
}

// MARK: - 设备桥实现

/// BLEKit 设备对象与命令的统一封装
final class ChatDeviceBridge: NSObject, ChatDeviceBridging {

    private let chatManager = JLAIChatManager()
    private var boundManager: JL_ManagerM?
    private var devAudioManager: JLDevAudioManager?
    private var avControlManager: JLAVControlManager?
    private var playerCtrl: JLDevPlayerCtrl?

    private let eventsSubject = PublishSubject<ChatDeviceEvent>()

    var events: Observable<ChatDeviceEvent> {
        eventsSubject.asObservable()
    }

    // MARK: - 初始化

    override init() {
        super.init()
        chatManager.delegate = self
    }

    // MARK: - 能力查询

    func supportsAIChat() -> Bool {
        guard let uuid = boundManager?.mBLE_UUID else {
            return false
        }
        // 配置未获取到时视为放行，避免设备已就绪但配置回调晚于 ENTER 时误拒
        guard let config = JLDeviceConfig.share().deviceGetAIGlassesConfig(withUUID: uuid) else {
            return true
        }
        return config.aiFunc?.supportChat ?? false
    }

    func supportsPhotoCapture() -> Bool {
        guard let uuid = boundManager?.mBLE_UUID else {
            return false
        }
        // 配置未获取到时按可支持处理，由实际命令回包再兜底
        guard let config = JLDeviceConfig.share().deviceGetAIGlassesConfig(withUUID: uuid),
              let videoFunc = config.videoFunc else {
            return true
        }
        return videoFunc.supported && videoFunc.supportPhoto
    }

    // MARK: - 绑定 / 复位

    func bind(manager: JL_ManagerM) {
        boundManager = manager
        chatManager.resetState()

        let audioManager = JLDevAudioManager(manager: manager)
        audioManager.delegate = self
        devAudioManager = audioManager

        let avManager = JLAVControlManager.sharedManager(withManager: manager)
        avManager.addDelegate(self)
        avControlManager = avManager

        playerCtrl = JLDevPlayerCtrl()

        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 已绑定设备 uuid=\(manager.mBLE_UUID)")
    }

    func reset() {
        devAudioManager?.delegate = nil
        avControlManager?.removeDelegate(self)
        devAudioManager = nil
        avControlManager = nil
        playerCtrl = nil
        boundManager = nil
        chatManager.resetState()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 已复位")
    }

    // MARK: - AI 对话命令

    func chatEnter(sessionId: UInt8, timeout: UInt16, config: JLAIChatConfig?, result: JL_CMD_RESPOND?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] chatEnter 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] chatEnter sessionId=\(sessionId) timeout=\(timeout)")
        chatManager.chatEnter(manager, sessionId: sessionId, timeout: timeout, config: config, result: result)
    }

    func chatGetState(result: @escaping (JL_CMDStatus, JLAIChatStatus?) -> Void) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] chatGetState 未绑定设备")
            result(.noResponse, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] chatGetState")
        chatManager.chatGetState(manager, result: result)
    }

    func chatExit(result: JL_CMD_RESPOND?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] chatExit 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] chatExit")
        chatManager.chatExit(manager, result: result)
    }

    func replyEnter(accept: Bool, config: JLAIChatConfig?, result: JL_CMD_RESPOND?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] replyEnter 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] replyEnter accept=\(accept)")
        chatManager.replyEnterMode(manager, accept: accept, config: config, result: result)
    }

    func replyExit(result: JL_CMD_RESPOND?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] replyExit 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] replyExit")
        chatManager.replyExitMode(manager, result: result)
    }

    func notifyAction(_ action: JLAIChatAction, start: Bool, result: JL_CMD_RESPOND?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] notifyAction 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] notifyAction action=\(action.rawValue) start=\(start)")
        chatManager.notifyTransferAction(action, start: start, manager: manager, result: result)
    }

    // MARK: - 实时录音

    func startDeviceAudio(params: JLRecordParams, result: JL_CMD_RESPOND?) {
        guard let manager = boundManager, let audioManager = devAudioManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] startDeviceAudio 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] startDeviceAudio type=\(params.mDataType.rawValue) sampleRate=\(params.mSampleRate.rawValue)")
        audioManager.cmdStartRecord(manager, params: params, result: result)
    }

    func stopDeviceAudio(reason: JLSpeakDownReason, result: JL_CMD_RESPOND?) {
        guard let manager = boundManager, let audioManager = devAudioManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] stopDeviceAudio 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] stopDeviceAudio reason=\(reason.rawValue)")
        audioManager.cmdStopRecord(manager, reason: reason, result: result)
    }

    // MARK: - 大数据下发

    func sendAIText(_ text: String, textType: JLBDTTextType, supplier: JLBDTSupplier) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] sendAIText 未绑定设备")
            return
        }
        let payload = JLBDTAIPayload.packAITextType(textType, supplier: supplier, text: text)
        let bigData = JL_BigData()
        bigData.mType = 3
        bigData.mData = payload
        manager.mBigDataManager.cmdInputBigData(bigData)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 下发 AI 文本 type=\(textType.rawValue) len=\(payload.count)")
    }

    func sendTTSAudio(_ audio: Data, completion: ((JL_BigDataStatus) -> Void)?) {
        guard let manager = boundManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] sendTTSAudio 未绑定设备")
            completion?(.sendFailUnknown)
            return
        }
        let payload = JLBDTAIPayload.packTTSAudio(audio)
        let bigData = JL_BigData()
        bigData.mType = 4
        bigData.mData = payload
        bigData.sendCompletion = { status in
            completion?(status)
        }
        manager.mBigDataManager.cmdInputBigData(bigData)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 下发 TTS 音频 len=\(payload.count)")
    }

    // MARK: - 拍照 / 大文件回读

    func capturePhoto(sessionId: UInt8, result: JL_CMD_RESPOND?) {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] capturePhoto 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] capturePhoto sessionId=\(sessionId)")
        avManager.capturePhoto(withSessionId: sessionId, deviceNumber: nil, callBack: result ?? { _, _, _ in })
    }

    func replyCaptureResponse(opSN: UInt8, result: UInt8) {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] replyCaptureResponse 未绑定设备")
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] replyCaptureResponse opSN=\(opSN) result=\(result)")
        avManager.replyCaptureResponse(withOpSN: opSN, result: result)
    }

    func controlPlayback(action: String) -> Observable<String> {
        guard let manager = boundManager, let player = playerCtrl else {
            return Observable.error(ChatError.deviceBusy)
        }
        switch action {
        case "play":
            return switchToMusicMode(manager: manager).map { "已切换音乐模式" }
        case "pause":
            return sendPlayerCommand(0x01, manager: manager, player: player).map { "已暂停播放" }
        case "next":
            return sendPlayerCommand(0x03, manager: manager, player: player).map { "已切换下一首" }
        case "previous":
            return sendPlayerCommand(0x02, manager: manager, player: player).map { "已切换上一首" }
        default:
            return Observable.error(ChatError.deviceBusy)
        }
    }

    private func switchToMusicMode(manager: JL_ManagerM) -> Observable<Void> {
        Observable<Void>.create { observer in
            manager.cmdFunction(.COMMON, command: 0x01, extend: 0) { status, _, _ in
                if status == .success {
                    observer.onNext(())
                    observer.onCompleted()
                } else {
                    observer.onError(ChatError.deviceBusy)
                }
            }
            return Disposables.create()
        }
        .timeout(.seconds(3), scheduler: MainScheduler.instance)
    }

    private func sendPlayerCommand(_ command: UInt8,
                                   manager: JL_ManagerM,
                                   player: JLDevPlayerCtrl) -> Observable<Void> {
        Observable<Void>.create { observer in
            player.cmdPlayerCtrl(command, second: 0, manager: manager) { status, _, _ in
                if status == .success {
                    observer.onNext(())
                    observer.onCompleted()
                } else {
                    observer.onError(ChatError.deviceBusy)
                }
            }
            return Disposables.create()
        }
        .timeout(.seconds(3), scheduler: MainScheduler.instance)
    }

    func startVideoRecord(sessionId: UInt8, result: JL_CMD_RESPOND?) {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] startVideoRecord 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] startVideoRecord sessionId=\(sessionId)")
        avManager.startVideoRecord(withSessionId: sessionId, deviceNumber: nil, callBack: result ?? { _, _, _ in })
    }

    func stopVideoRecord(sessionId: UInt8, reason: JLAVRecordStopReason, result: JL_CMD_RESPOND?) {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] stopVideoRecord 未绑定设备")
            result?(.noResponse, 0, nil)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] stopVideoRecord sessionId=\(sessionId)")
        avManager.stopVideoRecord(withSessionId: sessionId, reason: reason, callBack: result ?? { _, _, _ in })
    }

    func readResource(_ model: JLAVCaptureModel) {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] readResource 未绑定设备")
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] readResource")
        avManager.readFile(withResourceInfo: model) { [weak self] result, size, data, progress in
            self?.eventsSubject.onNext(.fileRead(result: result, data: data, progress: progress))
            JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 文件回读 result=\(result.rawValue) progress=\(progress)")
        }
    }

    func cancelFileRead() {
        guard boundManager != nil, let avManager = avControlManager else {
            JLLogManager.logLevel(.ERROR, content: "[AIChatBridge] cancelFileRead 未绑定设备")
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] cancelFileRead")
        avManager.cancelFileRead()
    }
}

// MARK: - JLAIChatManagerDelegate

extension ChatDeviceBridge: JLAIChatManagerDelegate {

    func aiChatManager(_ mgr: JLAIChatManager, didRequestEnterWithSessionId sessionId: UInt8, config: JLAIChatConfig) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 设备请求进入 sessionId=\(sessionId) cfg=\(config.rawValue)")
        eventsSubject.onNext(.requestEnter(sessionId: sessionId, config: config))
    }

    func aiChatManager(_ mgr: JLAIChatManager, didRequestExitWith reason: JLAIChatExitReason) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 设备请求退出 reason=\(reason.rawValue)")
        eventsSubject.onNext(.requestExit(reason: reason))
    }

    func aiChatManager(_ mgr: JLAIChatManager, didChangeState status: JLAIChatStatus) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 状态变化 sessionId=\(status.sessionId) state=\(status.state.rawValue)")
        eventsSubject.onNext(.stateChanged(status: status))
    }
}

// MARK: - JLDevAudioManagerDelegate

extension ChatDeviceBridge: JLDevAudioManagerDelegate {

    func devAudioManager(_ manager: JLDevAudioManager, audio data: Data) {
        eventsSubject.onNext(.audioData(data))
    }

    func devAudioManager(_ manager: JLDevAudioManager, startByDeviceWithParam param: JLRecordParams) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 设备主动开始录音")
        eventsSubject.onNext(.recordStartByDevice(params: param))
    }

    func devAudioManager(_ manager: JLDevAudioManager, stopByDeviceWithParam param: JLSpeechRecognition) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 设备主动停止录音")
        eventsSubject.onNext(.recordStopByDevice(param: param))
    }

    func devAudioManager(_ manager: JLDevAudioManager, status: JL_SpeakType) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 录音状态 \(status.rawValue)")
        eventsSubject.onNext(.recordStatus(status))
    }
}

// MARK: - JLAVControlProtocol

/// AI 对话链路只关心拍照两项通知；录像/录音状态由 GlassesDeviceInitViewModel 消费。
/// 协议其余方法保持不实现，由 JLAVControlManager 的 respondsToSelector 守卫兜住。
extension ChatDeviceBridge: JLAVControlProtocol {

    func avControlManager(_ mgr: JLAVControlManager, didReceiveResourceInfo model: JLAVCaptureModel) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 收到拍照资源信息")
        eventsSubject.onNext(.resourceInfo(model))
    }

    func avControlManager(_ mgr: JLAVControlManager, didReceiveCaptureRequestFromDevice opSN: UInt8, sessionId: UInt8) {
        JLLogManager.logLevel(.DEBUG, content: "[AIChatBridge] 设备请求拍照 opSN=\(opSN) sessionId=\(sessionId)")
        eventsSubject.onNext(.captureRequest(opSN: opSN, sessionId: sessionId))
    }
}
