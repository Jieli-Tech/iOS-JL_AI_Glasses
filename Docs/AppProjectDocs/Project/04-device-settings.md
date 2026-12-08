# 04 设备设置与控制

> 所属层：设备能力层 ｜ 相关文档：[03 设备信息与能力配置](03-device-info-config.md)、[14 状态码与错误处理](14-status-errors.md)

本文只保留 JL_AI_Glasses 已使用或 AI 眼镜常见的能力，接口以 `JL_ManagerM` 持有的管理器为准。

---

## 4.1 管理器入口

连接就绪后，通过 `JL_ManagerM` 直接访问：

| 能力 | 属性 | 类 |
|------|------|----|
| 音量 | `mSystemVolume` | `JL_SystemVolume` |
| EQ | `mSystemEQ` | `JL_SystemEQ` |
| 系统时间 | `mSystemTime` | `JL_SystemTime` |
| 播放器控制 | `mMusicControlManager` / `JLDevPlayerCtrl` | `JL_MusicControlManager` / `JLDevPlayerCtrl` |
| 查找设备 | `mFindDeviceManager` | `JL_FindDeviceManager` |
| 灯光 | `mLightManager` | `JL_LightManager` |
| 闹钟 | `mAlarmClockManager` | `JL_AlarmClockManager` |
| 设备日志 | `mDeviceLogs` | `JL_DeviceLogs` |

主工程访问方式：

```swift
guard let manager = BleManager.shared.currentDevice?.mCmdManager else { return }
```

---

## 4.2 音量

### 4.2.1 接口

```objc
/// 是否支持多通道音量（媒体 + 通话）
@property (readonly) BOOL supportMultiChannelVolume;

/// 系统音量
- (void)cmdSetSystemVolume:(UInt8)volume;
- (void)cmdSetSystemVolume:(UInt8)volume Result:(JL_CMD_RESPOND __nullable)result;

/// 媒体音量（需支持多通道）
- (void)cmdSetMediaVolume:(UInt8)volume;
- (void)cmdSetMediaVolume:(UInt8)volume Result:(JL_CMD_RESPOND __nullable)result;

/// 通话音量（需支持多通道）
- (void)cmdSetCallVolume:(UInt8)volume;
- (void)cmdSetCallVolume:(UInt8)volume Result:(JL_CMD_RESPOND __nullable)result;
```

### 4.2.2 读取

当前值从 `JLModel_Device` 读取：

| 字段 | 说明 |
|------|------|
| `currentVol` | 当前系统音量 |
| `mediaVol` | 媒体音量 |
| `callVol` | 通话音量 |
| `maxVol` | 最大音量 |

### 4.2.3 主工程实现

```swift
let volume = BleManager.shared.currentDevice?.mCmdManager.mSystemVolume
if volume?.supportMultiChannelVolume == true {
    volume?.cmdSetMediaVolume(UInt8(value))
} else {
    volume?.cmdSetSystemVolume(UInt8(value))
}
```

[VolumeDetailViewController.swift](../../../../JL_AI_Glasses/Modules/Glasses/Views/GlassesInfo/VolumeDetailViewController.swift) 同时维护“系统/媒体/通话”三路显示，滑动结束后才下发命令，避免高频写。

### 4.2.4 注意事项

- 必须先 `cmdGetSystemInfo(.COMMON)` 获取 `maxVol`，否则滑杆范围不可信。
- 多通道音量依赖 `audioFunc.supportMultiSceneTuning`；不支持时调用媒体/通话接口不会生效。
- 设备可能主动改变音量，监听 `kJL_MANAGER_SYSTEM_INFO` 后刷新 UI。

---

## 4.3 EQ

### 4.3.1 接口

```objc
@property (assign) JL_EQMode eqMode;
@property (assign) JL_EQType eqType;
@property (strong) NSArray *eqArray;
@property (strong) NSArray *eqCustomArray;
@property (strong) NSArray *eqFrequencyArray;
@property (strong) NSArray<JLModel_EQ *> *eqDefaultArray;
@property (weak) id<JL_SystemEQDelegate> delegate;

- (void)cmdSetSystemEQ:(JL_EQMode)eqMode Params:(NSArray *__nullable)params;
- (void)cmdGetSystemEQ:(JLSystemEQResult)result;
```

`JL_SystemEQDelegate` 回调：

| 方法 | 触发 |
|------|------|
| `jlSystemEQ:didChangeMode:` | EQ 模式变化 |
| `jlSystemEQ:didChangeArray:` | EQ 参数变化 |
| `jlSystemEQ:didChangeType:` | EQ 段数类型变化 |
| `jlSystemEQ:didChangeFrequencyArray:` | 频率数组变化 |
| `jlSystemEQ:didChangeDefaultArray:` | 预设值变化 |
| `jlSystemEQDidUpdate:` | 以上任一变化都会额外触发 |

### 4.3.2 主工程实现

```swift
let eq = manager.mSystemEQ
eq?.cmdGet { status, model in
    guard status == .success, let model else { return }
    let mode = model.eqMode
    let values = model.eqArray.compactMap { $0 as? NSNumber }
    let freqs = model.eqFrequencyArray.compactMap { $0 as? NSNumber }
    // 更新滑杆
}

// 切换预设
eq?.cmdSetSystemEQ(.ROCK, params: nil)

// 自定义 EQ
eq?.cmdSetSystemEQ(.CUSTOM, params: customValues)
```

> Swift 侧 `cmdGetSystemEQ:` 可能被导入为 `cmdGet(_:)`；以实际编译提示为准。

### 4.3.3 注意事项

- `eqArray` 只在 `eqMode == .CUSTOM` 时有意义。
- 不同固件的 EQ 段数不同，滑杆数量必须按 `eqArray.count` 动态生成。
- 设备主动切换 EQ 时以 delegate 回调为准，不要只信本地状态。
- 若 `deviceFuncs.isSupportDevEQ == false`，隐藏入口。

---

## 4.4 系统时间

设备录音/录像文件时间戳依赖设备 RTC，连接就绪后应同步一次。

```objc
/// 已弃用，使用完整年月日接口
- (void)cmdSetSystemTime:(NSDate *)date;

/// 推荐
- (void)cmdSetSystemYear:(uint16_t)year
                   Month:(uint8_t)month
                     Day:(uint8_t)day
                    Hour:(uint8_t)hour
                  Minute:(uint8_t)min
                  Second:(uint8_t)sec;
```

主工程：

```swift
let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
manager.mSystemTime.cmdSetSystemYear(
    UInt16(c.year ?? 0),
    month: UInt8(c.month ?? 1),
    day: UInt8(c.day ?? 1),
    hour: UInt8(c.hour ?? 0),
    minute: UInt8(c.minute ?? 0),
    second: UInt8(c.second ?? 0)
)
```

实现位置：[GlassesDeviceInitViewModel.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/GlassesDeviceInitViewModel.swift) 的 `syncDeviceTime(_:)`。

> 时间同步必须在开始录音/录像前完成，否则文件名与相册时间会偏移。

---

## 4.5 播放器控制

### 4.5.1 `JLDevPlayerCtrl`

```objc
- (void)cmdPlayerCtrl:(uint8_t)cmd
               Second:(uint16_t)sec
              Manager:(JL_ManagerM *)manager
               Result:(JL_CMD_RESPOND __nullable)result;
```

`cmd` 取值：

| 值 | 功能 |
|----|------|
| `0x01` | 播放/暂停（PP） |
| `0x02` | 上一曲 |
| `0x03` | 下一曲 |
| `0x04` | 切换播放模式 |
| `0x05` | EQ |
| `0x06` | 快退（需 `sec`） |
| `0x07` | 快进（需 `sec`） |

状态字段：

| 字段 | 说明 |
|------|------|
| `playStatus` | 播放状态 |
| `currentCard` | 当前存储卡 |
| `currentTime` / `tolalTime` | 当前/总时长 |
| `fileName` / `currentClus` | 当前文件名/簇号 |
| `playMode` | 播放模式 |

代理 `JLDevPlayerCtrlDelegate` 提供播放模式、播放状态、文件变化回调。

### 4.5.2 主工程实现

AI 对话的 Function Calling 支持“播放/暂停/上一首/下一首”：

```swift
let player = JLDevPlayerCtrl()
player.cmdPlayerCtrl(0x03, second: 0, manager: manager) { status, _, _ in
    // 下一首
}
```

播放前需要先切到音乐模式：

```swift
manager.cmdFunction(.COMMON, command: 0x01, extend: 0) { status, _, _ in
    // 切换成功后再发播放器命令
}
```

实现位置：[ChatDeviceBridge.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/Pipeline/ChatDeviceBridge.swift) 的 `controlPlayback(action:)`。

> 切模式与播放器命令都需要 3s 级别的超时保护，避免设备无响应时工具调用挂死。

---

## 4.6 恢复出厂 / 重启 / 关机

```objc
/// 恢复出厂设置
- (void)cmdDeviceFactoryResetResult:(JL_CMD_RESPOND __nullable)result;

/// 强制重启
- (void)cmdDeviceRebootResult:(JL_CMD_RESPOND __nullable)result;

/// 强制关机
- (void)cmdDeviceShutdownResult:(JL_CMD_RESPOND __nullable)result;
```

主工程恢复出厂流程（[RestoreFactorySettingsViewController.swift](../../../../JL_AI_Glasses/Modules/Glasses/RestoreFactorySettingsViewController.swift)）：

```mermaid
sequenceDiagram
    participant UI as 恢复出厂页
    participant BM as BleManager
    participant Mgr as JL_ManagerM
    participant DB as DeviceDatabaseManager

    UI->>UI: 二次确认
    UI->>BM: suppressSystemReconnect(uuid)
    UI->>Mgr: cmdDeviceFactoryResetResult
    Mgr-->>UI: 命令结果
    alt 成功
        UI->>BM: 断开设备
        UI->>DB: 删除历史记录
        UI->>UI: 成功页
    else 失败
        UI->>UI: 失败提示
    end
```

注意事项：

1. **先抑制系统回连**，再下发命令/断开，否则设备会被系统重新拉起。
2. 恢复出厂会清空设备数据，必须二次确认。
3. 成功后本地数据库与配对记录一并清理。
4. 设备可能主动重启，命令回调超时不等于失败，需结合断开事件判断。

---

## 4.7 查找设备

```objc
@interface JLFindDeviceOperation : NSObject
@property (assign) uint8_t playWay;   // 0 全部 1 左 2 右 3 全部暂停
@property (assign) uint16_t timeout;  // 0 不限制，默认 60
@property (assign) uint8_t sound;     // 0 关闭 1 播放
@end

- (void)cmdFindDeviceWith:(JLFindDeviceOperation *)operation;
```

设备查找手机：

- 通知 `kJL_MANAGER_FIND_PHONE`：设备请求手机响铃；
- 回调 `findDeviceCheckStatus:`：查询设备当前查找状态；
- `JLFindPhoneModel` 包含 `sound` 与 `timeout`。

主工程当前未接入查找功能，接口保留给后续“查找眼镜/查找手机”页面。

---

## 4.8 灯光

`JL_LightManager` 支持：

| 属性 | 说明 |
|------|------|
| `isSupportLight` | 是否支持 |
| `lightState` | 开关状态 |
| `lightMode` | 灯光模式 |
| `lightRed/Green/Blue` | RGB |
| `lightHue/lightSat/lightLightness` | HSV |
| `lightFlashIndex` / `lightFrequencyIndex` | 闪烁模式/频率 |
| `lightSceneIndex` | 场景模式 |
| `delegate` | `JLLightStatusPtl` |

主工程当前未使用；AI 眼镜如带指示灯，可按下发前先判断 `deviceFuncs.isSupportDevLight`。

---

## 4.9 PC 从机模式

AI 眼镜插入 OTG 后可进入 PC 从机（U 盘）模式，App 只监听并引导用户。

### 4.9.1 能力判断

```swift
guard let model = BleManager.shared.deviceModel,
      model.deviceFuncs.isSupportPCServer else { return }
```

### 4.9.2 状态读取

```swift
// USB 在线状态
manager.cmdGetSystemInfo(.pcServer, selectionBit: UInt32(1 << 2)) { status, _, _ in
    let online = manager.getDeviceModel().pcSlaveUSBOnline
}

// 当前设备模式
manager.cmdGetSystemInfo(.COMMON, selectionBit: UInt32(1 << 6)) { status, _, _ in
    let mode = manager.getDeviceModel().currentFunc
}
```

### 4.9.3 主工程策略

- 设备进入 PC 从机模式后，自动拉起系统文件选择器；
- 每 2s 查询 USB 在线状态，每 6s 查询一次设备模式；
- USB 下线或模式切走时退出相册页；
- 增加短暂防回跳窗口，避免设备状态抖动导致页面反复跳转。

实现位置：[MainViewController.swift](../../../../JL_AI_Glasses/MainViewController.swift)。

> 设备不保证主动推送退出事件，必须保留轮询兜底。

---

## 4.10 相关文档

- 设备能力位：[03 设备信息与能力配置](03-device-info-config.md)
- 状态码：[14 状态码与错误处理](14-status-errors.md)
