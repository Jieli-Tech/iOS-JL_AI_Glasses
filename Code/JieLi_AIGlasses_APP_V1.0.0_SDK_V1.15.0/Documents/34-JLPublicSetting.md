[toc]

## 公共设置管理器使用

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[14-DeviceSettings](14-DeviceSettings.md)

### **概述**

`JLPublicSetting` 提供设备公共功能的设置、读取与通知能力，覆盖屏幕亮度、手电筒、绑定状态、彩屏舱资源、提示音替换、设备 SDK 信息与存储空间管理等。

**主要功能：**
- 屏幕亮度：读取 / 设置（0~100）
- 手电筒：读取 / 开关
- 绑定状态：查询耳机 / 充电仓的绑定与连接信息（彩屏舱）
- 功能使用资源：读取 / 设置屏保、开机动画、墙纸（彩屏舱）
- 替换提示音：发起提示音包替换，接收推送状态
- 设备 SDK 信息：查询项目 / 产品 / 芯片型号与能力
- 存储空间管理：读取在线存储器容量、格式化存储器，并接收格式化完成通知

**核心类型：**

| 类型 | 说明 |
|----|------|
| `JLPublicSetting` | 公共设置管理器，对外唯一入口 |
| `JLPublicSettingProtocol` | 代理回调（设备主动推送的设置/状态变化） |
| `JLPublicBindDeviceModel` | 绑定设备状态信息 |
| `JLPublicSourceInfoModel` | 彩屏舱功能资源信息 |
| `JLPublicTipsVoiceRpInfo` | 替换提示音的参数 |
| `JLPublicSDKInfoModel` | 设备 SDK 信息 |
| `JLPublicStorageInfoModel` | 存储空间信息（句柄、总空间、已用空间） |

> 内部通信由 `ECPublicSetManager` 统一分发，业务层只需持有 `JLPublicSetting` 实例即可，无需直接接触内部分发器。

------

## **快速开始**

### 1. 创建管理器并设置代理

```objc
// 与设备连接后创建（按页面/业务持有）
self.publicSetting = [[JLPublicSetting alloc] init];
self.publicSetting.delegate = self;
```

### 2. 实现代理回调（设备主动推送）

```objc
// 屏幕亮度被设备端修改时推送
- (void)publicSettingScreenLight:(JL_ManagerM *)manager Value:(uint8_t)light {
    // 同步 App 侧亮度 UI
}

// 手电筒被设备端开关时推送
- (void)publicSettingFlashLight:(JL_ManagerM *)manager Value:(BOOL)isOn {
}

// 绑定状态变化推送（彩屏舱）
- (void)publicSettingBindStatus:(JL_ManagerM *)manager Model:(JLPublicBindDeviceModel *)model {
}

// 存储器被格式化后推送最新空间信息（如格式化、恢复出厂设置后）
- (void)publicSettingStorageFormatted:(JL_ManagerM *)manager Model:(JLPublicStorageInfoModel *)model {
    // 刷新存储空间 UI
}
```

------

## **接口参考**

### 屏幕亮度

```objc
// 读取当前亮度
[self.publicSetting cmdScreenLightGet:manager result:^(JL_CMDStatus status, uint8_t value) {
    if (status == JL_CMDStatusSuccess) {
        // value: 0~100
    }
}];

// 设置亮度（0~100）
[self.publicSetting cmdScreenLightSet:manager Value:80 result:^(JL_CMDStatus status, uint8_t value) {
    // 回调返回设置后的实际亮度
}];
```

### 手电筒

```objc
// 读取开关状态
[self.publicSetting cmdFlashLightGet:manager result:^(JL_CMDStatus status, BOOL isOn) {
}];

// 设置开关
[self.publicSetting cmdFlashLightSet:manager Status:YES result:^(JL_CMDStatus status, BOOL isOn) {
}];
```

### 绑定状态（彩屏舱）

```objc
[self.publicSetting cmdDeviceBindStatusGet:manager result:^(JL_CMDStatus status, JLPublicBindDeviceModel *model) {
    if (status == JL_CMDStatusSuccess && model) {
        // model.type: 1 耳机 / 2 充电仓
        // model.edrAddr / model.bleAddr: 经典蓝牙与 BLE 地址
        // model.status: 0 未连接 / 1 已连接 / 2 正在回连 / 0xff 不可连接
        // model.way: 0 BLE / 1 SPP
    }
}];
```

### 功能使用资源（彩屏舱）

读取或设置屏保 / 开机动画 / 墙纸等资源，资源内容以「存储器句柄 + 簇号」定位：

```objc
// 读取当前使用的资源（funcType：0x01 屏幕保护程序 / 0x02 开机动画 / 0x03 墙纸）
[self.publicSetting cmdDeviceFuncUsedSourceGet:manager Type:0x03 result:^(JL_CMDStatus status, JLPublicSourceInfoModel *model) {
    // model: 文件句柄、簇号、CRC、路径
}];

// 设置资源（句柄 + 簇号定位目标文件，CRC 与路径设为空值）
JLPublicSourceInfoModel *info = [[JLPublicSourceInfoModel alloc] init];
info.type       = 0x03;     // 0x01 屏幕保护程序 / 0x02 开机动画 / 0x03 墙纸
info.fileHandle = handle;   // 来自 JLModelCardInfo
info.cluster    = cluster;  // 目标文件簇号
[self.publicSetting cmdDeviceFuncUseSourceSet:manager Info:info result:^(JL_CMDStatus status, JLPublicSourceInfoModel *model) {
}];
```

### 替换提示音

```objc
// 组装提示音包参数
JLPublicTipsVoiceRpInfo *info = [[JLPublicTipsVoiceRpInfo alloc] init];
info.devHandle = handle;      // 目标存储器句柄（来自 JLModelCardInfo）
info.fileName  = @"tone.cfg";
info.sendData  = toneData;    // 提示音包文件内容

[self.publicSetting cmdDeviceReplaceTipsVoiceStart:manager Info:info result:^(JL_CMDStatus status, uint8_t op) {
    // op: 0x01 开始推送 / 0x00 结束
}];

// 推送过程中的状态与错误通过代理回调：
- (void)publicSettingReplaceTipsVoiceStatus:(JL_ManagerM *)manager Model:(uint8_t)model Reason:(NSError *)err {
    // model 为 0x00 结束时可通过 err 获取错误原因
}
```

### 设备 SDK 信息

```objc
[self.publicSetting cmdDeviceGetDeviceSDKInfo:manager result:^(JL_CMDStatus status, JLPublicSDKInfoModel *model) {
    if (status == JL_CMDStatusSuccess && model) {
        // model.projectId / productId / chipId: 项目、产品、芯片型号
        // model.isSupportGif: 是否支持 GIF 资源
    }
}];
```

### 存储空间管理

```objc
// 1. 读取在线存储器的空间信息（句柄从 JLModelCardInfo 获取）
[self.publicSetting cmdStorageInfoGet:manager Handle:cardInfo.flashHandle result:^(JL_CMDStatus status, JLPublicStorageInfoModel *model) {
    if (status == JL_CMDStatusSuccess && model) {
        uint64_t totalBytes = model.total;   // 总空间
        uint64_t usedBytes  = model.used;    // 已用空间
    }
}];

// 2. 格式化存储器（破坏性操作，务必先向用户确认）
[self.publicSetting cmdStorageFormat:manager result:^(JL_CMDStatus status) {
    if (status == JL_CMDStatusSuccess) {
        // 命令已受理；格式化完成后设备会推送
        // publicSettingStorageFormatted:Model: 返回格式化后的最新空间信息
    }
}];
```

------

## **代理回调汇总**

| 回调 | 触发时机 |
|------|---------|
| `publicSettingScreenLight:Value:` | 设备端修改屏幕亮度 |
| `publicSettingFlashLight:Value:` | 设备端开关手电筒 |
| `publicSettingBindStatus:Model:` | 绑定/连接状态变化（彩屏舱） |
| `publicSettingFuncSource:Model:` | 功能使用资源变化（彩屏舱） |
| `publicSettingReplaceTipsVoiceStatus:Model:Reason:` | 提示音替换推送开始/结束 |
| `publicSettingDeviceSDKMessage:Mode:` | SDK 信息查询结果 |
| `publicSettingStorageFormatted:Model:` | 存储器被格式化（如恢复出厂设置后） |

------

## **注意事项**

1. **实例持有**：`JLPublicSetting` 初始化后会注册到内部分发器接收推送，请按业务长期持有实例，避免反复创建。
2. **代理为弱持有语义**（`assign`）：`delegate` 须持有有效对象，页面释放前置空，避免野指针。
3. **命令超时**：所有查询/设置命令默认 3 秒超时，超时回调 `JL_CMDStatusNoResponse`，可提示用户重试。
4. **格式化为破坏性操作**：调用 `cmdStorageFormat` 前必须向用户二次确认；格式化结果以 `publicSettingStorageFormatted:Model:` 推送为准，收到推送后刷新空间 UI 并清理本地依赖该存储器的缓存（如已下载文件列表）。
5. **存储器句柄**：涉及句柄的接口（存储空间、功能资源、提示音替换）均从 `JLModelCardInfo` 的 `flashHandle` 获取，注意句柄随存储器在线状态变化，使用前重新获取。
6. **恢复出厂联动**：设备恢复出厂设置后同样会触发存储格式化推送，App 侧可借此刷新界面与本地数据。
