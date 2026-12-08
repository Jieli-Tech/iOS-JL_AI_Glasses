# 12 OTA 升级

> 所属层：业务流程层 ｜ 相关文档：[02 扫描、连接与认证](02-connection.md)、[14 状态码与错误处理](14-status-errors.md)

**当前工程状态**：`OTAUpgradeViewController` / `OTAUpgradeViewModel` 是本地模拟流程（固定版本号、定时器推进度），**尚未接入 `JL_OTALib` 真实升级**。本文给出接入所需的接口与流程，供后续替换模拟实现。

---

## 12.1 核心类

| 类 | 作用 |
|----|------|
| `JL_OTAManager` | OTA 升级入口：设备信息、升级数据、回连、取消、重启 |
| `JL_OTAManagerDelegate` | 发送数据、设备信息、升级结果、取消 |
| `JLOTAFile` | 升级文件读取/校验 |
| `JLOtaReConnectOption` | 单备份回连参数 |
| `JLOtaCustom` | 自定义命令 |

获取实例：

```objc
JL_OTAManager *ota = [JL_OTAManager getOTAManager];
ota.delegate = self;
```

---

## 12.2 前置条件（必须）

### 12.2.1 先执行 `cmdTargetFeature`

```objc
ota.mBLE_UUID = entity.mUUID;
ota.mBLE_NAME = entity.mItem;
[ota cmdTargetFeature];
```

等待 `otaFeatureResult:` 回调后再开始升级。

原因：

1. 获取设备备份类型（单备份/双备份）；
2. 获取设备版本；
3. 获取资源升级能力；
4. 让设备进入可升级状态。

### 12.2.2 连接状态通知

外部蓝牙管理模式下：

```objc
// BLE 连接成功、认证完成后
[ota noteEntityConnected];

// BLE 断开
[ota noteEntityDisconnected];
```

### 12.2.3 数据接收

外部管理模式下，设备返回的 OTA 数据需要交给 SDK：

```objc
[ota cmdOtaDataReceive:data];
```

内部管理（`JL_BLEMultiple`）模式下由 SDK 自动处理。

---

## 12.3 关键属性

| 属性 | 说明 |
|------|------|
| `mBLE_UUID` / `mBLE_NAME` | 设备标识 |
| `bleAddr` | BLE 地址 |
| `version` | 设备版本号 |
| `versionFirmware` | 固件版本字符串 |
| `otaStatus` | 正常/强制升级 |
| `otaHeadset` | 耳机单备份强制升级 |
| `otaPartition` | 单备份/双备份 |
| `otaSourceMode` | 资源升级模式 |
| `otaReconnectType` | 回连方式（UUID/MAC） |
| `otaTransportType` | BLE/SPP/HID 通道 |
| `bootloaderType` | 是否需要 BootLoader |
| `isSupportReuseSpaceOTA` | 是否支持复用空间 |
| `isSupportExpand` | 是否支持扩展 |
| `otaLength` | 设备通知的升级包大小（只读） |
| `otaSent` | 已发送大小（只读） |

---

## 12.4 升级接口

```objc
/// 基础升级（双备份/普通场景）
- (void)cmdOTAData:(NSData *)data Result:(JL_OTA_RT __nullable)result;

/// 单备份：回连成功后继续
- (void)cmdOtaDataIIResult:(JL_OTA_RT __nullable)result;

/// 单备份：内部完成回连（不依赖 delegate 回调）
- (void)cmdUpgrade:(NSData *)data
            Option:(JLOtaReConnectOption *_Nullable)option
            Result:(JL_OTA_RT _Nonnull)result;

/// 取消
- (void)cmdOTACancelResult:(JL_OTA_RESULT __nullable)result;

/// 重启
- (void)cmdRebootDevice;
- (void)cmdRebootForceDevice;

/// 重置
- (void)resetOTAManager;
```

`JL_OTA_RT`：

```objc
typedef void (^JL_OTA_RT)(JL_OTAResult result, float progress);
```

---

## 12.5 升级结果

| 结果 | 含义 | 处理 |
|------|------|------|
| `Success` | 成功 | 清理会话、回到设备页 |
| `Fail` | 失败 | 提示，可重试 |
| `DataIsNull` | 升级数据为空 | 检查文件 |
| `CommandFail` | 指令失败 | 重试/升级 SDK |
| `SeekFail` | 偏移查找失败 | 检查文件格式 |
| `InfoFail` | 固件信息错误 | 检查文件与设备匹配 |
| `LowPower` | 电压低 | 提示充电 |
| `EnterFail` | 未进入 OTA | 重新连接/重试 |
| `Upgrading` | 升级中 | 更新进度 |
| `Reconnect` | 需要重连（UUID） | 断开并按 UUID 回连 |
| `ReconnectWithMacAddr` | 需要重连（MAC） | 按 MAC 回连 |
| `Reboot` | 需要重启 | 等待设备重启 |
| `Preparing` / `Prepared` | 准备中/完成 | 展示进度 |
| `StatusIsUpdating` | 设备已在升级 | 等待或取消 |
| `FailSameVersion` | 版本相同 | 提示无需升级 |
| `FailTWSDisconnect` | TWS 未连接 | 先连接另一只 |
| `FailNotInBin` | 未在充电仓 | 提示放入充电仓 |
| `Cancel` | 已取消 | 清理 |
| `FailVerification` / `FailKey` / `FailErrorFile` | 校验/密钥/文件错误 | 更换升级包 |

完整枚举见 `JL_BLEKit/JL_OTALib/JL_OTAManager/JL_OTAManager.h`。

---

## 12.6 单备份回连

单备份升级需要设备重启并回连后继续。

```mermaid
stateDiagram-v2
    [*] --> QueryFeature
    QueryFeature --> Upgrading: cmdTargetFeature 完成
    Upgrading --> Reconnect: 收到 Reconnect
    Reconnect --> Relinking: 按 UUID/MAC 回连
    Relinking --> Continue: cmdOtaIsRelinking == true
    Continue --> Upgrading: cmdOtaDataIIResult
    Upgrading --> Success
    Upgrading --> Failed
```

关键判断：

```objc
if ([ota cmdOtaIsRelinking]) {
    [ota cmdOtaDataIIResult:^(JL_OTAResult result, float progress) {
        // 继续升级
    }];
}
```

回连方式：

| 方式 | 适用 |
|------|------|
| `JL_OTAReconnectTypeUUID` | iOS 默认，系统记住外设 |
| `JL_OTAReconnectTypeMACAddr` | 设备广播地址稳定，或 UUID 变化 |

主工程可在 `JL_OTALib` 升级前设置 `ota.otaReconnectType`。

---

## 12.7 接入方案（适配本工程）

本工程使用外部蓝牙管理，推荐：

```mermaid
sequenceDiagram
    participant UI as OTA 页面
    participant OTA as JL_OTAManager
    participant BM as BleManager
    participant Dev as 设备

    UI->>BM: 确认设备就绪
    UI->>OTA: getOTAManager()
    UI->>OTA: mBLE_UUID/mBLE_NAME
    UI->>OTA: noteEntityConnected
    UI->>OTA: cmdTargetFeature
    OTA-->>UI: otaFeatureResult
    UI->>UI: 校验版本/备份类型/电量
    UI->>OTA: cmdOTAData(fileData)
    loop 升级中
        OTA-->>UI: otaUpgradeResult(result, progress)
        Dev-->>BM: OTA 数据
        BM->>OTA: cmdOtaDataReceive(data)
        OTA-->>BM: otaDataSend(data)
        BM->>Dev: 写入
    end
    alt Success
        UI->>UI: 成功页
    else Reconnect
        BM->>Dev: 断开并按策略回连
        BM->>OTA: noteEntityConnected
        UI->>OTA: cmdOtaDataIIResult
    else Fail
        UI->>UI: 失败页
    end
```

### 12.7.1 待改动点

| 文件 | 现状 | 接入后 |
|------|------|--------|
| `OTAUpgradeViewModel` | 定时器模拟 | 版本检查 + 文件下载 + `JL_OTAManager` |
| `OTAUpgradeViewController` | 视觉状态齐全 | 绑定真实 result/progress |
| `BleManager` | 无 OTA 分支 | 提供 `otaDataSend` 写入与 `cmdOtaDataReceive` 分发 |
| 版本接口 | 固定字符串 | 从 `JLModel_Device.versionFirmware` 读取 |

### 12.7.2 与 `JL_BLEMultiple` 的关系

如果改用内部蓝牙管理，可直接：

```objc
[bleMultiple otaFuncWithEntityM:entity
                   withFilePath:otaFilePath
                         Result:^(JL_OTAResult result, float progress) {
    // 升级回调
}];
[bleMultiple setOtaReconnectBleAddr:addr];
```

本工程当前不使用内部管理，因此以 `JL_OTAManager` 为准。

---

## 12.8 升级前检查清单

1. 设备已认证、设备信息已就绪；
2. `cmdTargetFeature` 已回调；
3. 电量充足（建议 > 50%）；
4. 升级文件与设备型号/固件匹配；
5. TWS 设备两只都在线（如适用）；
6. App 在前台，避免后台挂起；
7. 记录当前 `versionFirmware`，升级后校验。

---

## 12.9 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 升级无进度 | 未执行 `cmdTargetFeature` | 先查询设备信息 |
| 一直 `Reconnect` | 回连方式不匹配 | 切换 UUID/MAC |
| 升级中断 | App 后台/蓝牙断开 | 保持前台，处理回连 |
| `FailSameVersion` | 升级包版本不高于设备 | 更换升级包 |
| 升级后无法连接 | 设备重启中 | 等待广播后重新连接 |
| 多设备升级串台 | `JL_OTAManager` 单例状态未重置 | 每次升级前 `resetOTAManager` |

---

## 12.10 相关文档

- 连接与回连：[02 扫描、连接与认证](02-connection.md)
- 错误码：[14 状态码与错误处理](14-status-errors.md)
