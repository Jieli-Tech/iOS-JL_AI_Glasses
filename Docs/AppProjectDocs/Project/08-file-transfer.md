# 08 文件浏览与录音同步

> 所属层：文件与存储层 ｜ 相关文档：[03 设备信息与能力配置](03-device-info-config.md)、[10 表盘与存储空间](10-dial-storage.md)、[11 音频与视频工具](11-media-toolkit.md)

AI 眼镜的核心文件业务是**把设备端录音文件（OPUS）同步到 App**，以及浏览/下载/删除/上传设备文件。本文以录音同步为主线。

---

## 8.1 入口

```objc
JL_FileManager *fileMgr = manager.mFileManager;
```

关联能力：

| 能力 | 入口 |
|------|------|
| 大文件/文件系统 | `JL_FileManager` |
| 自定义路径上传 | `JLFileTransport` |
| 小文件（提示音/资源） | `JL_SmallFileManager` |
| 存储句柄/剩余空间 | `JLModel_Device.cardInfo`、`JLDialUnitMgr` |

---

## 8.2 数据模型

### 8.2.1 `JLModel_File`

| 字段 | 说明 |
|------|------|
| `fileType` | `Folder` / `File` |
| `cardType` | `JL_CardType` |
| `fileClus` | 簇号 |
| `fileIndex` | 文件索引 |
| `fileHandle` | 存储句柄 |
| `fileName` | 文件名 |
| `folderName` | 文件夹名 |
| `pathData` | 路径数据 |

### 8.2.2 `JL_CardType`

| 值 | 说明 |
|----|------|
| `USB` | USB |
| `SD_0` / `SD_1` | SD 卡 |
| `FLASH` / `FLASH2` / `FLASH3` | 内置 Flash 分区 |
| `LineIn` | LineIn |
| `ReservedArea` | 保留区 |

### 8.2.3 浏览结果

```objc
typedef NS_ENUM(UInt8, JL_BrowseReason) {
    JL_BrowseReasonCommandEnd = 0,
    JL_BrowseReasonFolderEnd  = 1,
    JL_BrowseReasonPlaySuccess = 2,
    JL_BrowseReasonBusy       = 3,
    JL_BrowseReasonDataFail   = 4,
    JL_BrowseReasonReading    = 0x0f,
    JL_BrowseReasonUnknown,
};
```

### 8.2.4 文件读取结果

```objc
typedef NS_ENUM(UInt8, JL_FileContentResult) {
    JL_FileContentResultStart    = 0x00,
    JL_FileContentResultReading  = 0x01,
    JL_FileContentResultEnd      = 0x02,
    JL_FileContentResultCancel   = 0x03,
    JL_FileContentResultFail     = 0x04,
    JL_FileContentResultNull     = 0x05,
    JL_FileContentResultDataError = 0x06,
    JL_FileContentResultCrcFail  = 0x07,
};
```

---

## 8.3 选择存储卡

```swift
let cardInfo = manager.getDeviceModel().cardInfo
if cardInfo?.sd1Online == true {
    // 使用 SD1
} else if cardInfo?.flashOnline == true {
    // 回退 FLASH
}
```

主工程录音同步固定策略：

| 配置 | 值 |
|------|----|
| 主卡 | `JL_CardType.SD_1` |
| 回退卡 | `JL_CardType.FLASH` |
| 录音目录 | `/JL_REC` |
| 单次浏览条数 | 8（头文件建议 < 20） |
| 允许扩展名 | `OPS` / `OPUS` |
| 浏览超时 | 6s |
| 浏览重试 | 3 次 |
| 下载重试 | 2 次 |

实现位置：[DeviceFileModels.swift](../../../../JL_AI_Glasses/Bluetooth/DeviceFile/DeviceFileModels.swift) 的 `AIRecordDeviceFileConfig`。

---

## 8.4 目录浏览

### 8.4.1 发起浏览

```objc
- (void)cmdBrowseModel:(JLModel_File *)model
                Number:(uint8_t)number
                Result:(JL_CMD_RESPOND __nullable)result;

/// 增量刷新：保留缓存，只请求新增
- (void)cmdBrowseModel:(JLModel_File *)model
                Number:(uint8_t)number
               Refresh:(BOOL)refresh
                Result:(JL_CMD_RESPOND __nullable)result;

/// 监听目录数据
- (void)cmdBrowseMonitorResult:(JL_FILE_BK __nullable)result;
```

`JL_FILE_BK`：

```objc
typedef void(^JL_FILE_BK)(NSArray *__nullable array, JL_BrowseReason reason);
```

### 8.4.2 分页语义

- 每次请求 `number` 条，回调 `JL_BrowseReasonReading` 表示还在读取；
- `JL_BrowseReasonCommandEnd` / `JL_BrowseReasonFolderEnd` 表示本轮结束；
- 需要更多时继续调用 `cmdBrowseModel`；
- `Refresh:YES` 用于“下拉刷新/增量同步”，不会清空已有缓存。

### 8.4.3 根目录模型

```swift
let cardInfo = manager.getDeviceModel().cardInfo
guard let handleData = cardInfo?.getCardHandle(.SD_1) else { return }

let root = JLModel_File()
root.fileType = .folder
root.cardType = .SD_1
root.fileName = "Root"
root.folderName = "Root"
root.fileClus = 0
root.fileHandle = handleData.jlHexString
root.pathData = nil
```

> 句柄必须来自 `cardInfo`，不要硬编码。

### 8.4.4 目录缓存

- `cmdCleanCacheType:`：清空指定卡的缓存；
- `cmdCleanCacheWithModel:`：清空指定目录缓存；
- 浏览失败时先清缓存再重试，避免脏目录导致一直失败。

---

## 8.5 下载

### 8.5.1 按文件名（设备要求唯一文件名）

```objc
- (void)cmdFileReadContentWithName:(NSString *)name
                            Result:(JL_FILE_CONTENT_BK __nullable)result;
```

### 8.5.2 按簇号（推荐）

```objc
- (void)cmdFileReadContentWithFileClus:(uint32_t)fileClus
                                Result:(JL_FILE_CONTENT_BK __nullable)result;

- (void)cmdFileReadContentCancel;
```

### 8.5.3 传输句柄

```objc
- (void)setCurrentFileHandleType:(JL_FileHandleType)currentFileHandleType;
- (JL_FileHandleType)getCurrentFileHandleType;
- (NSData *)currentDeviceHandleData;
```

下载前必须把句柄设置为文件所在卡：

```swift
fileMgr.setCurrentFileHandleType(handleType(for: file.cardType))
```

### 8.5.4 主工程下载链路

```mermaid
sequenceDiagram
    participant Service as 同步服务
    participant Browser as DeviceFileBrowser
    participant File as JL_FileManager
    participant Decoder as DeviceOpusDecoder
    participant Disk as 本地

    Service->>Browser: browse(manager)
    Browser->>File: 浏览根目录 → JL_REC → 文件
    File-->>Browser: JLModel_File[]
    Browser-->>Service: DeviceAudioFile[]
    Service->>File: setCurrentFileHandleType
    Service->>File: cmdFileReadContent(withFileClus)
    File-->>Service: Start/Reading/End
    Service->>Disk: 写 OPUS 文件
    Service->>Decoder: decode(opus → pcm)
    Decoder-->>Disk: 写 PCM/WAV
```

关键校验：

- `Start` 时记录设备声明大小；
- `End` 时比较实际写入字节数与声明大小，不一致则删除残文件并报错；
- `reading` 分块直接写磁盘，不要累积在内存；
- 失败/取消时删除半成品。

实现：[DeviceFileDownloader.swift](../../../../JL_AI_Glasses/Bluetooth/DeviceFile/DeviceFileDownloader.swift)。

### 8.5.5 OPUS 解码

录音文件为**无头 OPUS**，使用：

```swift
let decoder = JLOpusDecoder(decoder: .defaultFormats(), delegate: self)
decoder.opusDecoderInputData(opusData)
```

主工程 `DeviceOpusDecoder` 按文件流式解码，输出 PCM，再封装为可播放格式。

> 不要用 `defaultJL()` 解文件；`defaultFormats()` 才带头部解析。

---

## 8.6 上传

### 8.6.1 标准上传

```objc
- (void)cmdBigFileData:(NSString *)path
           WithFileName:(NSString *)fileName
                Result:(JL_BIGFILE_RT __nullable)result;

- (void)cmdStopBigFileData;
```

`JL_BIGFILE_RT`：

```objc
typedef void(^JL_BIGFILE_RT)(JL_BigFileResult result, float progress);
```

结果：

| 结果 | 含义 |
|------|------|
| `Start` | 开始 |
| `Download` | 传输中 |
| `End` | 完成 |
| `OutOfRange` | 超出范围 |
| `Fail` | 失败 |
| `CrcError` | 校验失败 |
| `OutOfMemory` | 空间不足 |
| `Cancel` | 取消 |
| `NoResponse` | 设备无响应 |

`fileName` 可带目录，如 `Download/abc/def.txt`；不带目录时由设备放到默认目录。

### 8.6.2 自定义路径

`JLFileTransport`：

```objc
- (void)ftFileSendToDevice:(JL_ManagerM *)manager
                  filePath:(NSString *)filePath
                toFileName:(NSString *)fileName
                   Cluster:(uint32_t)cluster
                   dirName:(NSString *)dirName
            WithFileHandle:(JL_FileHandleType)handle
                    Result:(JL_BIGFILE_RT)result;
```

适用：表盘、资源包、指定目录的素材。

### 8.6.3 环境准备

```objc
- (void)cmdPreEnvironment:(JL_FileOperationEnvironmentType)environment
                   Result:(JL_CMD_RESPOND __nullable)result;
```

环境类型：

| 类型 | 用途 |
|------|------|
| `BigFileTransmission` | 大文件传输 |
| `DeleteFile` | 删除 |
| `Formatting` | 格式化 |
| `FatfsTransmission` | FAT 文件传输 |

---

## 8.7 删除与格式化

```objc
- (BOOL)cmdDeleteFileModels:(NSArray *)array;
- (void)cmdDeleteFile:(JLModel_File *)model
               IsLast:(JL_DeleteFileLastType)last
               Result:(JL_CMD_RESPOND __nullable)result;
- (void)cmdFileDeleteWithName:(NSString *)name
                       Result:(JL_CMD_RESPOND __nullable)result;
- (void)cmdDeviceFormat:(NSString *)handle
                 Result:(JL_CMD_RESPOND __nullable)result;
```

规则：

1. 批量删除必须异步执行；
2. 逐个删除时正确标记“是否最后一个”；
3. 格式化必须二次确认；
4. 删除/格式化后清理本地缓存，避免列表读到已删除条目。

---

## 8.8 主工程录音同步业务

### 8.8.1 触发时机

- 设备录音结束（`DeviceAudioRecordService` 收敛到 idle）；
- 用户进入 AI 录音列表手动刷新；
- App 回到前台（可选）。

### 8.8.2 浏览策略

```mermaid
flowchart TD
    A[开始同步] --> B{SD1 在线?}
    B -- 是 --> C[浏览 SD1 根目录]
    B -- 否 --> D{FLASH 在线?}
    D -- 是 --> E[浏览 FLASH 根目录]
    D -- 否 --> F[报错：无可用存储]
    C --> G{命中 /JL_REC 簇号缓存?}
    G -- 是 --> H[直接浏览 JL_REC]
    G -- 否 --> I[逐层下钻定位 JL_REC]
    I --> J[写入簇号缓存]
    H --> K[过滤 OPS/OPUS]
    E --> K
    K --> L[下载 + 解码]
```

### 8.8.3 缓存策略

- 首次逐层浏览根目录 → `/JL_REC`，记录 `fileClus`；
- 下次直接用簇号构造 `JLModel_File`，跳过根目录遍历；
- 缓存失效（浏览失败/目录变化）时清缓存并回退全量浏览；
- 以 `deviceUUID + cardType` 作为缓存键，避免多设备串台。

实现：[DeviceFileBrowser.swift](../../../../JL_AI_Glasses/Bluetooth/DeviceFile/DeviceFileBrowser.swift)。

### 8.8.4 文件命名

设备录音文件名由固件生成，App 只读取，不重命名设备文件。本地落盘可按 `设备 UUID / 文件名` 归档。

---

## 8.9 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 浏览返回空 | 卡不在线/句柄错误/目录不存在 | 检查 `cardInfo` 与 `fileHandle` |
| 浏览卡死 | 单次请求过多/未处理分页结束 | 每次 ≤ 8 条，处理 `FolderEnd` |
| 下载文件不完整 | 设备提前结束/CRC 失败 | 校验 `End` 时实际大小，失败删除 |
| 下载乱码 | 文件名编码不一致 | 设置 `isOtherEncode` + `encodeType` |
| 删除后列表仍有 | 未清缓存 | `cmdCleanCacheWithModel:` |
| 上传失败 `OutOfMemory` | 设备空间不足 | 先查剩余空间并提示 |
| 多设备读到同一文件 | 缓存未按 UUID 隔离 | 缓存键加设备 UUID |

---

## 8.10 相关文档

- 存储空间：[10 表盘与存储空间](10-dial-storage.md)
- OPUS 解码：[11 音频与视频工具](11-media-toolkit.md)
- 录音控制：[07 拍照、录像、录音与大文件回读](07-av-control.md)
