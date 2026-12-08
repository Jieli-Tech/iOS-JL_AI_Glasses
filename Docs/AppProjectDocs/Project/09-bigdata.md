# 09 大数据通道

> 所属层：模块参考 ｜ 相关文档：[05 AI 对话与音频链路](05-ai-chat.md)、[03 设备信息与能力配置](03-device-info-config.md)

大数据通道用于 App 与设备之间传输**超过普通命令长度**的数据：AI 文本、TTS 音频、设备描述、平台认证信息、4G 模块升级数据等。

---

## 9.1 入口

```objc
JL_BigDataManager *bigData = manager.mBigDataManager;

/// 监听设备 → App
- (void)cmdBigDataMonitor:(JL_BIGDATA_RT)result;

/// 发送 App → 设备
- (void)cmdInputBigData:(JL_BigData *)data;
```

`JL_BigDataManager` 继承自 `JL_FunctionBaseManager`，随 `JL_ManagerM` 创建，无需手动初始化。

---

## 9.2 数据模型

```objc
@interface JL_BigData : NSObject
@property (assign) JL_BigDataStatus mResult;
@property (assign) NSInteger mIndex;
@property (assign) uint8_t mType;
@property (assign) uint8_t mVersion;
@property (strong) NSData *mData;
@property (strong, nullable) JL_BigDataDeviceDesc *deviceDesc;
@property (copy, nullable) void (^sendCompletion)(JL_BigDataStatus status);
@end
```

`mType` 取值：

| 值 | 类型 | 用途 |
|----|------|------|
| 0 | 原始数据 | 通用 |
| 1 | 阿里云数据 | 云服务 |
| 2 | RTC 数据 | 实时通话 |
| 3 | AI 云数据 | AI 文本（ASR/应答/错误） |
| 4 | TTS 语音合成 | AI 播报音频 |
| 5 | 平台接口认证信息 | 第三方平台 |
| 6 | eSIM 卡数据 | 4G 设备 |
| 7 | 4G 模块升级数据 | 固件 |
| 8 | 提示音文件数据 | 资源替换 |
| 9 | 设备描述信息 | 产品信息 |

---

## 9.3 状态

```objc
typedef NS_ENUM(UInt8, JL_BigDataStatus) {
    JL_BigDataStatusSendSuccess = 0,
    JL_BigDataStatusSendFailCRC = 1,
    JL_BigDataStatusSendFailSEQ = 2,
    JL_BigDataStatusSendFailFormat = 3,
    JL_BigDataStatusSendFailWay = 4,
    JL_BigDataStatusSendFailOutOfRange = 5,
    JL_BigDataStatusSendFailWrite = 6,
    JL_BigDataStatusSendFailMissingParameter = 7,
    JL_BigDataStatusSendFailCmd = 8,
    JL_BigDataStatusSendFailTimeout = 9,
    JL_BigDataStatusGet = 10,
    JL_BigDataStatusCancelByUser = 11,
    JL_BigDataStatusCancelByDevice = 12,
    JL_BigDataStatusSendFailUnknown = 0xff,
};
```

| 状态 | 处理建议 |
|------|----------|
| `SendSuccess` | 继续下一条 |
| `SendFailCRC` / `SendFailSEQ` | 重发整包 |
| `SendFailFormat` / `SendFailWay` | 参数/类型错误，修正后重试 |
| `SendFailOutOfRange` | 单包过大，分包 |
| `SendFailWrite` | 设备写入失败，稍后重试 |
| `SendFailMissingParameter` | 缺少配置，检查 `mType` / `mVersion` |
| `SendFailCmd` | 命令错误，升级固件或修正调用 |
| `SendFailTimeout` | 超时，重试 |
| `Get` | 收到设备数据 |
| `CancelByUser` / `CancelByDevice` | 终止本次传输 |

---

## 9.4 发送

### 9.4.1 基础发送

```swift
let data = JL_BigData()
data.mType = 3
data.mVersion = 1
data.mData = payload
data.sendCompletion = { status in
    // 本次发送完成
}
manager.mBigDataManager.cmdInputBigData(data)
```

### 9.4.2 发送 AI 文本

```swift
let payload = JLBDTAIPayload.packAITextType(.answer,
                                            supplier: .jieli,
                                            text: answer)
let data = JL_BigData()
data.mType = 3
data.mData = payload
manager.mBigDataManager.cmdInputBigData(data)
```

文本类型：

| 类型 | 含义 |
|------|------|
| `JLBDTTextTypeAsr` | 语音识别文本 |
| `JLBDTTextTypeAnswer` | AI 应答文本 |
| `JLBDTTextTypeError` | 错误提示 |

供应商：

| 类型 | 含义 |
|------|------|
| `JLBDTSupplierJieli` | 杰理 |
| `JLBDTSupplierXunFei` | 科大讯飞 |
| `JLBDTSupplierDoubao` | 豆包 |

### 9.4.3 发送 TTS 音频

```swift
let payload = JLBDTAIPayload.packTTSAudio(opusData)
let data = JL_BigData()
data.mType = 4
data.mData = payload
data.sendCompletion = { status in
    // 发送完成
}
manager.mBigDataManager.cmdInputBigData(data)
```

> TTS 音频必须是设备可解码的 OPUS 格式。使用 `JLOpusEncoder(format: .defaultJL())` 编码。

### 9.4.4 分包与节奏

- 单包长度受设备缓存限制，超限会返回 `OutOfRange`；
- 连续发送时应逐包等待 `sendCompletion`，不要并发灌入；
- 主工程 `ChatTTSSink` 按 5/10 包攒片后串行下发并等待确认；
- 发送期间用 `JLAIChatManager.notifyTransferAction(.transferData, start/end)` 包裹。

---

## 9.5 接收

```swift
manager.mBigDataManager.cmdBigDataMonitor { data in
    switch data.mResult {
    case .get:
        // data.mType / data.mData / data.deviceDesc
    default:
        break
    }
}
```

注意：

1. **监听必须放在长期存活的对象中**（单例/设备节点），避免页面销毁后丢数据；
2. 回调线程不是主线程，UI 操作需切主线程；
3. `mType == 9` 时解析 `deviceDesc`；
4. 设备主动取消时清理本地发送队列。

---

## 9.6 设备描述信息

```objc
@interface JL_BigDataDeviceDesc : NSObject
@property (assign) uint8_t productFlag;      // 0 手表 1 TWS 2 音箱 3 Dongle 4 智能眼镜
@property (assign) uint8_t contentType;      // 0 字符串 1 JSON
@property (strong) NSData *payload;
@property (strong, nullable) NSString *payloadString;
@property (strong, nullable) NSDictionary *payloadJson;
@end
```

读取条件：`bigDataFunc.supported && bigDataFunc.supportReadDeviceDesc`。

主工程可用于：

- 读取产品型号/能力描述；
- 展示设备详情；
- 兼容不同固件版本的功能差异。

---

## 9.7 业务时序

```mermaid
sequenceDiagram
    participant App as ChatManager
    participant Big as JL_BigDataManager
    participant Dev as 设备

    App->>Big: cmdInputBigData(AI 文本)
    Big->>Dev: 分包发送
    Dev-->>Big: 结果
    Big-->>App: sendCompletion(Success)
    App->>Big: cmdInputBigData(TTS Opus)
    Big->>Dev: 分包发送
    Dev-->>Big: 结果
    Big-->>App: sendCompletion(Success)
    Dev-->>Big: 主动上报
    Big-->>App: cmdBigDataMonitor 回调
```

---

## 9.8 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 发送返回 `OutOfRange` | 单包过大 | 分包，减少每包字节数 |
| 发送成功但设备无反应 | `mType` / 载荷类型不匹配 | 检查 AI 文本/TTS 使用的类型 |
| TTS 播放杂音 | 使用了带头部的 Opus 编码 | TTS 用 `defaultJL()` 无头配置 |
| 连续发送丢包 | 未等待 `sendCompletion` | 串行发送 |
| 收不到设备数据 | 未调用 `cmdBigDataMonitor` 或对象已释放 | 在设备节点中注册 |
| 设备主动取消 | 设备端资源不足/模式切换 | 清理队列并提示 |

---

## 9.9 相关文档

- AI 对话：[05 AI 对话与音频链路](05-ai-chat.md)
- 能力配置：[03 设备信息与能力配置](03-device-info-config.md)
- Opus 编码：[11 音频与视频工具](11-media-toolkit.md)
