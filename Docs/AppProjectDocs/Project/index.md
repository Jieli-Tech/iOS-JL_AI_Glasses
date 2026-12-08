# 项目接入指南

本节面向 **JL_AI_Glasses 主工程**，整理工程使用的 SDK 模块接口与业务落地流程。

- **SDK 版本**：杰理之家 SDK(iOS) 1.15.0
- **代码参考**：`JL_AI_Glasses` 主工程当前分支
- **说明**：Objective-C 方法名即头文件真实 selector；Swift 示例取自主工程现有调用，编译以实际提示为准。

> 文档只描述业务能力、App 侧调用方式与流程，不写命令码、原始数据帧格式与设备侧联动细节。

---

## 一、SDK 模块清单

| 模块 | 工程版本 | 引入方式 | 在本工程中的角色 | 文档 |
|------|----------|----------|------------------|------|
| **JL_BLEKit** | 1.14.1（SDK 字符串 `1.15.0_Beta`） | 子工程 `JL_BLEKit.xcodeproj` | 主链路：连接管理、设备信息、配置、AI 对话、录音、音视频、翻译、文件、大数据、设备设置 | [01](01-architecture.md) ~ [09](09-bigdata.md) |
| **JL_AdvParse** | 1.2.0 | 子工程 | 扫描阶段解析广播包，过滤 AI 眼镜设备 | [02](02-connection.md) |
| **JL_HashPair** | 1.0.3 | 子工程（JL_BLEKit 依赖） | 设备认证；App 侧通过 `JL_Assist.mAuthEnable` 间接使用 | [02](02-connection.md) |
| **JL_OTALib** | 2.5.0 | 子工程（JL_BLEKit 依赖） | 固件升级；当前主工程升级页仍为本地演示，未接真实 OTA | [12](12-ota.md) |
| **JLLogHelper** | 1.2 | 子工程 | 全工程日志输出与日志文件管理 | [13](13-logging.md) |
| **JLDialUnit** | 1.1.1 | 子工程 | 表盘/文件操作；主工程当前仅用于读取存储空间 | [10](10-dial-storage.md) |
| **JLAudioUnitKit** | 随 `Frameworks/` 提供 | XCFramework | Opus 编解码、PCM 播放、格式转换 | [11](11-media-toolkit.md) |
| **JLVideoTool** | 随 `Frameworks/` 提供 | XCFramework | 视频信息、缩略图、JPEG/H264 解码与转码 | [11](11-media-toolkit.md) |
| **JLBmpConvertKit** | 随子工程提供 | 子工程 | 已嵌入但当前业务未使用；保留给图片资源转换场景 | [11](11-media-toolkit.md) |

依赖关系：

```mermaid
flowchart LR
    Log[JLLogHelper] --> Adv[JL_AdvParse]
    Log --> Hash[JL_HashPair]
    Adv --> OTA[JL_OTALib]
    Hash --> OTA
    OTA --> Core[JL_BLEKit]
    Log --> Core
    Core --> Dial[JLDialUnit]
    Audio[JLAudioUnitKit]
    Video[JLVideoTool]
    Bmp[JLBmpConvertKit]
    Core --> App[JL_AI_Glasses]
    Audio --> App
    Video --> App
    Dial --> App
```

> 箭头方向：被依赖方 → 依赖方。

---

## 二、文档地图

| 编号 | 文档 | 内容 |
|------|------|------|
| 01 | [接入与架构](01-architecture.md) | 框架依赖、权限、两种蓝牙管理模式、主工程分层、初始化顺序 |
| 02 | [扫描、连接与认证](02-connection.md) | 广播过滤、`JL_EntityM`、`JL_Assist` 回调、认证、回连、多设备 |
| 03 | [设备信息与能力配置](03-device-info-config.md) | `JLModel_Device`、`JLDeviceConfig`、AI 眼镜能力位与 gating |
| 04 | [设备设置与控制](04-device-settings.md) | EQ、音量、系统时间、播放器、恢复出厂、查找设备 |
| 05 | [AI 对话与音频链路](05-ai-chat.md) | `JLAIChatManager` 状态机、`JLDevAudioManager`、Opus、文本/TTS 下发、拍照理解 |
| 06 | [实时翻译](06-translation.md) | `JLTranslationManager`、面对面翻译、同声翻译、音频回写 |
| 07 | [拍照、录像、录音与大文件回读](07-av-control.md) | `JLAVControlManager`、会话 ID、状态同步、资源回读、互斥规则 |
| 08 | [文件浏览与录音同步](08-file-transfer.md) | `JL_FileManager`、分页浏览、簇号下载、上传/删除/格式化、OPUS 落盘 |
| 09 | [大数据通道](09-bigdata.md) | `JL_BigDataManager`、数据类型、AI 文本/TTS 载荷、设备描述 |
| 10 | [表盘与存储空间](10-dial-storage.md) | `JLDialUnitMgr`、Flash 信息、剩余空间、表盘操作 |
| 11 | [音频与视频工具](11-media-toolkit.md) | `JLAudioUnitKit`、`JLVideoTool`、`JLBmpConvertKit` |
| 12 | [OTA 升级](12-ota.md) | `JL_OTALib` 接入、升级前置条件、单备份回连、当前工程状态 |
| 13 | [日志与调试](13-logging.md) | `JLLogHelper` 配置、日志文件、环境信息、排障入口 |
| 14 | [状态码与错误处理](14-status-errors.md) | 通用命令状态、连接状态、文件/大数据/录制/翻译错误 |

---

## 三、按任务阅读

| 任务 | 建议顺序 |
|------|----------|
| 新接入一台 AI 眼镜 | [01](01-architecture.md) → [02](02-connection.md) → [03](03-device-info-config.md) |
| 实现 AI 语音对话 | [05](05-ai-chat.md) → [09](09-bigdata.md) → [07](07-av-control.md) |
| 实现面对面/同声翻译 | [06](06-translation.md) → [11](11-media-toolkit.md) |
| 同步设备端录音/相册文件 | [08](08-file-transfer.md) → [10](10-dial-storage.md) → [11](11-media-toolkit.md) |
| 显示设备存储占用 | [03](03-device-info-config.md) → [10](10-dial-storage.md) |
| 接入固件升级 | [12](12-ota.md) → [02](02-connection.md) |
| 排查连接/命令失败 | [02](02-connection.md) → [14](14-status-errors.md) → [13](13-logging.md) |

---

## 四、文档范围

1. 本节覆盖 AI 眼镜的连接、设备配置、AI 对话、音视频、翻译、文件同步、OTA、日志与错误处理。
2. 通用功能模块接口见 `Development/function/`；独立工具库见 `resource/`。
3. 接口语义以模块头文件为准，业务规则以本节与主工程代码为准。
4. 不在文档中暴露协议命令码、参数取值与原始数据格式。

---

## 五、维护约定

- 修改模块接口后，同步更新对应章节。
- 新增能力优先补充现有文档，不重复建页。
- 文档只描述业务能力、App 侧调用方式与流程。
- 流程图统一使用 Mermaid。
- 新增文档需在本页的「文档地图」登记。

---

## 六、变更记录

| 日期 | 说明 |
|------|------|
| 2026-11-20 | 首版：整理 9 个 SDK 模块与项目接入文档，覆盖 AI 对话、音视频、翻译、文件同步、连接回连、OTA 接入方案 |
