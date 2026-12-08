[toc]

## 大数据传输功能使用

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[11-RecordFileSync](11-RecordFileSync.md)、[32-FileAndStorage](32-FileAndStorage.md)

### **概述**

大数据传输功能（0x30）是一个基于蓝牙通信的大数据双向传输解决方案。核心组件包括：

- **JL_BigDataManager**：大数据传输底层管理器，负责协议数据的组装与解析
- **ECBDTManager**：大数据传输高层管理器，提供分块发送、进度回调、文件存储等便捷接口
- **ECBDTObjc**：协议数据模型层，封装设备传输参数、传输数据、取消传输等协议结构
- **JL_BigDataDeviceDesc**：设备描述信息模型，用于解析 type=9 设备描述信息

**主要功能特性：**
- 支持 10 种数据类型（原始数据、阿里云数据、RTC数据、AI云数据、TTS语音合成、平台认证、eSIM卡、4G模块升级、提示音文件、设备描述信息）
- 数据分块传输与 CRC 校验，保证数据完整性
- 支持设备主动推送数据和 SDK 主动读写数据
- 传输进度回调与错误处理
- 支持双向取消传输（op=2）
- 设备描述信息自动解析（product_flag + content_type + payload）

------



------

## **使用指南**

### 1. **ECBDTManager — 推荐使用**

`ECBDTManager` 是单例模式的高层管理器，推荐在大多数场景下使用，提供了简洁的 API 和丰富的回调。

#### **代理协议**

```objc
@protocol ECBDTManagerProtocol <NSObject>

/// 大数据传输错误
-(void)ecBDTManagerError:(JL_ManagerM *)manager Type:(uint8_t)type Error:(NSError *)error;

/// 获取到设备端推送 / SDK 端读取的大数据内容
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type GetBigData:(NSData *)data Progress:(float)progress;

/// 数据接收完成
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type FinishBigData:(NSString *)saveFilePath;

@optional

/// App 端主动写入数据进度
-(void)ecBDTManager:(JL_ManagerM *)manager SendBigDataPresent:(float)progress Finish:(BOOL)finish;

/// 设备端发起大数据写操作
-(void)ecBDTManager:(JL_ManagerM *)manager StartBigData:(ECBDTWriteReq *)req Type:(uint8_t)type;

/// 设备端发起大数据读取操作
-(void)ecBDTManager:(JL_ManagerM *)manager ReadBigData:(ECBDTReadReq *)req Type:(uint8_t)type;

/// 发送大数据完毕
-(void)ecBDTManagerSendFinish:(JL_ManagerM *)manager Type:(uint8_t)type;

/// 传输被取消
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type CancelByDevice:(BOOL)byDevice Reason:(uint8_t)reason;

/// 收到设备描述信息 (type=9)
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type DeviceDesc:(JL_BigDataDeviceDesc *)desc;

@end
```

#### **初始化与添加代理**

```objc
// ECBDTManager 是单例，直接获取
ECBDTManager *bdtManager = [ECBDTManager share];

// 添加代理
[bdtManager addDelegate:self];
```

#### **读取设备数据**

```objc
// type 为数据类型，参见数据类型对照表
[bdtManager readData:manager Type:0]; // 读取原始数据
[bdtManager readData:manager Type:9]; // 读取设备描述信息
```

#### **写入数据到设备**

```objc
NSData *dataToSend = [@"Hello Device" dataUsingEncoding:NSUTF8StringEncoding];
[bdtManager writeData:manager Type:0 Data:dataToSend];
```

#### **回应设备读取请求**

当设备主动请求读取数据时，通过该回调告知你需要提供的数据：

```objc
-(void)ecBDTManager:(JL_ManagerM *)manager ReadBigData:(ECBDTReadReq *)req Type:(uint8_t)type {
    NSData *responseData = [self prepareDataForType:type];
    [[ECBDTManager share] responseDev:manager resp:req Data:responseData];
}
```

------

### 2. **数据类型对照表**

| 类型值 | 说明 | 用途 |
|--------|------|------|
| 0 | 原始数据 | 数据透传 |
| 1 | 阿里云数据 | 支付宝认证 |
| 2 | RTC数据 | 闹钟列表数据 |
| 3 | AI云数据 | AI云服务 |
| 4 | TTS数据 | 语音播报/语音合成 |
| 5 | 平台接口认证信息 | 平台认证 |
| 6 | eSIM卡数据 | eSIM卡数据透传 |
| 7 | 4G模块升级数据 | 4G模块蓝牙升级 |
| 8 | 提示音文件数据 | 替换提示音 |
| 9 | 设备描述信息 | 描述设备固定信息 |

------

### 3. **设备描述信息解析（type=9）**

type=9 的大数据为设备描述信息，用于描述设备的固定信息。数据格式如下：

| Byte 0 | Byte 1 | Byte2-n |
|--------|--------|---------|
| product_flag | content_type | payload |

- **product_flag**：产品标识
  - 0: 运动手表
  - 1: TWS耳机
  - 2: 音箱
  - 3: Dongle设备
  - 4: 智能眼镜
- **content_type**：内容类型
  - 0: 字符数组（解析为 NSString）
  - 1: JSON 格式（解析为 NSDictionary）
- **payload**：有效数据

**模型定义：**

```objc
@interface JL_BigDataDeviceDesc : NSObject
/// 产品标识
@property(nonatomic,assign)uint8_t productFlag;
/// 内容类型
@property(nonatomic,assign)uint8_t contentType;
/// 有效数据
@property(nonatomic,strong)NSData *payload;
/// 解析后的字符串 (contentType=0 时)
@property(nonatomic,strong,nullable)NSString *payloadString;
/// 解析后的JSON字典 (contentType=1 时)
@property(nonatomic,strong,nullable)NSDictionary *payloadJson;
@end
```

**接收设备描述信息：**

```objc
// 方式一：通过 ECBDTManager 代理
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type DeviceDesc:(JL_BigDataDeviceDesc *)desc {
    NSLog(@"productFlag: %d, contentType: %d", desc.productFlag, desc.contentType);
    if (desc.contentType == 0) {
        NSLog(@"描述内容: %@", desc.payloadString);
    } else if (desc.contentType == 1) {
        NSLog(@"描述JSON: %@", desc.payloadJson);
    }
}

// 方式二：通过 JL_BigDataManager 回调
[bigDataManager cmdBigDataMonitor:^(JL_BigData *bigData) {
    if (bigData.mType == 9 && bigData.deviceDesc) {
        JL_BigDataDeviceDesc *desc = bigData.deviceDesc;
        // 使用 desc 进行业务处理
    }
}];
```

------

### 4. **取消传输（op=2）**

大数据传输过程中支持双向主动取消：

**SDK 主动取消：**

```objc
// reason: 0=主动取消, 其他待定
[[ECBDTManager share] cancelTransfer:manager Reason:0];
```

**设备主动取消：**

设备端取消传输时，SDK 会通过代理回调通知：

```objc
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type CancelByDevice:(BOOL)byDevice Reason:(uint8_t)reason {
    if (byDevice) {
        NSLog(@"设备主动取消了 type=%d 的传输, 原因=%d", type, reason);
    }
}
```

------

### 5. **错误码说明**

| 码值 | 说明 |
|------|------|
| 0 | 成功 |
| 1 | CRC校验失败 |
| 2 | SEQ不对 |
| 3 | 数据类型不支持 |
| 4 | 传输方式不支持 |
| 5 | 数据长度超范围 |
| 6 | 写入数据失败 |
| 7 | 缺少配置参数 |
| 9 | 超时 |
| 11 | 用户主动取消 |
| 12 | 设备主动取消 |
| 0xFF | 未知错误 |

------

## **典型集成流程**

```mermaid
sequenceDiagram
    participant App
    participant ECBDTManager
    participant Device

    Note over App,Device: 读取设备描述信息

    App->>ECBDTManager: readData:manager Type:9
    ECBDTManager->>Device: 请求传输参数 (op=0, way=0, type=9)
    Device-->>ECBDTManager: 回复数据长度/CRC/MTU
    ECBDTManager-->>App: (进度回调) GetBigData:Progress:
    Device->>ECBDTManager: 推送数据分块 (op=1, type=9)
    ECBDTManager->>Device: 回复确认
    Device->>ECBDTManager: 最后一包 (end=1)
    ECBDTManager-->>App: DeviceDesc: (解析后的设备描述信息)
    ECBDTManager-->>App: FinishBigData: (文件存储路径)

    Note over App,Device: 写入数据到设备

    App->>ECBDTManager: writeData:manager Type:0 Data:
    ECBDTManager->>Device: 请求传输参数 (op=0, way=1, type=0)
    Device-->>ECBDTManager: 回复MTU协商值
    ECBDTManager->>Device: 分块发送数据
    ECBDTManager-->>App: SendBigDataPresent: (进度回调)
    ECBDTManager->>Device: 最后一包 (end=1)
    ECBDTManager-->>App: ecBDTManagerSendFinish: (完成)

    Note over App,Device: 取消传输

    App->>ECBDTManager: cancelTransfer:Reason:0
    ECBDTManager->>Device: 取消传输 (op=2, reason=0)
    ECBDTManager-->>App: CancelByDevice:NO (通知取消)
```

------

## **JL_BigDataManager — 底层接口**

如果你需要更底层的控制，可以直接使用 `JL_BigDataManager`：

```objc
// 获取 manager
JL_BigDataManager *bigDataManager = manager.mBigDataManager;

// 设置大数据监听（设备推送或收到数据时回调）
[bigDataManager cmdBigDataMonitor:^(JL_BigData *bigData) {
    switch (bigData.mResult) {
        case JL_BigDataStatusGet:
            NSLog(@"收到 type=%d 的数据: %lu bytes", bigData.mType, (unsigned long)bigData.mData.length);
            break;
        case JL_BigDataStatusSendSuccess:
            NSLog(@"发送成功");
            break;
        case JL_BigDataStatusCancelByDevice:
            NSLog(@"设备取消传输");
            break;
        default:
            NSLog(@"错误: %d", bigData.mResult);
            break;
    }
}];

// 发送大数据
JL_BigData *bigData = [[JL_BigData alloc] init];
bigData.mType = 0;      // 数据类型
bigData.mVersion = 0;   // 版本号
bigData.mData = dataToSend;
[bigDataManager cmdInputBigData:bigData];
```

------

## **JLBDTAIPayload 数据载荷**

`JLBDTAIPayload` 是 AI 云数据与语音播报数据的载荷封装类，配合 `ECBDTManager` / `JL_BigDataManager` 的对应数据类型（参见上文《数据类型对照表》）进行写入与解析，负责在业务文本/音频与大数据载荷之间完成双向转换。

### **文本类型（JLBDTTextType）**

| 枚举值 | 说明 |
|--------|------|
| `JLBDTTextTypeAsr` | 语音识别文本 |
| `JLBDTTextTypeAnswer` | AI 应答文本 |
| `JLBDTTextTypeError` | AI 错误提示 |

### **AI 云服务供应商（JLBDTSupplier）**

| 枚举值 | 说明 |
|--------|------|
| `JLBDTSupplierJieli` | 杰理 |
| `JLBDTSupplierXunFei` | 科大讯飞 |
| `JLBDTSupplierDoubao` | 豆包 |

### **接口一览**

| 方法 | 说明 |
|------|------|
| `+ (NSData *)packAITextType:(JLBDTTextType)textType supplier:(JLBDTSupplier)supplier text:(NSString *)text;` | 封装 AI 云数据，文本内容使用 UTF-8 编码 |
| `+ (nullable NSDictionary<NSString *, id> *)parseAIData:(NSData *)data;` | 解析 AI 云数据，返回 `textType` / `supplier` / `text` 组成的字典，解析失败返回 `nil` |
| `+ (NSData *)packTTSAudio:(NSData *)audio;` | 封装语音播报数据（音频内容） |
| `+ (nullable NSData *)parseTTSData:(NSData *)data;` | 解析语音播报数据，返回音频内容，解析失败返回 `nil` |

### **配合 JL_BigDataManager 使用示例**

**解析设备推送的 AI 云数据 / 语音播报数据：**

```objc
// 收到设备推送的大数据时，按对应数据类型（参见上文《数据类型对照表》）解析载荷
-(void)ecBDTManager:(JL_ManagerM *)manager Type:(uint8_t)type GetBigData:(NSData *)data Progress:(float)progress {
    // AI 云数据：还原为文本类型 / 供应商 / 文本内容
    NSDictionary *aiInfo = [JLBDTAIPayload parseAIData:data];
    if (aiInfo) {
        NSLog(@"AI 文本: %@, 供应商: %@, 文本类型: %@", aiInfo[@"text"], aiInfo[@"supplier"], aiInfo[@"textType"]);
    }

    // 语音播报数据：还原为音频内容
    NSData *ttsAudio = [JLBDTAIPayload parseTTSData:data];
    if (ttsAudio) {
        // 交给业务层播放或处理
    }
}
```

**封装 AI 云数据写入设备：**

```objc
// 将文本内容封装为 AI 云数据载荷（此处以 AI 错误提示文本为例）
NSData *aiPayload = [JLBDTAIPayload packAITextType:JLBDTTextTypeError
                                          supplier:JLBDTSupplierJieli
                                              text:@"指令执行失败，请重试"];
// 在设备读取请求回调中回应给设备，或通过 writeData:Type:Data: 主动下发（Type 取值参见上文《数据类型对照表》）
[[ECBDTManager share] responseDev:manager resp:req Data:aiPayload];
```

**封装语音播报数据写入设备：**

```objc
// 将音频内容封装为语音播报载荷
NSData *ttsPayload = [JLBDTAIPayload packTTSAudio:audioData];
[[ECBDTManager share] responseDev:manager resp:req Data:ttsPayload];
```
