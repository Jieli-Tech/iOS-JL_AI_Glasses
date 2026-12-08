# 附录：状态与错误码汇总

> 所属层：附录 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md)

本篇汇总库内公开的命令状态、连接状态、业务结果码与停止/退出原因枚举，便于各模块回调处理时统一查阅。按约定，本文只列出**枚举名与成员名**及其功能名称级含义，不涉及任何取值、命令码或数据格式；成员含义文字取自对应头文件注释，少量无注释成员按成员名给出功能说明。

---

## 一、通用命令层

头文件：`JL_Divide/JL_TypeEnum.h`。对应模块文档：[30-连接细节参考](30-ConnectionReference.md)、[JLBLEKitDoc](01-JLBLEKitDoc.md)

### JL_CMDStatus（命令执行状态）

所有 `JL_CMD_RESPOND` 命令回调的统一状态。

| 成员名 | 含义 |
| --- | --- |
| `JL_CMDStatusSuccess` | 成功 |
| `JL_CMDStatusFail` | 失败 |
| `JL_CMDStatusUnknownCmd` | 未定义命令 |
| `JL_CMDStatusBusy` | 忙碌 |
| `JL_CMDStatusNoResponse` | 没有收到回复 |
| `JL_CMDStatusCrcErr` | CRC 错误 |
| `JL_CMDStatusDataCrcErr` | 数据 CRC 错误 |
| `JL_CMDStatusParamErr` | 参数错误 |
| `JL_CMDStatusOverLimit` | 数据溢出 |
| `JL_CMDStatusLrcError` | LRC 获取出错 |
| `JL_CMDStatusUnknown` | 未知状态 |

### JLCMDOriginator（命令发起者）

| 成员名 | 含义 |
| --- | --- |
| `JLCMDOriginatorApp` | SDK 端发起 |
| `JLCMDOriginatorDevice` | 设备端发起 |

### JLDevSpecialType（设备特殊类型）

| 成员名 | 含义 |
| --- | --- |
| `JLDevSpecialType_Normal` | 普通正常设备 |
| `JLDevSpecialType_Reconnect` | 回连设备 |

### JL_BLEStatus（BLE 流程状态）

扫描与连接过程中的整体状态通知。

| 成员名 | 含义 |
| --- | --- |
| `JL_BLEStatusFound` | 发现设备 |
| `JL_BLEStatusPaired` | 已配对 |
| `JL_BLEStatusDisconnected` | 断开连接 |
| `JL_BLEStatusOn` | 蓝牙开启 |
| `JL_BLEStatusOff` | 蓝牙关闭 |
| `JL_BLEStatusUnknown` | 状态未知 |

### JL_DeviceBTStatus（设备经典蓝牙状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_DeviceBTStatusDisconnected` | 设备经典蓝牙已断开 |
| `JL_DeviceBTStatusConnected` | 设备经典蓝牙已连接 |
| `JL_DeviceBTStatusUnknown` | 未知 |

### JL_CLASS（功能对象类别）

`JL_ManagerM` 中各功能 Manager 对应的类别标识。

| 成员名 | 含义 |
| --- | --- |
| `JL_CLASS_SmallFile` | 小文件 |
| `JL_CLASS_File` | 文件 |
| `JL_CLASS_OTA` | OTA |
| `JL_CLASS_Flash` | Flash |
| `JL_CLASS_ChargingBin` | 充电仓 |
| `JL_CLASS_AlarmClock` | 闹钟 |
| `JL_CLASS_Light` | 灯光 |
| `JL_CLASS_Tws` | TWS |
| `JL_CLASS_SoundCard` | 声卡 |
| `JL_CLASS_Call` | 通话 |
| `JL_CLASS_Speex` | 魔音（Speex） |
| `JL_CLASS_Lrc` | 歌词 |
| `JL_CLASS_FindDevice` | 查找设备 |
| `JL_CLASS_MusicControl` | 音乐控制 |
| `JL_CLASS_Fm` | FM |
| `JL_CLASS_SystemEQ` | 系统 EQ |
| `JL_CLASS_SystemTime` | 系统时间 |
| `JL_CLASS_SystemVolume` | 系统音量 |
| `JL_CLASS_Custom` | 自定义 |
| `JL_CLASS_Batch` | 批量生产 |
| `JL_CLASS_DeviceLogs` | 设备日志 |
| `JL_CLASS_BigData` | 大数据 |

---

## 二、连接实体状态

头文件：`JL_EntityM.h`。对应模块文档：[30-连接细节参考](30-ConnectionReference.md)

### JL_EntityM_Status（连接实体状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_EntityM_StatusBleOFF` | BLE 蓝牙未开启 |
| `JL_EntityM_StatusConnectFail` | BLE 连接失败 |
| `JL_EntityM_StatusConnecting` | BLE 正在连接 |
| `JL_EntityM_StatusConnectRepeat` | BLE 重复连接 |
| `JL_EntityM_StatusConnectTimeout` | BLE 连接超时 |
| `JL_EntityM_StatusConnectRefuse` | BLE 被拒绝 |
| `JL_EntityM_StatusPairFail` | 配对失败 |
| `JL_EntityM_StatusPairTimeout` | 配对超时 |
| `JL_EntityM_StatusPaired` | 已配对 |
| `JL_EntityM_StatusMasterChanging` | 正在主从切换 |
| `JL_EntityM_StatusDisconnectOk` | 已断开成功 |
| `JL_EntityM_StatusNull` | Entity 为空 |

### JLEntityConnectType（连接类型）

| 成员名 | 含义 |
| --- | --- |
| `JLEntityConnectTypeBLE` | BLE 连接 |
| `JLEntityConnectTypeSPP` | SPP 连接 |
| `JLEntityConnectTypeATT` | ATT 连接 |

---

## 三、文件与存储结果码

头文件：`JL_ManagerM/JL_FileManager/JL_FileManager.h`、`JL_ManagerM/JL_SmallFileManager/JL_SmallFileManager.h`。对应模块文档：[32-文件与存储](32-FileAndStorage.md)

### JL_FileOperationEnvironmentType（文件操作环境类型）

| 成员名 | 含义 |
| --- | --- |
| `JL_FileOperationEnvironmentTypeBigFileTransmission` | 大文件传输 |
| `JL_FileOperationEnvironmentTypeDeleteFile` | 删除文件 |
| `JL_FileOperationEnvironmentTypeFormatting` | 格式化 |
| `JL_FileOperationEnvironmentTypeFatfsTransmission` | FAT 文件传输 |

### JL_DeleteFileLastType（删除文件是否最后一个）

| 成员名 | 含义 |
| --- | --- |
| `JL_DeleteFileLastTypeIsNotLast` | 不是最后一个文件 |
| `JL_DeleteFileLastTypeIsLast` | 是最后一个文件 |

### JL_BrowseReason（文件浏览原因）

| 成员名 | 含义 |
| --- | --- |
| `JL_BrowseReasonCommandEnd` | 读取完当前命令请求的文件 |
| `JL_BrowseReasonFolderEnd` | 读取完当前目录的文件 |
| `JL_BrowseReasonPlaySuccess` | 点播成功 |
| `JL_BrowseReasonBusy` | 设备繁忙 |
| `JL_BrowseReasonDataFail` | 目录数据发送失败 |
| `JL_BrowseReasonReading` | 正在读取中 |
| `JL_BrowseReasonUnknown` | 未知原因 |

### JL_FileContentResult（文件内容读取结果）

| 成员名 | 含义 |
| --- | --- |
| `JL_FileContentResultStart` | 开始传输 |
| `JL_FileContentResultReading` | 正在读取 |
| `JL_FileContentResultEnd` | 读取结束 |
| `JL_FileContentResultCancel` | 取消读取 |
| `JL_FileContentResultFail` | 读取失败 |
| `JL_FileContentResultNull` | 文件不存在 |
| `JL_FileContentResultDataError` | 数据错误 |
| `JL_FileContentResultCrcFail` | CRC 校验失败 |

### JL_FileDataType（文件数据传输状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_FileDataTypeDo` | 开始传输文件数据 |
| `JL_FileDataTypeDone` | 结束传输文件数据 |
| `JL_FileDataTypeDoing` | 正在传输文件数据 |
| `JL_FileDataTypeCancel` | 取消传输文件数据 |
| `JL_FileDataTypeError` | 传输文件数据出错 |
| `JL_FileDataTypeUnknown` | 未知 |

### JL_BigFileTransferCode（大文件写入结果码）

| 成员名 | 含义 |
| --- | --- |
| `JL_BigFileTransferCodeSuccess` | 成功 |
| `JL_BigFileTransferCodeFail` | 写失败 |
| `JL_BigFileTransferCodeOutOfRange` | 数据超出范围 |
| `JL_BigFileTransferCodeCrcFail` | CRC 校验失败 |
| `JL_BigFileTransferCodeOutOfMemory` | 内存不足 |

### JL_BigFileResult（大文件传输结果）

| 成员名 | 含义 |
| --- | --- |
| `JL_BigFileTransferStart` | 开始大文件数据传输 |
| `JL_BigFileTransferDownload` | 传输大文件有效数据 |
| `JL_BigFileTransferEnd` | 结束大文件数据传输 |
| `JL_BigFileTransferOutOfRange` | 大文件传输数据超范围 |
| `JL_BigFileTransferFail` | 大文件传输失败 |
| `JL_BigFileCrcError` | 大文件校验失败 |
| `JL_BigFileOutOfMemory` | 空间不足 |
| `JL_BigFileTransferCancel` | 取消传输 |
| `JL_BigFileTransferNoResponse` | 设备没有响应 |

### JL_SmallFileOperate（小文件操作结果）

头文件：`JL_ManagerM/JL_SmallFileManager/JL_SmallFileManager.h`。

| 成员名 | 含义 |
| --- | --- |
| `JL_SmallFileOperateFail` | 失败 |
| `JL_SmallFileOperateDoing` | 操作中 |
| `JL_SmallFileOperateSuceess` | 成功 |
| `JL_SmallFileOperateUnknown` | 未知 |
| `JL_SmallFileOperateExcess` | 超量 |
| `JL_SmallFileOperateCrcError` | CRC 错误 |
| `JL_SmallFileOperateTimeout` | 超时 |

---

## 四、录音与音视频录制状态

头文件：`JL_Model/JLModel_SPEEX.h`、`JL_ManagerM/JLAVControlManager/Models/JLAVRecordStatus.h`。对应模块文档：[33-音频与录音](33-AudioAndRecord.md)、[JLAVControlManager](13-JLAVControlManager.md)

### JL_SpeakType（录音状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_SpeakTypeDo` | 开始录音 |
| `JL_SpeakTypeDone` | 结束录音 |
| `JL_SpeakTypeDoing` | 正在录音 |
| `JL_SpeakTypeDoneFail` | 结束失败 |

### JLSpeakDownReason（录音结束原因 / VAD 方式）

| 成员名 | 含义 |
| --- | --- |
| `JLSpeakDownNormal` | 正常 |
| `JLSpeakDownByDevice` | 取消 |

### JL_SpeakDataType（录音音频数据类型）

| 成员名 | 含义 |
| --- | --- |
| `JL_SpeakDataTypePCM` | PCM 数据 |
| `JL_SpeakDataTypeSPEEX` | SPEEX 数据 |
| `JL_SpeakDataTypeOPUS` | OPUS 数据 |
| `JL_SpeakDataTypeMSBC` | MSBC 数据 |
| `JL_SpeakDataTypeJLA_V2` | JLA_V2 数据 |

### JLRecordSampleRate（录音采样率）

| 成员名 | 含义 |
| --- | --- |
| `JLRecordSampleRate8K` | 8000 采样率 |
| `JLRecordSampleRate16K` | 16000 采样率 |

### JLAVRecordStatusState（录像/录音状态）

| 成员名 | 含义 |
| --- | --- |
| `JLAVRecordStatusStateStopped` | 已停止 |
| `JLAVRecordStatusStateRecording` | 录制中 |
| `JLAVRecordStatusStatePaused` | 已暂停（仅录像） |

### JLAVRecordStopReason（录像/录音停止原因）

| 成员名 | 含义 |
| --- | --- |
| `JLAVRecordStopReasonManual` | 手动停止 |
| `JLAVRecordStopReasonTimeout` | 超时停止 |
| `JLAVRecordStopReasonStorageOff` | 存储器移除停止 |
| `JLAVRecordStopReasonIOError` | IO 错误停止 |

---

## 五、AI 对话状态

头文件：`JL_ManagerM/JL_AIManager/JLAIChatManager.h`。对应模块文档：[JLAIChatManager](12-JLAIChatManager.md)

### JLAIChatMode（AI 对话模式）

| 成员名 | 含义 |
| --- | --- |
| `JLAIChatModeSingle` | 单轮对话 |
| `JLAIChatModeContinuous` | 连续对话 |

### JLAIChatState（AI 对话状态）

| 成员名 | 含义 |
| --- | --- |
| `JLAIChatStateIdle` | 空闲（已退出对话流程） |
| `JLAIChatStateWaiting` | 等待用户说话 |
| `JLAIChatStateRecording` | 正在拾音（设备采麦，App 侧应暂停本地播报） |
| `JLAIChatStateProcessing` | 正在处理（接收文本数据） |
| `JLAIChatStateUploading` | 正在上传（大文件，例如图片） |
| `JLAIChatStatePlaying` | 正在播报（接收语音播报数据） |
| `JLAIChatStateCapturing` | 正在拍照 |

### JLAIChatExitReason（AI 对话退出原因）

| 成员名 | 含义 |
| --- | --- |
| `JLAIChatExitReasonManual` | 主动退出 |
| `JLAIChatExitReasonTimeout` | 超时退出 |
| `JLAIChatExitReasonRecordFail` | 录音失败 |
| `JLAIChatExitReasonNoResource` | 资源缺失 |
| `JLAIChatExitReasonNetwork` | 网络异常 |
| `JLAIChatExitReasonAuth` | 鉴权失败 |
| `JLAIChatExitReasonCloud` | 云服务错误 |

### JLAIChatAction（传输操作行为）

| 成员名 | 含义 |
| --- | --- |
| `JLAIChatActionTransferData` | 传输大数据 |
| `JLAIChatActionTransferFile` | 传输大文件 |

---

## 六、流媒体状态与错误

头文件：`StreamTransfer/Models/JLStreamDataModel.h`。对应模块文档：[JLStreamTransfer](38-JLStreamTransfer.md)

### JLStreamTransferStatus（流媒体传输状态）

| 成员名 | 含义 |
| --- | --- |
| `JLStreamTransferStatusSuccess` | 成功 |
| `JLStreamTransferStatusBusyOrFailed` | 设备忙 / 开启失败 |
| `JLStreamTransferStatusNotSupport` | 参数不支持 |

### JLStreamErrorReason（流媒体异常报告原因）

| 成员名 | 含义 |
| --- | --- |
| `JLStreamErrorReasonMissingHeader` | 缺失头数据（需重新发送首包） |
| `JLStreamErrorReasonDecodeFailed` | 解码失败 / 数据损坏 |
| `JLStreamErrorReasonCRCCheckFailed` | CRC 校验失败 |
| `JLStreamErrorReasonUnknown` | 其他未知错误 |

### JLStreamDataType（流媒体数据类型）

| 成员名 | 含义 |
| --- | --- |
| `JLStreamDataTypeMic` | 麦克风 |
| `JLStreamDataTypeCamera` | 摄像头 |
| `JLStreamDataTypeLocalDevice` | 本机设备 |

---

## 七、大数据传输状态

头文件：`JL_ManagerM/JL_BigDataManager/JL_BigDataManager.h`。对应模块文档：[JL_BigDataManager](35-JL_BigDataManager.md)

### JL_BigDataStatus（大数据传输状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_BigDataStatusSendSuccess` | 成功 |
| `JL_BigDataStatusSendFailCRC` | CRC 校验失败 |
| `JL_BigDataStatusSendFailSEQ` | SEQ 不对 |
| `JL_BigDataStatusSendFailFormat` | 数据类型不支持 |
| `JL_BigDataStatusSendFailWay` | 传输方式不支持 |
| `JL_BigDataStatusSendFailOutOfRange` | 数据长度超范围 |
| `JL_BigDataStatusSendFailWrite` | 写入数据失败 |
| `JL_BigDataStatusSendFailMissingParameter` | 缺少配置参数 |
| `JL_BigDataStatusSendFailCmd` | 命令错误 |
| `JL_BigDataStatusSendFailTimeout` | 超时 |
| `JL_BigDataStatusGet` | 收到数据 |
| `JL_BigDataStatusCancelByUser` | 用户主动取消 |
| `JL_BigDataStatusCancelByDevice` | 设备主动取消 |
| `JL_BigDataStatusSendFailUnknown` | 未知错误 |

### JL4GUpgradeStatus（4G 模块升级状态）

头文件：`JL_ManagerM/JL4GModelUpdateMgr/JL4GUpgradeManager.h`。

| 成员名 | 含义 |
| --- | --- |
| `JL4GUpgradeStatusFinish` | 完成 |
| `JL4GUpgradeStatusStart` | 开始 |
| `JL4GUpgradeStatusTransporting` | 传输中 |
| `JL4GUpgradeStatusDeviceProcessing` | 设备处理中 |

---

## 八、Auracast 状态与错误码

头文件：`Auracast/JLAuracastManager.h`、`Auracast/Model/JLBroadcastDataModel.h`、`Auracast/Model/JLAuracastDevStateModel.h`。对应模块文档：[JLAuracastDoc](42-JLAuracastDoc.md)、[37-TWS 与 Auracast](37-TwsAndAuracast.md)

### JLAuracastScanState（广播搜索状态）

| 成员名 | 含义 |
| --- | --- |
| `JLAuracastScanStateSuccess` | 操作成功 / 不在搜索状态 |
| `JLAuracastScanStateScanning` | 正在搜索，请勿重复操作 |
| `JLAuracastScanStateForbidden` | 收听广播过程不允许扫描 |
| `JLAuracastScanStateBusy` | 设备繁忙 |

### JLAuracastScanType（广播扫描类型）

| 成员名 | 含义 |
| --- | --- |
| `JLAuracastScanTypeStop` | 停止 |
| `JLAuracastScanTypeStart` | 开始 |
| `JLAuracastScanTypeQuery` | 查询 |

### JLBroadcastSyncState（广播同步状态）

同步状态为空闲时，需结合错误码检查是否存在错误。

| 成员名 | 含义 |
| --- | --- |
| `JLBroadcastSyncStateIdle` | 空闲 |
| `JLBroadcastSyncStateSyncing` | 同步中 |
| `JLBroadcastSyncStateSuccess` | 同步成功 |

### JLBroadcastErrorCode（广播错误码）

| 成员名 | 含义 |
| --- | --- |
| `JLBroadcastErrorCodeNone` | 无错误 |
| `JLBroadcastErrorCodeName` | 广播名称不匹配 |
| `JLBroadcastErrorCodeAddress` | 广播地址不匹配 |
| `JLBroadcastErrorCodeID` | 广播 ID 不匹配 |
| `JLBroadcastErrorCodeKey` | 广播密钥不匹配 |
| `JLBroadcastErrorCodeSyncFailed` | 同步失败 |
| `JLBroadcastErrorCodeSyncTimeout` | 同步超时 |
| `JLBroadcastErrorCodeSyncLost` | 同步丢失 |

### JLAuracastLoginState（Auracast 登录状态）

| 成员名 | 含义 |
| --- | --- |
| `JLAuracastLoginStateLogout` | 未登录 |
| `JLAuracastLoginStateLogin` | 已登录 |

---

## 九、翻译业务状态

头文件：`AudioDevices/JL_TwsManager/Translate/` 目录。对应模块文档：[JLTranslationManager](16-JLTranslationManager.md)

### JLTranslateSetResultType（翻译设置结果）

| 成员名 | 含义 |
| --- | --- |
| `JLTranslateSetResultTypeSuccess` | 成功 |
| `JLTranslateSetResultTypeSameMode` | 模式相同 |
| `JLTranslateSetResultTypeParamErr` | 参数错误 |
| `JLTranslateSetResultTypeCall` | 通话中 |
| `JLTranslateSetResultTypeAudioPlaying` | 音频播放中 |
| `JLTranslateSetResultTypeBusy` | 系统繁忙 |
| `JLTranslateSetResultTypeFail` | 操作失败 |

### JLTranslateTWSMachineState（同声翻译 TWS 状态机）

头文件：`AudioDevices/JL_TwsManager/Translate/SimultaneousTranslation/JLTranslateTWSStateMachine.h`。

| 成员名 | 含义 |
| --- | --- |
| `JLTranslateTWSMachineStateIdle` | 空闲 |
| `JLTranslateTWSMachineStateEntering` | 正在进入 TWS 分离 |
| `JLTranslateTWSMachineStateScanningSlave` | 正在搜索从机 |
| `JLTranslateTWSMachineStateConnectingSlave` | 正在连接从机 |
| `JLTranslateTWSMachineStateSlaveReady` | 从机就绪 |
| `JLTranslateTWSMachineStateWorking` | 同声翻译工作中 |
| `JLTranslateTWSMachineStateExiting` | 正在退出 |
| `JLTranslateTWSMachineStateError` | 异常 |

---

## 十、手表运动状态

头文件：`Watch/Enums/JLWatchEnum.h`。对应模块文档：[36-穿戴与健康](36-WearableAndHealth.md)

### JL_WearSyncStatus（运动同步操作状态）

| 成员名 | 含义 |
| --- | --- |
| `JL_WearSyncStatus_ReadInfo` | 读取运动信息 |
| `JL_WearSyncStatus_Start` | 开始运动 |
| `JL_WearSyncStatus_EndByApp` | APP 结束运动 |
| `JL_WearSyncStatus_EndByDevice` | 固件结束运动 |
| `JL_WearSyncStatus_Pause` | 暂停运动 |
| `JL_WearSyncStatus_Continue` | 继续运动 |
| `JL_WearSyncStatus_RealTimeInfoRequire` | 请求运动实时数据 |

### WatchSportStatus（运动状态）

| 成员名 | 含义 |
| --- | --- |
| `WatchSportStatus_Pause` | 暂停 |
| `WatchSportStatus_Motion` | 运动中 |

---

## 收录说明

- **收录范围**：`JL_TypeEnum.h`（通用命令层）以及各业务 Manager / 模型头文件中的状态、结果码、停止/退出原因类枚举，按功能域分为十个分组。
- **排除原则**：
  1. 仅收录「状态 / 结果码 / 停止原因」性质或理解回调所必需的枚举；纯配置项枚举（如翻译模式、运动模式、健康数据类型、设置掩码等）不在本篇范围内；
  2. 只写枚举成员名与功能名称级含义，不出现任何取值、命令码或数据格式；
  3. 无注释成员按成员名给出功能说明，语义以头文件与对应模块文档为准。
