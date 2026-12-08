# 架构与核心概念

> 所属层：引导层 ｜ 前置阅读：[JLBLEKitDoc 快速开始](01-JLBLEKitDoc.md) ｜ 相关文档：[30-连接参考](30-ConnectionReference.md)

本篇介绍贯穿全库的核心概念，是阅读所有业务文档的「公共语言」。

## 会话模型：JL_EntityM 与 JL_ManagerM

一次设备会话由两个对象承载：

```
JL_EntityM（设备实体）
 ├── mPeripheral      CBPeripheral 外设对象
 ├── mUUID / mEdr     BLE / 经典蓝牙地址
 ├── mType            设备类型（音箱/TWS/充电仓/耳机/声卡/手表…）
 ├── mPower 等电量     主机/左耳/右耳/仓电量
 ├── mAuthEnable      设备认证开关
 └── mCmdManager ───> JL_ManagerM（命令中心）
                       ├── mFileManager      文件管理
                       ├── mSmallFileManager 小文件管理
                       ├── mOTAManager       OTA 升级
                       ├── mFlashManager     Flash 操作
                       ├── mChargingBinManager 充电仓
                       ├── mCallManager / mAlarmClockManager / mLightManager
                       ├── mTwsManager / mSpeexManager / mLrcManager
                       ├── mFindDeviceManager / mMusicControlManager
                       ├── mFmManager / mSystemEQ / mSystemTime / mSystemVolume
                       ├── mCustomManager / mBatchManger
                       ├── mSoundCardManager / mDeviceLogs
                       ├── mBigDataManager   大数据传输
                       └── mEntity（反向持有实体）
```

要点：

1. **一个实体对应一个命令中心**：`JL_EntityM.mCmdManager`；命令中心通过 `mEntity` 反向持有实体。
2. **多设备 = 多实体**：每台设备各自持有 Entity 与 Manager 集合，互不串扰；业务侧按 UUID 管理多套会话。
3. **功能 Manager 从命令中心取用**：`manager.mFileManager`、`manager.mSystemEQ` 等；部分 Manager（如 AI 对话、音视频控制、设备配置）为独立实例化，需传入命令中心关联设备。

## 命令收发机制

- 所有业务命令最终由 `JL_ManagerM` 打包为 RCSP 数据，经 `JL_EntityM.writeRcspData:` 写入蓝牙通道。
- 每条命令携带序列号（`mCmdSN`），用于请求-响应配对。
- **超时机制**：命令中心有默认超时（`defaultTimeout`），超时后回调 `JL_CMDStatusNoResponse`，业务侧可据此提示重试。
- 部分命令存在「系统信息查询-结果」两段式接口（如 `cmdGetSystemInfo:` 与 `cmdGetSystemInfoResult`），注意成对使用。

## 三种事件模式

| 模式 | 典型代表 | 适用场景 |
|---|---|---|
| **代理（Delegate）** | `JL_ManagerMDelegate`、`JLConfigPtl`、`JLAVControlProtocol`、`JLAIChatManagerDelegate` | 设备主动推送的持续事件 |
| **Block 回调** | 各 `cmd...result:` 接口 | 一次性的命令回执 |
| **通知（Notification）** | `kJL_MANAGER_SYSTEM_INFO` 等系统消息 | 广播型状态变化 |

实践建议：命令结果用 Block 即时处理；设备推送用代理长期监听；页面释放时记得移除代理与通知监听。

## 存储句柄（Handle）

设备可能挂载多个存储器（内置 Flash、外置 SD 等），SDK 用**句柄**区分：

- 通过 `cmdGetSystemInfo:` 查询系统信息后，从 `getDeviceModel().cardInfo` 获取各存储器句柄与在线状态（如 `reservedAreaOnline`）。
- 文件操作前必须先设置目标句柄（如 `mFileManager.setCurrentFileHandleType:`），句柄离线时操作会失败。
- 句柄会随存储器插拔/上下线变化，**每次操作前重新获取**，不要长期缓存。

## 设备能力位（Device Config）

设备「支持哪些功能」由设备配置信息描述，是所有功能入口的开关来源：

- 连接后先通过 `JLDeviceConfig` 获取对应形态的配置模型（手表/TWS/Dongle/音箱/智能眼镜）。
- 配置模型按功能域分组（翻译/视频/音频/文件管理/AI…），每个能力位是 BOOL 属性。
- **任何功能入口展示与调用前必须检查对应能力位**，节点未上报时为 nil，访问子属性前先判空。

详见 [JLDeviceConfig 设备配置信息](31-JLDeviceConfig.md)。

## 日志（JLLogManager）

```swift
JLLogManager.clearLog()                          // 清理日志
JLLogManager.setLog(true, isMore: false, level: .DEBUG)  // 开关与级别
JLLogManager.log(withTimestamp: true)            // 时间戳
JLLogManager.saveLog(asFile: true)               // 落盘
```

排查设备交互问题时，先开启 DEBUG 级别日志再复现，日志中包含完整的命令收发记录。

## 多设备管理要点

1. 按设备 UUID（`JL_EntityM.mUUID`）建立会话字典，页面只持有当前会话的 Manager。
2. 断连时清理对应实体的代理、通知与进行中的传输任务。
3. 配置类缓存（设备配置、存储句柄）按 UUID 隔离，跨设备不可混用。
