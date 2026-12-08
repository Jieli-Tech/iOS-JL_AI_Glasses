# 录音文件同步业务流程

> 所属层：业务流程层 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md)、[JLDeviceConfig](31-JLDeviceConfig.md) ｜ 相关文档：[32-文件与存储](32-FileAndStorage.md)

本篇描述「浏览设备端录音文件 → 下载到 App → 解析文件名得到类型与时间 → 落库展示」的完整业务流程，是录音类 App（如 AI 眼镜录音管理）的核心链路。

## 目标与前置条件

| 项 | 要求 |
|---|---|
| 设备能力 | 设备配置中音频功能域 `supportRecord` / 文件管理域 `supportFileBrowse`（大文件下载还需 `supportLargeFileTransfer`） |
| 会话 | 已连接设备并获取 `JL_ManagerM` |
| 存储句柄 | 录音所在存储器在线（`cardInfo` 查询确认） |

能力位判断示例：

```objc
JLDeviceConfigAIGlasses *config = [[JLDeviceConfig share] deviceGetAIGlassesConfigWithUUID:uuid];
if (!config.audioFunc.supportRecord || !config.fileManagerFunc.supportFileBrowse) {
    // 设备不支持录音文件同步，隐藏入口
    return;
}
```

## 流程总览

```
[1] 获取系统信息 → 确认存储句柄在线
[2] 设置文件管理器句柄 → 浏览录音目录（分页）
[3] 逐个下载录音文件（大文件下载）
[4] 解析 8.3 短文件名 → 得到录音类型 + 创建时间
[5] 落库（类型/时间/本地路径）→ 刷新列表
```

## 步骤一：浏览录音目录

```objc
JL_FileManager *fm = manager.mFileManager;

// 设置句柄（录音所在存储器）
[fm setCurrentFileHandleType:JL_FileHandleTypeReservedArea];

// 监听目录回调
[fm cmdBrowseMonitorResult:^(NSArray *array, JL_BrowseReason reason) {
    if (reason == JL_BrowseReasonFolderEnd || reason == JL_BrowseReasonCommandEnd) {
        // array: JLModel_File 数组，筛选录音扩展名（如 .REC/.WAV）
        for (JLModel_File *file in array) { /* 收集待下载文件 */ }
    }
}];

// 推荐：直接浏览录音目录并增量刷新
// 同一目录只需首次全量读取，后续仅请求新增文件
[fm cmdBrowseModel:recordFolder Number:20 Refresh:YES
            Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 录音目录模型可从上一次浏览结果中获得并缓存其 fileClus，
// 下次启动直接构造目录模型，避免每次从根目录逐层遍历。
```

推荐流程：

```mermaid
flowchart TD
    A[开始同步] --> B{已缓存录音目录簇号?}
    B -- 是 --> C[直接浏览录音目录 Refresh:YES]
    B -- 否 --> D[浏览根目录定位录音目录]
    D --> E[记录录音目录簇号]
    C --> F{目录浏览成功?}
    F -- 否 --> G[清录音目录与根目录缓存]
    G --> D
    F -- 是 --> H[得到最新录音文件列表]
    E --> H
    H --> I[与本地记录按簇号比对]
    I --> J[只下载缺失文件]
```

缓存策略：
- 目录增量刷新基于缓存追加，不主动感知设备端删除。
- 设备格式化、录音目录重建后，调用 `cmdCleanCacheWithModel:` 清理目标目录缓存后重新浏览。
- 根目录缓存仅在首次定位录音目录时使用，之后直接访问录音目录。

## 步骤二：下载录音文件

```objc
// 环境准备（大文件传输）
[fm cmdPreEnvironment:JL_FileOperationEnvironmentTypeBigFileTransmission Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 按簇号读取文件内容
[fm cmdFileReadContentWithFileClus:file.cluster Result:^(JL_FileContentResult result, uint32_t size, NSData *data, float progress) {
    if (result == JL_FileContentResultReading) {
        // 将 data 追加写入本地临时文件，progress 更新下载进度 UI
    }
    if (result == JL_FileContentResultEnd) {
        // 下载完成，进入步骤三解析
    }
    if (result >= JL_FileContentResultFail) {
        // 失败容错：跳过该文件继续下一个
    }
}];
```

下载要点：
- **串行下载**：逐个文件下载，避免并发请求导致设备繁忙。
- **失败跳过**：单个文件失败记录日志后继续，不中断整批同步。
- **取消支持**：用户退出页面时调用 `cmdFileReadContentCancel`。

## 步骤三：解析 8.3 短文件名

设备端录音文件采用 8.3 短文件名规范：`类型(1字符) + 时间(base36, 7字符) + .扩展名`，如 `L0IDEFXX.REC`（L=现场录音，C=通话录音）。

```objc
RecordFileName8dot3ParsedInfo *info = [RecordFileName8dot3 parse:fileName];
if (info) {
    // info.kind        录音类型（现场/通话）→ 映射业务枚举
    // info.timestamp   4 字节时间戳
    // info.creationDate 创建时间（由位段解出年月日时分秒）
} else {
    // 文件名不符合规范：回退默认类型 + 文件系统时间，不中断流程
}
```

解析要点：
- base36 定宽 7 位，字符集 `0-9A-Z`，解码时大小写兼容。
- 解码中间量需 64 位运算，超 32 位范围视为非法。
- 同一秒内多条录音会重名，业务侧需以「路径 + 簇号」做唯一性兜底。

## 步骤四：落库与展示

```objc
// 以解析结果入库（示例语义，按项目数据层实现）
// - recordType:  info.kind 映射的业务类型（现场录音/通话录音）
// - creationDate: info.creationDate（设备端真实创建时间，而非下载时间）
// - localPath:   本地已下载文件路径
```

列表展示时按 `creationDate` 排序（8.3 命名保证字典序即时间序），按 `recordType` 分类归组。

## 注意事项

1. **Wi-Fi/通道前置检查**：若项目使用大数据通道辅助传输，先确认通道可用。
2. **同步幂等**：已下载过的文件（按簇号/文件名记录）跳过，支持断点续传式整批同步。
3. **UI 状态机**：浏览中 → 下载中(进度) → 解析中 → 完成，逐状态刷新，异常态可重试。
4. **能力位变化**：固件升级后能力可能变化，配置推送回调中重新评估入口。

参考实现可参见主工程 `AIRecordDeviceFileSyncViewModel` 的编排逻辑（浏览 → 串行下载 → 解析 → 落库）。
