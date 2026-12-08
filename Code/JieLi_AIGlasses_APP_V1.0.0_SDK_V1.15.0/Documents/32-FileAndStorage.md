# 文件与存储

> 所属层：模块参考层 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md) ｜ 相关文档：[11-录音文件同步](11-RecordFileSync.md)、[JLAVControlManager](13-JLAVControlManager.md)、[JLPublicSetting](34-JLPublicSetting.md)

本篇覆盖设备文件系统的全部操作：文件浏览、下载（固件→App）、上传（App→固件）、删除、格式化、小文件管理、Flash 操作与提示音替换。

## 操作前置：选择存储句柄

设备可能挂载多个存储器，文件操作前必须先确定目标：

```objc
// 1. 查询系统信息
[manager cmdGetSystemInfo:JL_FunctionCodeCOMMON result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 2. 从设备模型获取存储信息
JLModel_Device *device = [manager getDeviceModel];
JLModelCardInfo *card = device.cardInfo;

// 3. 按类型设置文件管理器的句柄（如保留区域）
[manager.mFileManager setCurrentFileHandleType:JL_FileHandleTypeReservedArea];
// 或直接下发句柄数据
[manager.mFileManager cmdSetDeviceStorage:handleData result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];
```

句柄随存储器上下线变化，每次操作前重新获取。

## 文件浏览（JL_FileManager）

```objc
JL_FileManager *fm = manager.mFileManager;

// 监听目录数据回调
[fm cmdBrowseMonitorResult:^(NSArray *array, JL_BrowseReason reason) {
    // array: JLModel_File 数组
    // reason: 命令读取完毕 / 当前目录读取完毕 / 点播成功 / 设备繁忙 / 读取中…
}];

// 发起目录浏览（单次请求建议 < 20 条）
JLModel_File *folder = ...;   // 从根目录或上级目录模型进入
[fm cmdBrowseModel:folder Number:20 Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 增量刷新目录：保留已缓存内容，仅向设备请求新增条目
// 无新增时回调目录结束；有新增时追加到缓存后回调
[fm cmdBrowseModel:folder Number:20 Refresh:YES Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 清除指定目录缓存（目录结构变化、需要全量重读时使用）
[fm cmdCleanCacheWithModel:folder];
```

### 增量刷新与缓存

`Refresh:YES` 复用已有目录缓存，只向设备请求缓存之后的新增条目：

| 场景 | 回调结果 |
|---|---|
| 设备无新增 | `FolderEnd`，`array` 为缓存内容 |
| 设备有新增 | `Reading` 追加新条目，随后 `FolderEnd` 返回完整数组 |
| 首次浏览 / 无缓存 | 与普通浏览一致，从第一条开始读取 |
| 需要全量重读 | 先 `cmdCleanCacheWithModel:` 清目标目录缓存，再发起浏览 |

```mermaid
flowchart TD
    A[发起 cmdBrowseModel Refresh:YES] --> B{该目录已有缓存?}
    B -- 否 --> C[从第一条向设备请求]
    B -- 是 --> D[返回缓存内容 + 从缓存数量+1 请求]
    C --> E{设备还有数据?}
    D --> E
    E -- 有 --> F[追加条目并回调 Reading]
    F --> E
    E -- 无 --> G[回调 FolderEnd]
```

注意：
- 增量刷新只追加，不处理设备端删除；目录结构变化时使用 `cmdCleanCacheWithModel:` 做一次全量重读。
- 缓存按「卡 + 目录」隔离，清理一个目录不影响其它目录。

`JL_BrowseReason` 说明：

| 值 | 含义 |
|---|---|
| `CommandEnd` | 当前命令请求的文件读取完毕 |
| `FolderEnd` | 当前目录全部读取完毕 |
| `PlaySuccess` | 点播成功 |
| `Busy` | 设备繁忙 |
| `DataFail` | 目录数据发送失败 |
| `Reading` | 正在读取中 |

## 文件下载（固件 → App）

```objc
// 按簇号读取文件内容（拍照/录音回读等场景通用）
[fm cmdFileReadContentWithFileClus:cluster Result:^(JL_FileContentResult result, uint32_t size, NSData *data, float progress) {
    switch (result) {
        case JL_FileContentResultStart:  break;   // 开始传输
        case JL_FileContentResultReading: /* data 为分片数据 */ break;
        case JL_FileContentResultEnd:    break;   // 读取结束
        case JL_FileContentResultCancel: break;
        default: /* Fail / Null / DataError / CrcFail 异常处理 */ break;
    }
}];

// 取消读取
[fm cmdFileReadContentCancel];
```

部分设备（文件系统支持唯一文件名）支持按文件名读取：

```objc
[fm cmdFileReadContentWithName:@"rec001.wav" Result:^(JL_FileContentResult result, uint32_t size, NSData *data, float progress) {}];
```

## 文件上传（App → 固件）

大文件传输前必须先通知固件准备环境：

```objc
// 1. 环境准备
[fm cmdPreEnvironment:JL_FileOperationEnvironmentTypeBigFileTransmission Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 2. 开始传输（fileName 可指定目标路径，如 @"Download/abc/def.txt"；不指定则存入默认目录）
[fm cmdBigFileData:@"/local/path/file.wav" WithFileName:@"file.wav"
            Result:^(JL_BigFileResult result, float progress) {
    // Start / Download（传输中）/ End / OutOfRange / Fail / CrcError / OutOfMemory / Cancel / NoResponse
}];

// 3. 取消传输
[fm cmdStopBigFileData];
```

环境准备类型：大文件传输 / 删除文件 / 格式化 / FAT 文件传输。

文件名编码：默认短文件名 GBK、长文件名 Unicode16L；设备使用其他编码时设置 `isOtherEncode = YES` 并指定 `encodeType`。

## 删除与格式化（JL_FileManager）

```objc
// 删除单个文件
[fm cmdDeleteFile:model IsLast:JL_DeleteFileLastTypeIsNotLast Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];
// 批量删除（必须异步执行）
[fm cmdDeleteFileModels:models];

// 格式化指定句柄的存储器（破坏性操作，务必向用户确认）
[fm cmdDeviceFormat:handle Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];
```

## 小文件管理（JL_SmallFileManager）

适用于表盘配置、小资源等按「类型 + 文件 ID」组织的小数据：

```objc
JL_SmallFileManager *sfm = manager.mSmallFileManager;

// 查询某类型文件列表
[sfm cmdSmallFileQueryType:type Result:^(NSArray<JLModel_SmallFile *> *array) {}];

// 新增文件（含分包进度，返回 fileID）
[sfm cmdSmallFileNew:data Type:type Result:^(JL_SmallFileOperate status, float progress, uint16_t fileID) {}];

// 读取文件（分包回调数据与进度）
[sfm cmdSmallFileRead:file Result:^(JL_SmallFileOperate status, float progress, NSData *data) {}];

// 更新文件
[sfm cmdSmallFileUpdate:file Data:data Result:^(JL_SmallFileOperate status, float progress) {}];

// 删除文件
[sfm cmdSmallFileDelete:file Result:^(JL_SmallFileOperate status) {}];
```

`JL_SmallFileOperate`：失败 / 操作中 / 成功 / 未知 / 超量 / CRC 错误 / 超时。
各操作另有 `...Sync` 同步版本与更底层的 `Type/FileID/Offset` 级 API，仅在特殊分包需求时使用。

## Flash 操作（JL_FlashOperateManager / JLFlashOpMgr）

用于对设备 Flash 区域的底层读写（资源更新等场景），从 `manager.mFlashManager` 获取，API 以命令回调为主，使用前确认设备能力位支持资源更新。

## 提示音替换（JLTipsSoundReplaceMgr）

提示音替换的完整流程（组装参数、发起替换、接收推送状态）已在 [JLPublicSetting](34-JLPublicSetting.md) 的「替换提示音」章节说明，`JLTipsSoundReplaceMgr` 提供同一能力的封装实现，两者按项目习惯二选一。

## 注意事项

1. **环境准备必须先行**：大文件上传、删除、格式化前先 `cmdPreEnvironment:`，否则设备可能拒绝操作。
2. **单次浏览条数**：目录浏览单次请求建议小于 20 条，大数据量分页循环请求。
3. **破坏性操作确认**：删除、格式化前必须向用户二次确认；格式化完成后清理 App 侧依赖该存储器的缓存。
4. **传输中勿切换句柄**：传输进行中切换存储句柄会导致失败，取消后再切换。
5. **过时 API**：`cmdFileDataMonitorResult` / `cmdAllowFileData` / `cmdPushFileData` 等旧接口已废弃，统一使用 `cmdFileReadContentWith*` 与 `cmdBigFileData`。
