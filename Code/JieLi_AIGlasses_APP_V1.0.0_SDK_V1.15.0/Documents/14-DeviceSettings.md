# 设备设置与控制

> 所属层：业务流程层 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md)、[JLPublicSetting](34-JLPublicSetting.md) ｜ 相关文档：[33-音频与录音](33-AudioAndRecord.md)、[JLDeviceConfig](31-JLDeviceConfig.md)

本篇按场景串起设备端「设置与控制」类操作：灯光、播放器、充电仓、闹钟、查找设备、通话与设备日志。公共设置（亮度/手电筒/存储/提示音等）见 [JLPublicSetting](34-JLPublicSetting.md)。

## 场景一：灯光控制（JL_LightManager）

适用于带氛围灯/指示灯的设备，从 `manager.mLightManager` 获取：

```objc
JL_LightManager *light = manager.mLightManager;
light.delegate = self;   // jlLightStatus: 灯光状态推送

if (!light.isSupportLight) { return; }   // 能力判断

// 灯光状态由属性描述，赋值后下发（状态/模式/RGB/闪烁模式与频率/场景/HSL）
light.lightState = JL_LightStateOn;
light.lightMode  = JL_LightModeRGB;
light.lightRed   = 255;
light.lightGreen = 0;
light.lightBlue  = 0;
// 闪烁模式 lightFlashIndex / 频率 lightFrequencyIndex / 场景 lightSceneIndex
// HSL 模式：lightHue / lightSat / lightLightness
```

## 场景二：设备播放器控制（JLDevPlayerCtrl）

`JL_MusicControlManager` 已废弃，统一使用 `JLDevPlayerCtrl`：

```objc
JLDevPlayerCtrl *player = ...;   // 关联设备会话创建
player.delegate = self;

// 状态由 SDK 维护：playStatus / currentCard / currentTime / tolalTime / fileName / currentClus
// 播放/暂停/上下曲/快进快退/播放模式等控制接口见头文件
```

代理回调：

| 回调 | 内容 |
|---|---|
| `jlDevPlayerCtrl:playMode:` | 播放模式变化 |
| `jlDevPlayerCtrl:playStatus:currentCard:currentTime:tolalTime:` | 播放状态/进度 |
| `jlDevPlayerCtrl:fileName:currentClus:` | 当前播放文件名与簇号（可用于文件定位/歌词联动） |

`currentCard` 指示当前音源（USB / SD_0 / SD_1 / FLASH / LineIn / FLASH2）。

## 场景三：充电仓（JL_BinChargeManager / JL_ChargingBin）

充电仓电量、开关盖、仓与耳机充电状态等：

```objc
JL_BinChargeManager *bin = manager.mChargingBinManager;
// 电量与状态亦可在 JL_EntityM 上读取：mPower_C / isCharging_C / mTWS_Cap 等
```

## 场景四：闹钟（JL_AlarmClockManager）

设备闹钟的增删改查，模型为 `JLModel_AlarmSetting`：

```objc
JL_AlarmClockManager *alarm = manager.mAlarmClockManager;
// 查询/新增/修改/删除闹钟，操作 JLModel_AlarmSetting 数组
```

## 场景五：查找设备（JL_FindDeviceManager）

让设备发出响声/闪光便于定位：

```objc
JL_FindDeviceManager *find = manager.mFindDeviceManager;
// 开启/关闭查找（左右耳/仓分别控制）
```

## 场景六：通话（JL_CallManager）

来电接听/挂起/拒接等通话控制：

```objc
JL_CallManager *call = manager.mCallManager;
// 接听 / 挂断 / 拒接等操作，配合通话状态推送
```

## 场景七：设备日志（JL_DeviceLogs）

拉取设备端运行日志用于问题定位：

```objc
JL_DeviceLogs *logs = manager.mDeviceLogs;
// 发起日志拉取，按进度回调写入本地文件
```

## 通用注意事项

1. **能力位先行**：以上功能均先查 `JLDeviceConfig` / 模型上的能力属性（如 `isSupportLight`），不支持则隐藏入口。
2. **状态以推送为准**：设备端状态可能被按键等其他途径改变，UI 监听代理推送刷新，不要只依赖本地缓存。
3. **单设备会话**：所有 Manager 均绑定所在 `JL_ManagerM`，多设备时注意从正确的会话取用。
