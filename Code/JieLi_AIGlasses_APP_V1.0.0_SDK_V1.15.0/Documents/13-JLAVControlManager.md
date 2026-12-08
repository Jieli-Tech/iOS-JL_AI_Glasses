[toc]

## 音视频控制管理器使用

> 所属层：业务流程层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[32-FileAndStorage](32-FileAndStorage.md)、[30-ConnectionReference](30-ConnectionReference.md)

### **概述**

`JLAVControlManager` 提供拍照、录像、录音三大功能的统一控制接口，并支持拍照/录像后通过簇号大文件回读。

**主要功能：**
- 拍照（SDK 主动 / 设备主动 / 资源信息通知）
- 录像（配置读写 / 开始暂停停止 / 状态同步与通知）
- 录音（配置读写 / 开始停止 / 状态同步与通知）
- 大文件回读（资源信息 → 簇号读取 → 文件数据）

**核心类：**

| 类 | 说明 |
|----|------|
| `JLAVControlManager` | 音视频控制管理器，对外唯一入口 |
| `JLAVControlProtocol` | 回调协议（资源信息、状态变化、文件读回进度） |
| `JLAVCaptureModel` | 资源信息模型（文件路径、簇号、存储句柄等） |
| `JLAVVideoRecordConfig` | 录像配置（最短/最长时长、方向、位置） |
| `JLAVAudioRecordConfig` | 录音配置（最短/最长时长） |
| `JLAVRecordStatus` | 录像/录音状态（状态、已录制时长） |

------

## **快速开始**

### 1. 初始化

```objc
// 在设备连接后获取管理器
// 推荐使用共享实例：同一设备管理器返回同一对象，避免多页面重复处理设备通知
JLAVControlManager *av = [JLAVControlManager sharedManagerWithManager:manager];
[av addDelegate:self];
```

> 单页面场景也可使用 `initWithManager:` + `delegate` 的旧写法。
> 多页面共享同一设备时，统一使用 `sharedManagerWithManager:` + `addDelegate:` / `removeDelegate:`，
> 所有订阅者都会收到回调；订阅者释放后自动移除，无需手动清理。

### 2. 实现回调

```objc
// JLAVControlProtocol
- (void)avControlManager:(JLAVControlManager *)mgr didReceiveResourceInfo:(JLAVCaptureModel *)model {
    // 收到拍照/录像后的资源信息
    // 可通过 readFileWithResourceInfo: 读回文件
    [mgr readFileWithResourceInfo:model result:^(JL_FileContentResult r, uint32_t size, NSData *data, float p) {
        // 文件读回进度
    }];
}

- (void)avControlManager:(JLAVControlManager *)mgr didReceiveCaptureRequestFromDevice:(uint8_t)opSN sessionId:(uint8_t)sessionId {
    // 设备主动请求拍照
    [mgr replyCaptureResponseWithOpSN:opSN result:0x00]; // 接受请求
}

- (void)avControlManager:(JLAVControlManager *)mgr videoRecordStatusChanged:(JLAVRecordStatus *)status {
    // 录像状态变化
}

- (void)avControlManager:(JLAVControlManager *)mgr audioRecordStatusChanged:(JLAVRecordStatus *)status {
    // 录音状态变化
}
```

------

## **接口参考**

### JLAVControlManager

#### 订阅管理

```objc
/// 获取与设备管理器绑定的共享实例
+ (instancetype)sharedManagerWithManager:(JL_ManagerM *)manager;

/// 添加/移除订阅者（可多个，弱引用）
- (void)addDelegate:(id<JLAVControlProtocol>)delegate;
- (void)removeDelegate:(id<JLAVControlProtocol>)delegate;
```

> 多页面同时使用音视频能力时，共享实例内部的设备通知只处理一次，
> 再分发给全部订阅者；设备主动请求停止录制时只回一次结果码，
> 拍照请求的回复也只允许首个调用生效，避免重复回包。

#### 拍照

```objc
/// SDK 主动触发拍照
/// @param sessionId    会话 ID（0~255），关联后续资源通知
/// @param deviceNumber 摄像头编号（nil 不指定）
/// @param callBack     命令发送结果
- (void)capturePhotoWithSessionId:(uint8_t)sessionId
                     deviceNumber:(nullable NSNumber *)deviceNumber
                         callBack:(JL_CMD_RESPOND)callBack;

/// 回复设备主动拍照请求
/// @param opSN   设备请求的命令序列号
/// @param result 结果码
- (void)replyCaptureResponseWithOpSN:(uint8_t)opSN result:(uint8_t)result;
```

#### 录像

```objc
// 配置
- (void)getVideoRecordConfigWithCallBack:(JL_CMD_RESPOND)callBack;
- (void)setVideoRecordConfig:(JLAVVideoRecordConfig *)config callBack:(JL_CMD_RESPOND)callBack;

// 控制
- (void)startVideoRecordWithSessionId:(uint8_t)sessionId deviceNumber:(nullable NSNumber *)deviceNumber callBack:(JL_CMD_RESPOND)callBack;
- (void)stopVideoRecordWithSessionId:(uint8_t)sessionId reason:(JLAVRecordStopReason)reason callBack:(JL_CMD_RESPOND)callBack;
- (void)pauseVideoRecordWithSessionId:(uint8_t)sessionId callBack:(JL_CMD_RESPOND)callBack;

// 状态同步（SDK 主动查询设备当前录像状态）
- (void)syncVideoRecordStatusWithCallBack:(JLAVSyncStatusBlock)callBack;
```

#### 录音

```objc
// 配置
- (void)getAudioRecordConfigWithCallBack:(JL_CMD_RESPOND)callBack;
- (void)setAudioRecordConfig:(JLAVAudioRecordConfig *)config callBack:(JL_CMD_RESPOND)callBack;

// 控制
- (void)startAudioRecordWithSessionId:(uint8_t)sessionId deviceNumber:(nullable NSNumber *)deviceNumber callBack:(JL_CMD_RESPOND)callBack;
- (void)stopAudioRecordWithSessionId:(uint8_t)sessionId reason:(JLAVRecordStopReason)reason callBack:(JL_CMD_RESPOND)callBack;

// 状态同步（SDK 主动查询设备当前录音状态）
- (void)syncAudioRecordStatusWithCallBack:(JLAVSyncStatusBlock)callBack;
```

#### 大文件传输

```objc
/// 根据资源信息读回设备文件
/// 应在 didReceiveResourceInfo: 之后调用
- (void)readFileWithResourceInfo:(JLAVCaptureModel *)model result:(JL_FILE_CONTENT_BK)result;

/// 取消当前读取
- (void)cancelFileRead;
```

------

## **数据模型**

### JLAVCaptureModel

拍照或录像完成后设备推送的资源信息：

| 属性 | 类型 | 说明 |
|------|------|------|
| `operation` | `uint8_t` | 触发操作码 |
| `sessionId` | `uint8_t` | 会话ID |
| `fileType` | `uint8_t` | 文件类型 |
| `storageHandler` | `uint32_t` | 存储句柄 |
| `cluster` | `uint32_t` | 簇号（用于大文件回读） |
| `fileSize` | `uint32_t` | 文件大小（字节） |
| `crc` | `uint16_t` | CRC 校验码 |
| `filePath` | `NSString *` | 文件路径 |

### JLAVVideoRecordConfig

录像配置：

| 属性 | 类型 | 说明 |
|------|------|------|
| `minDuration` | `uint32_t` | 最短录制时长（秒），低于此值不生成录像文件 |
| `maxDuration` | `uint32_t` | 最长录制时长（秒），0 表示不限制 |
| `orientation` | `JLAVVideoOrientation` | 视频方向：横向 / 纵向 |
| `locationEnabled` | `BOOL` | 是否记录位置信息 |

**相关枚举：**

```objc
typedef NS_ENUM(UInt8, JLAVVideoOrientation) {
    JLAVVideoOrientationLandscape = 1, // 横向
    JLAVVideoOrientationPortrait  = 2, // 纵向
};
```

### JLAVAudioRecordConfig

录音配置：

| 属性 | 类型 | 说明 |
|------|------|------|
| `minDuration` | `uint32_t` | 最短录制时长（秒），低于此值不生成文件 |
| `maxDuration` | `uint32_t` | 最长录制时长（秒），0 表示不限制 |

### JLAVRecordStatus

录像/录音状态通知：

| 属性 | 类型 | 说明 |
|------|------|------|
| `sessionId` | `uint8_t` | 会话ID |
| `state` | `JLAVRecordStatusState` | 状态：停止 / 录制中 / 暂停 |
| `duration` | `uint32_t` | 已录制时长（秒） |

**状态枚举：**

```objc
typedef NS_ENUM(UInt8, JLAVRecordStatusState) {
    JLAVRecordStatusStateStopped   = 0, // 停止
    JLAVRecordStatusStateRecording = 1, // 录制中
    JLAVRecordStatusStatePaused    = 2, // 暂停（仅录像）
};
```

**停止原因：**

```objc
typedef NS_ENUM(UInt8, JLAVRecordStopReason) {
    JLAVRecordStopReasonManual     = 0, // 主动停止
    JLAVRecordStopReasonTimeout    = 1, // 超时停止
    JLAVRecordStopReasonStorageOff = 2, // 存储器下线
    JLAVRecordStopReasonIOError    = 3, // IO异常
};
```

**状态同步回调：**

```objc
/// 同步录像/录音状态回调
/// @param status       命令状态
/// @param recordStatus 设备当前录像/录音状态，解析失败为 nil
typedef void(^JLAVSyncStatusBlock)(JL_CMDStatus status, JLAVRecordStatus *_Nullable recordStatus);
```

------

## **典型集成流程**

### 拍照 + 回读文件

```mermaid
sequenceDiagram
    participant App
    participant JLAVControlManager
    participant Device

    App->>JLAVControlManager: capturePhotoWithSessionId:deviceNumber:callBack:
    JLAVControlManager->>Device: 拍照指令
    Device-->>JLAVControlManager: 拍照结果
    Device->>JLAVControlManager: 资源信息推送
    JLAVControlManager-->>App: didReceiveResourceInfo:
    App->>JLAVControlManager: readFileWithResourceInfo:result:
    JLAVControlManager->>Device: 簇号读取文件
    Device-->>JLAVControlManager: 文件分块数据
    JLAVControlManager-->>App: fileReadWithResourceInfo:（进度）
    JLAVControlManager-->>App: fileReadWithResourceInfo:（完成）
```

### 录像

```mermaid
sequenceDiagram
    participant App
    participant JLAVControlManager
    participant Device

    App->>JLAVControlManager: startVideoRecordWithSessionId:
    JLAVControlManager->>Device: 开始录像
    Device-->>JLAVControlManager: 录像状态（录制中）
    JLAVControlManager-->>App: videoRecordStatusChanged:

    loop 录制中
        Device->>JLAVControlManager: 时长更新
        JLAVControlManager-->>App: videoRecordStatusChanged:
    end

    App->>JLAVControlManager: stopVideoRecordWithSessionId:
    JLAVControlManager->>Device: 停止录像
    Device-->>JLAVControlManager: 录像状态（停止）
    JLAVControlManager-->>App: videoRecordStatusChanged:
```

### 录音

```objc
// 示例：设置录音配置并开始录制
JLAVAudioRecordConfig *cfg = [[JLAVAudioRecordConfig alloc] init];
cfg.minDuration = 1;   // 最短 1 秒
cfg.maxDuration = 60;  // 最长 60 秒 (0 不限制)
[av setAudioRecordConfig:cfg callBack:^(JL_CMDStatus s, uint8_t sn, NSData *d) {
    if (s == JL_CMDStatusSuccess) {
        [av startAudioRecordWithSessionId:1 deviceNumber:nil callBack:^(JL_CMDStatus s, uint8_t sn, NSData *d) {}];
    }
}];

// 停止录音
[av stopAudioRecordWithSessionId:1 reason:JLAVRecordStopReasonManual callBack:nil];
```

### 同步录像/录音状态

适用场景：App 与设备连接后（或从后台恢复时），主动查询设备当前是否正在录像/录音，避免依赖被动通知。

```objc
[av syncVideoRecordStatusWithCallBack:^(JL_CMDStatus status, JLAVRecordStatus *recordStatus) {
    if (status == JL_CMDStatusSuccess && recordStatus) {
        // recordStatus.state / recordStatus.duration
    }
}];

[av syncAudioRecordStatusWithCallBack:^(JL_CMDStatus status, JLAVRecordStatus *recordStatus) {
    if (status == JL_CMDStatusSuccess && recordStatus) {
        // recordStatus.state / recordStatus.duration
    }
}];
```
