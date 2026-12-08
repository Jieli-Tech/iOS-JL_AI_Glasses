# 10 表盘与存储空间

> 所属层：模块参考 ｜ 相关文档：[03 设备信息与能力配置](03-device-info-config.md)、[08 文件浏览与录音同步](08-file-transfer.md)

`JLDialUnit` 面向带存储分区的设备，提供文件列表、上传、删除、剩余空间与表盘操作。JL_AI_Glasses 当前只使用其**存储空间查询**能力。

---

## 10.1 初始化

```objc
JLDialUnitMgr *mgr = [[JLDialUnitMgr alloc] initWithManager:manager
                                                completion:^(NSError * _Nullable error) {
    // 初始化完成
}];
```

主工程：

```swift
let mgr = JLDialUnitMgr(manager: manager) { error in
    if let error {
        // 失败
        return
    }
    // 读取存储信息
}
```

初始化后可通过 `mgr.currentFlaghOpMgr` 访问 Flash 操作对象。

---

## 10.2 存储空间

### 10.2.1 读取 Flash 信息

```objc
- (void)flashGetInfoMode:(JL_ManagerM *)managerM
                  Result:(void (^)(JLModel_Flash *_Nullable model,
                                   NSError *_Nullable error))result;
```

`JLModel_Flash` 关键字段：

| 字段 | 说明 |
|------|------|
| `mFlashSize` | Flash 总大小 |
| `mFatfsSize` | FAT 系统大小 |
| `mFlashType` | `FATFS` / `RCSP` |
| `mFlashStatus` | 0 正常 / 1 异常 |
| `mFlashVersion` | 版本 |
| `mFlashReadMtu` / `mFlashWriteMtu` | 读写 MTU |
| `mFlashCluster` | 扇区大小 |
| `mScreenWidth` / `mScreenHeight` | 屏幕尺寸 |

### 10.2.2 读取剩余空间

```objc
- (void)getRemainingSpace:(void (^)(int freeSize, NSError * _Nullable error))completion;
- (void)getFlashRemainingSpace:(void (^)(int freeSize, NSError * _Nullable error))completion;
```

### 10.2.3 主工程实现

[StorageViewModel.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/StorageViewModel.swift)：

```swift
let mgr = JLDialUnitMgr(manager: manager) { error in
    guard error == nil else { return }
    mgr.currentFlaghOpMgr.flashGetInfoMode(manager) { flash, error in
        guard let flash else { return }
        let total = UInt64(flash.mFlashSize)
        mgr.getRemainingSpace { free, error in
            let used = total > UInt64(free) ? total - UInt64(free) : 0
            // 展示总/已用/剩余
        }
    }
}
```

`StorageInfo` 负责格式化（KB/MB/GB）与百分比。

---

## 10.3 文件列表与上传

### 10.3.1 文件列表

```objc
- (void)getFileList:(JL_CardType)cardType
              count:(NSInteger)count
         completion:(void (^)(NSArray<JLDialSourceModel *> *_Nullable,
                              NSError *_Nullable))completion;

- (void)cleanFileList;
- (void)updateFileSources:(NSArray<JLModel_File *> *)fileSources
               completion:(void (^)(NSArray<JLDialSourceModel *> *_Nullable,
                                    NSError *_Nullable))completion;
```

### 10.3.2 上传

```objc
- (void)updateFileToDevice:(JL_FileHandleType)fileHandleType
                      Data:(NSData *)fileData
                  FilePath:(NSString *)filePath
                completion:(void (^)(int state, double progress, NSError *_Nullable))completion;
```

`state`：`0` 成功 / `1` 传输中 / `-1` 失败；`progress` 为 0~100。

### 10.3.3 删除

```objc
- (void)deleteFile:(NSString *)filePath
       getFileList:(BOOL)isGet
        Completion:(void (^)(BOOL state, NSError *_Nullable error))resultCompletion;

- (void)deleteFiles:(NSArray<NSString *> *)filePathList
         Completion:(void (^)(BOOL state, NSError *_Nullable error))resultCompletion;
```

> 删除后是否自动刷新列表由 `getFileList` 控制；批量删除只回调一次。

---

## 10.4 表盘操作

```objc
- (void)dialGetCurrent:(void (^)(JLDialSourceModel *_Nullable))completion;
- (void)dialSetCurrent:(JLDialSourceModel *)model
            Completion:(void (^)(BOOL state, NSError *_Nullable))resultCompletion;
- (void)dialActiveCustomBackground:(JLDialSourceModel *)model
                        Completion:(void (^)(BOOL state, NSError *_Nullable))resultCompletion;
- (void)dialResetCustomBackground:(void (^)(BOOL state, NSError *_Nullable))resultCompletion;
- (void)dialGetDial:(NSString *)path
     BackgroundInfo:(void (^)(JLDialSourceModel *_Nullable, NSError *_Nullable))resultCompletion;
```

AI 眼镜当前无表盘业务，保留给后续带显示能力的型号。

---

## 10.5 Flash 操作

`JLFlashOpMgr` 提供底层能力：

| 方法 | 用途 |
|------|------|
| `flashGetInfoMode:Result:` | Flash 信息 |
| `flashGetRemainingSpace:` | 剩余空间 |
| `flashGetFileInfo:` | 文件信息 |
| `flashGetResourceSpace:` | 资源空间 |
| `flashWriteData:Offset:Data:IsLast:Result:` | 写数据 |
| `flashInsertFile:...` | 插入文件 |
| `flashDeleteFile:...` | 删除文件 |
| `flashEraseData:...` | 擦除 |
| `flashRestoreSystem:` | 恢复系统 |
| `flashSetUpgradeFlag:` | 升级标记 |

一般通过 `JLDialUnitMgr` 封装调用，不建议业务层直接操作底层 Flash。

---

## 10.6 注意事项

1. **存储容量单位**：`mFlashSize` 为字节，展示前自行换算。
2. **剩余空间可能为 0**：设备未挂载/忙碌时先重试，不要直接展示 0。
3. **上传前检查空间**：不足时提前提示，避免传输中途失败。
4. **多设备隔离**：`JLDialUnitMgr` 绑定单个 `JL_ManagerM`，切换设备需重新创建。
5. **删除/格式化后清缓存**：与 `JL_FileManager` 的目录缓存分开清理。

---

## 10.7 相关文档

- 文件浏览：[08 文件浏览与录音同步](08-file-transfer.md)
- 设备能力：[03 设备信息与能力配置](03-device-info-config.md)
