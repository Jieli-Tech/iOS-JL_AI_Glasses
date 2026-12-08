# iOS-JL_AI_Glasses ![Tag](https://img.shields.io/badge/Tag-V1.0.0__SDK__V1.15.0-informational?style=plastic&logo=apple&labelColor=ffffff&color=informational&logoColor=blue) ![License](https://img.shields.io/badge/License-Apache%202.0-blue?style=plastic&labelColor=ffffff)

<div align="center">

**杰理 AI 眼镜 iOS App —— 基于 RCSP 协议的智能眼镜控制与 AI 能力参考实现**

[中文](./README.md) · [English](./README_en.md) · [工程接入文档](./Docs/AppProjectDocs/Project/index.md) · [SDK 文档](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md) · [版本历史](#八版本历史)

</div>

---

## 📋 目录

- [一、概述](#一概述)
- [二、运行环境](#二运行环境)
- [三、快速开始](#三快速开始)
- [四、工程结构](#四工程结构)
- [五、配置说明](#五配置说明)
- [六、调试技巧](#六调试技巧)
- [七、社区与支持](#七社区与支持)
- [八、版本历史](#八版本历史)
- [九、许可证](#九许可证)

---

## 一、概述

`iOS-JL_AI_Glasses` 是**珠海市杰理科技股份有限公司**提供的 **杰理 AI 眼镜 iOS App 参考工程**。App 使用杰理之家 SDK（iOS）中的 `JL_BLEKit`，基于 <strong style="color:red">RCSP 协议（远程控制系统协议）</strong>与眼镜通信，在完成蓝牙配对、设备控制、文件浏览等基础能力之外，接入了**火山引擎豆包大模型与语音技术**，实现 AI 对话、AI 翻译、AI 录音转写等云端能力。

本仓库既是可直接编译运行的完整 App，也是面向客户与二次开发者的接入示例：蓝牙链路、设备能力配置、音频编解码桥接、云端 AI 编排、本地数据落库均以源码形式提供。另附独立的 `AITranslateDemo` 工程，便于单独验证翻译与同声传译链路。

### 1.1 应用功能

| 模块 | 主要能力 | 代码入口 |
|------|----------|----------|
| **设备连接与管理** | 扫描过滤、配对认证、自动回连、单/多设备切换、连接状态与电量显示 | `Bluetooth/BleManager.swift`、`Bluetooth/BleDeviceNode.swift` |
| **眼镜控制与设置** | EQ 音效、音量、系统时间、播放器、恢复出厂、查找设备 | `Modules/Glasses/ViewModel/`、`Modules/Glasses/Views/` |
| **拍摄与交互设置** | 拍照、录像、录音与大文件回读；日程提醒（写入系统提醒事项）；手势设置界面 | `Modules/Glasses/`、`Modules/Glasses/Schedule/`、`Modules/Glasses/GestureSettings/` |
| **相册** | 设备媒体浏览、下载、图片/视频预览、保存到系统相册、删除与收藏 | `Modules/Album/`、`Bluetooth/DeviceFile/` |
| **AI 对话** | 设备触发对话、流式 ASR → LLM → TTS、多轮会话、拍照理解、Function Calling 设备控制 | `TransferHelper/ChatManager/`、`Modules/AI/AIChat/` |
| **AI 翻译** | 面对面翻译、同声传译、语言选择、译文回写设备或本机播报、翻译记录 | `Modules/Glasses/FaceToFaceTranslation/`、`Modules/Glasses/SimultaneousInterpretation/`、`TransferHelper/AST/` |
| **AI 录音** | 设备录音查询/下载/解码、流式或文件转写、字幕翻译、记录管理 | `Modules/AI/AIRecoder/`、`TransferHelper/Recognition/` |
| **账号与用户** | 手机号验证码/密码登录、注册、资料与头像、账号安全、意见反馈、体验改进计划 | `Modules/Login/`、`Modules/My/`、`Networks/CommunicateWithServer/` |
| **AI 鉴权** | 扫描 AI 认证二维码、凭证加密落盘、有效期校验与到期引导 | `Modules/QRCode/`、`TransferHelper/Credentials/` |
| **系统设置** | 设备信息、固件升级页面、关于与版本信息、日志入口 | `Modules/My/`、`Modules/Glasses/ViewModel/` |

> 部分能力依赖眼镜固件与设备能力位（如 AI 对话、AI 翻译、日程提醒、恢复出厂），App 会依据 `JLDeviceConfig` 上报的能力动态显示入口；配置未返回时按“放行 + 命令回包兜底”处理。

### 1.2 AI 能力与云端服务

| 能力 | 云服务 / 资源标识 | 说明 |
|------|-------------------|------|
| **大模型语音识别 ASR** | 火山语音 ASR（`volc.seedasr.sauc.duration`，`X-Api-Key`） | AI 对话上行识别 |
| **大模型对话 LLM** | 火山方舟 Responses API（`https://ark.cn-beijing.volces.com/api/v3`，模型 `doubao-seed-2-1-pro-260628`） | 多轮对话与 Function Calling |
| **语音合成 TTS** | 豆包语音合成（`seed-tts-1.0`，默认音色 `zh_female_cancan_mars_bigtts`） | 本机播放或编码后下发眼镜 |
| **同声传译 AST** | 火山同声传译（`volc.service_type.10053`，AppId + AccessToken） | 边说边译，返回源语言/译文字幕 |
| **机器翻译 MT** | 火山机器翻译（`volc.speech.mt`） | 已有文本（记录、字幕）翻译 |
| **图片理解** | 设备拍照/录像资源回读后交由对话链路处理 | 依赖设备拍照能力与 AI 对话能力位 |

所有云端凭证统一来自「AI 认证二维码」，集中收敛在 `TransferHelper/Credentials/TranslateKeyManager.swift`，有效期由 `Modules/QRCode/Services/AIAuthStore.swift` 判定；工程内**不内置默认密钥**。

---

## 二、运行环境

| 类别 | 要求 | 说明 |
|------|------|------|
| **操作系统** | iOS 15.0 及以上 | `IPHONEOS_DEPLOYMENT_TARGET = 15.0` |
| **开发工具** | Xcode 15.0 及以上 | 使用 `.xcworkspace` 打开工程 |
| **依赖安装** | CocoaPods 1.13 及以上 | **仓库不提交 `Pods/`，克隆后必须先执行 `pod install`**，详见 [3.2](#32-安装依赖必做第一次打开工程前必须执行) |
| **硬件要求** | 支持 RCSP 的杰理 AI 眼镜 | 需配套支持 AI 对话/翻译/录音的固件 |
| **包管理** | CocoaPods + 本地 framework / xcframework | `Podfile` 中 `platform :ios, '15.0'` |
| **SDK 版本** | 杰理之家 SDK（iOS）1.15.0 | `JL_BLEKit` 及相关子库由工程引用 |
| **开发语言** | Swift 为主，Objective-C SDK | UIKit + RxSwift + SnapKit |
| **网络** | 账号服务 + 火山引擎 | 登录、AI 鉴权与云端 AI 能力需要联网 |

> 蓝牙扫描、设备连接与 AI 拾音均需真机验证，模拟器无法完成蓝牙配对。

---

## 三、快速开始

### 3.1 获取源码

```bash
# 克隆仓库（如为私有仓库，请先配置 GitHub 访问凭据）
git clone https://github.com/Jieli-Tech/iOS-JL_AI_Glasses.git
cd iOS-JL_AI_Glasses
```

> 仓库地址：[https://github.com/Jieli-Tech/iOS-JL_AI_Glasses](https://github.com/Jieli-Tech/iOS-JL_AI_Glasses)

### 3.2 安装依赖（必做，第一次打开工程前必须执行）

> ⚠️ **本仓库不提交 `Pods/` 目录**（已在 `.gitignore` 中忽略）。因此克隆源码后**无法直接编译**，必须先执行 `pod install` 生成 `Pods/` 与 `JL_AI_Glasses.xcworkspace`，否则工程会因为找不到 `RxSwift`、`SnapKit`、`Alamofire` 等依赖而编译失败。

**前置检查**：确认本机已安装 CocoaPods（建议 1.13 及以上）：

```bash
pod --version
# 若提示 command not found，请先安装：
# sudo gem install cocoapods
# 或使用 Homebrew：brew install cocoapods
```

**执行安装**：

```bash
cd Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0
pod install
open JL_AI_Glasses.xcworkspace
```

> 💡 首次安装或依赖拉取缓慢时，先执行 `pod repo update` 更新本地索引；国内网络可考虑配置镜像源。
>
> `pod install` 成功后会自动生成 `JL_AI_Glasses.xcworkspace`，**之后请始终通过 `.xcworkspace` 打开工程**；直接打开 `.xcodeproj` 会丢失 `Pods/` 依赖，导致大量 `No such module` 报错。

**常见问题**：

| 现象 | 处理方式 |
|------|----------|
| `Podfile.lock` 与 `Podfile` 不一致 | 执行 `pod install --repo-update` 重新解析依赖 |
| 报 `The sandbox is not in sync with the Podfile.lock` | 关闭 Xcode，重新执行 `pod install` |
| 依赖已安装但仍提示 `No such module` | 确认打开的是 `.xcworkspace` 而非 `.xcodeproj`；必要时 `Product → Clean Build Folder` |
| 修改了 `Podfile` | 执行 `pod install`（不是 `pod update`），以保持版本锁定 |

### 3.3 依赖库说明

依赖分两类，来源不同，请注意区分：

| 类别 | 是否随仓库提供 | 获取方式 |
|------|----------------|----------|
| **CocoaPods 第三方库** | ❌ 不提供 `Pods/` | 执行 `pod install` 自动下载（见 [3.2](#32-安装依赖必做第一次打开工程前必须执行)） |
| **杰理核心库** | ✅ 已随仓库提供 | `Libs/` 与工程内 `Frameworks/`，无需额外下载 |

`Podfile` 引入的主要第三方库：

| 库 | 用途 |
|----|------|
| `RxSwift` / `RxCocoa` | 响应式绑定与状态驱动 |
| `SnapKit` | 自动布局 |
| `Alamofire` | 网络请求 |
| `Kingfisher` | 图片加载与缓存 |
| `FMDB` | 本地数据持久化 |
| `Starscream` | WebSocket（云端语音链路） |
| `ZIPFoundation` | 文件压缩/解压 |
| `R.swift` | 资源与本地化字符串类型安全引用 |
| `Toast-Swift` / `SVProgressHUD` / `BRPickerView` / `SwiftyAttributes` | 提示、选择器与富文本 |
| `SwiftProtobuf` | `AITranslateDemo` 的 AST protobuf 编解码 |

仓库根目录 `Libs/` 与工程内 `Frameworks/` 提供杰理核心库：

| 库 | 说明 |
|----|------|
| `JL_BLEKit.xcframework` | 主链路：连接管理、设备信息、配置、AI 对话、录音、音视频、翻译、文件与大数据通道 |
| `JL_AdvParse.xcframework` | 扫描阶段解析广播包，过滤 AI 眼镜设备 |
| `JL_HashPair.xcframework` | 设备认证（通过 `JL_Assist.mAuthEnable` 使用） |
| `JL_OTALib.xcframework` | 固件升级能力库（当前主工程升级页仍为本地演示，未接真实 OTA） |
| `JLLogHelper.xcframework` | 全局日志输出与日志文件管理 |
| `JLDialUnit.xcframework` | 表盘/文件操作，主工程当前仅用于读取存储空间 |
| `JLAudioUnitKit.xcframework` | Opus 编解码、PCM 播放与格式转换 |
| `JLVideoTool.xcframework` | 视频信息、缩略图、JPEG/H264 解码与转码 |
| `JLBmpConvertKit.xcframework` | 图片资源转换（当前业务未使用，保留备用） |

### 3.4 工程配置

- `Build Settings → Other Linker Flags` 添加 `-ObjC`：SDK 包含分类属性，缺失会导致运行时找不到方法；
- 所有动态库勾选 **Embed & Sign**；`JL_BLEKit`、`JLBmpConvertKit` 需要系统 `libz.tbd`；
- 蓝牙、麦克风、相机、相册、提醒事项等权限描述已配置在 `JL_AI_Glasses.xcodeproj` 的 Build Settings（`INFOPLIST_KEY_*`）中，详见 [5.2 权限配置](#52-权限配置)；
- `Info.plist` 已开启 `UIFileSharingEnabled`（便于导出日志）与 `NSAllowsArbitraryLoads`（开发环境网络访问）。

### 3.5 运行应用

1. 选择 `JL_AI_Glasses` scheme，连接真机后运行；
2. 首次启动授予蓝牙、麦克风等权限；
3. 在【眼镜】页搜索并配对设备，等待设备信息同步完成（状态 `isReady = true`）；
4. 首次使用 AI 功能时，按提示扫描 AI 认证二维码；
5. 如需单独调试翻译链路，可切换至 `AITranslateDemo` scheme；该 Target 的密钥在【设置】页写入 iOS Keychain，默认值为占位符，需先替换为您自己的凭证。

---

## 四、工程结构

```
iOS-JL_AI_Glasses/
├── Code/
│   └── JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/       # 源码工程根目录
│       ├── JL_AI_Glasses.xcworkspace                  # CocoaPods 工作空间（入口，pod install 生成）
│       ├── JL_AI_Glasses.xcodeproj                    # 主工程配置（权限、版本等）
│       ├── Podfile
│       ├── Podfile.lock                               # 依赖版本锁定（入库）
│       ├── Pods/                                      # 依赖目录（不入库，pod install 生成）
│       ├── JL_AI_Glasses/
│       │   ├── AppDelegate.swift / SceneDelegate.swift / MainViewController.swift
│       │   ├── Bluetooth/                             # 扫描、连接、认证、回连、设备节点
│       │   │   └── DeviceFile/                        # 设备文件浏览与下载
│       │   ├── Modules/                               # 业务界面层
│       │   │   ├── Glasses/                           # 眼镜控制、面对面/同声翻译、日程、手势
│       │   │   ├── AI/                                # AI 对话、AI 录音、翻译记录
│       │   │   ├── Album/                             # 相册与媒体预览
│       │   │   ├── Login/ My/ QRCode/ LaunchScreen/
│       │   ├── TransferHelper/                        # 云端 AI 编排
│       │   │   ├── ChatManager/                       # ASR / LLM / TTS 管线与 Function Calling
│       │   │   ├── AST/ ASR/ Recognition/             # 同传、识别与转写
│       │   │   ├── Credentials/                       # AI 凭证集中管理
│       │   │   ├── Models/ Helpers/
│       │   ├── Networks/CommunicateWithServer/        # 账号服务与 API
│       │   ├── DataBase/                              # 设备历史、会话与记录
│       │   ├── FileManager/                           # 本地文件与目录
│       │   ├── Basics/                                # 权限、通用视图与 Helper
│       │   ├── Tools/                                 # 通用工具
│       │   └── Sources/                               # 资源、图片与多语言（en / zh-Hans / en-GB）
│       ├── AITranslateDemo/                           # 独立 SwiftUI 翻译验证工程
│       │   ├── Services/Translation/                  # AST / 机翻 / TTS / 字幕桥接
│       │   ├── Services/Audio/ PCMRecorder/
│       │   ├── ViewModels/ Views/ Models/ Security/
│       ├── Frameworks/                                # 工程内嵌 XCFramework
│       ├── Documents/                                 # JL_BLEKit SDK 开发文档（中文）
│       └── JL_AI_GlassesTests/、JL_AI_GlassesUITests/、AITranslateDemoTests/
├── Docs/
│   ├── AppProjectDocs/Project/                        # 主工程接入与业务流程文档（中文）
│   └── Document/                                      # SDK 静态站点（HTML）
├── Libs/                                              # 核心库对外分发副本
├── README.md                                          # 本文档（中文）
└── README_en.md                                       # English
```

### 4.1 分层设计

工程采用**外部蓝牙管理 + 业务分层**的组织方式：

```mermaid
flowchart LR
    CB[CBCentralManager] -->|发现/连接/回调| BM[BleManager]
    BM -->|设备节点| Node[BleDeviceNode]
    Node --> Assist[JL_Assist]
    Assist --> Mgr[JL_ManagerM]
    Mgr --> Biz[各业务 Manager]
    Mgr -->|回包/通知| Assist
    Assist --> Node
    Node --> BM
    BM --> UI[RxSwift / UI]
```

- **连接层**（`Bluetooth/`）：App 自行管理 `CBCentralManager`，`JL_Assist` 负责把 CoreBluetooth 的服务发现、读写、通知与断开事件转成 SDK 内部事件；
- **设备能力层**（`Modules/Glasses/ViewModel/`）：设备初始化、录音/录像服务、存储与设置状态；
- **对话编排层**（`TransferHelper/ChatManager/`）：设备事件桥接、ASR/LLM/TTS 管线与 Function Calling；
- **翻译层**（`Modules/Glasses/FaceToFaceTranslation/`、`SimultaneousInterpretation/`、`TransferHelper/AST/`）；
- **媒体层**（`Modules/Album/`、`Bluetooth/DeviceFile/`）：文件回读、OPUS 解码与播放；
- **数据层**（`DataBase/`）：设备历史、会话与翻译记录；
- **展示层**（`Modules/`、`Basics/`）：UIKit + RxSwift + SnapKit。

> 认证成功并不等于设备就绪：只有 `cmdTargetFeatureResult` 与 `cmdGetSystemInfo(.COMMON)` 都成功后，节点才标记为 `isReady` 并创建设备级 AI 会话。详见 [01 接入与架构](./Docs/AppProjectDocs/Project/01-architecture.md)。

### 4.2 关键数据链路

| 功能 | 链路 |
|------|------|
| **AI 对话** | 设备拾音 → Opus 上传 → `JLOpusDecoder` → 云端 ASR → LLM（含 Function Calling）→ 文本大数据下发 + TTS → Opus 编码下发设备或本地播放 |
| **AI 翻译** | 手机/设备麦克风 → AST 流式识别与翻译 → 字幕回写 → TTS 本机播报或译文下发设备 → 记录落库 |
| **AI 录音** | 设备录音文件 → `JL_FileManager` 下载 → OPUS 解码 → 本地落盘 → ASR（流式/文件）转写 → 字幕翻译与记录 |
| **相册与文件** | 设备媒体文件 ↔ 手机存储：分页浏览、按簇号下载、图片/视频预览、保存到系统相册 |

### 4.3 业务文档

`Docs/AppProjectDocs/Project/` 提供主工程接入与业务流程文档：

| 文档 | 说明 |
|------|------|
| [index.md](./Docs/AppProjectDocs/Project/index.md) | 文档地图、SDK 模块清单与按任务阅读指引 |
| [01-architecture.md](./Docs/AppProjectDocs/Project/01-architecture.md) | 接入与架构：权限、链接参数、蓝牙管理模式、初始化顺序、分层 |
| [02-connection.md](./Docs/AppProjectDocs/Project/02-connection.md) | 扫描、连接、认证、回连与多设备 |
| [03-device-info-config.md](./Docs/AppProjectDocs/Project/03-device-info-config.md) | 设备信息与 `JLDeviceConfig` 能力位 |
| [04-device-settings.md](./Docs/AppProjectDocs/Project/04-device-settings.md) | 设备设置与控制（EQ、音量、时间、播放器等） |
| [05-ai-chat.md](./Docs/AppProjectDocs/Project/05-ai-chat.md) | AI 对话与音频链路：状态机、Opus、文本/TTS 下发、拍照理解 |
| [06-translation.md](./Docs/AppProjectDocs/Project/06-translation.md) | 面对面翻译与同声传译 |
| [07-av-control.md](./Docs/AppProjectDocs/Project/07-av-control.md) | 拍照、录像、录音与大文件回读 |
| [08-file-transfer.md](./Docs/AppProjectDocs/Project/08-file-transfer.md) | 文件浏览与录音同步 |
| [09-bigdata.md](./Docs/AppProjectDocs/Project/09-bigdata.md) | 大数据通道与 AI 载荷 |
| [10-dial-storage.md](./Docs/AppProjectDocs/Project/10-dial-storage.md) | 表盘与存储空间 |
| [11-media-toolkit.md](./Docs/AppProjectDocs/Project/11-media-toolkit.md) | 音频与视频工具 |
| [12-ota.md](./Docs/AppProjectDocs/Project/12-ota.md) | OTA 升级接入方案与当前工程状态 |
| [13-logging.md](./Docs/AppProjectDocs/Project/13-logging.md) | 日志与调试 |
| [14-status-errors.md](./Docs/AppProjectDocs/Project/14-status-errors.md) | 状态码与错误处理 |

SDK 模块接口文档见 [Code/.../Documents/index.md](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md)。

---

## 五、配置说明

### 5.1 蓝牙接入配置

主工程使用**外部蓝牙管理**模式（App 自己的 `CBCentralManager` + `JL_Assist`），而不使用 SDK 的 `JL_BLEMultiple`，以便按广播包过滤眼镜、处理系统级回连并维护每台设备独立的会话。

`JL_Assist` 默认通道，设备固件未定制时无需赋值：

| 属性 | 默认值 | 用途 |
|------|--------|------|
| `mService` | `AE00` | 主服务 |
| `mRcsp_W` | `AE01` | 命令写 |
| `mRcsp_R` | `AE02` | 命令通知 |
| `mStreamWrite` | `AE03` | 流数据写 |
| `mStreamNotify` | `AE04` | 流数据通知 |
| `mAuthEnable` | `true` | 开启设备认证（需与固件一致） |

> 固件若修改了 UUID，需在创建 `JL_Assist` 后重新赋值；其他初始化要点见 [01 接入与架构](./Docs/AppProjectDocs/Project/01-architecture.md)。

### 5.2 权限配置

权限描述以 `JL_AI_Glasses.xcodeproj` 中的 Build Settings 为准：

| 权限 Key | 用途 |
|----------|------|
| `NSBluetoothAlwaysUsageDescription` / `NSBluetoothPeripheralUsageDescription` | 扫描、配对与连接眼镜（"用于配对连接眼镜"） |
| `NSMicrophoneUsageDescription` | AI 对话、语音翻译与意见反馈视频录制 |
| `NSCameraUsageDescription` | 拍摄头像、反馈图片/视频及扫描 AI 认证二维码 |
| `NSPhotoLibraryUsageDescription` / `NSPhotoLibraryAddUsageDescription` | 选择头像/反馈图片，保存图片和视频到系统相册 |
| `NSRemindersUsageDescription` / `NSRemindersFullAccessUsageDescription` | 同步 AI 生成的日程到系统提醒事项 |
| `UIFileSharingEnabled` | 通过文件共享导出日志文件 |

### 5.3 AI 服务鉴权

AI 功能统一读取「AI 认证二维码」导入的凭证，**扫码入库后 7 天过期**，并与二维码自带有效期取更早者；过期或解密失败会清理本地文件并提示重新扫码，不会回退到内置 Key。凭证以 AES-256-GCM 加密存放于沙盒 `Application Support/AIAuth/ai_auth.enc`。

| 凭证 | 覆盖能力 | 关键字段 |
|------|----------|----------|
| **语音侧凭证**（`X-Api-Key`） | ASR、TTS | `apiKey` + `resourceId`（`volc.seedasr.sauc.duration` / `seed-tts-1.0`） |
| **同传凭证**（旧版 AppId + AccessToken） | 同声传译、机器翻译 | `appId` + `accessToken` + `resourceId`（`volc.service_type.10053` / `volc.speech.mt`） |
| **方舟凭证**（`Authorization: Bearer`） | LLM 对话、Function Calling | `apiKey` + 固定接入点与模型名 |

- 代码入口：`TransferHelper/Credentials/TranslateKeyManager.swift`；
- 存储与有效期：`Modules/QRCode/Services/AIAuthStore.swift`；
- 扫码入口：`Modules/QRCode/`；
- `AITranslateDemo` 为独立验证工程，凭证走 iOS Keychain（`Security/KeyAuthManager.swift`），默认值为占位符，需要在【设置】页填入自有凭证。

### 5.4 功能与模式开关

| 开关 / 配置 | 默认值 | 说明 |
|-------------|--------|------|
| `BleManager.isSingleDeviceMode` | `true` | 单设备模式；切换为多设备时最多支持 5 台，每台设备独立 `JL_Assist` / `ChatManager` |
| `JLLogManager.setMaxLogFileCount(20)` | 20 | 日志文件轮转保留份数，范围 1~20 |
| `JLAIChatConfig.ttsToDevice` | 按设备协商 | `true` 由眼镜播放 TTS，`false` 由 App 本地播放 |
| `JLDeviceConfig` 能力位 | 设备上报 | 控制 AI 对话/翻译等入口是否显示；配置未返回时放行，由命令回包兜底 |

---

## 六、调试技巧

### 6.1 日志

工程统一使用 `JLLogManager`（禁止 `print()`），日志同时输出到控制台与沙盒 `Documents` 目录：

```swift
JLLogManager.logLevel(.DEBUG, content: "连接成功 uuid=\(uuid)")
JLLogManager.logLevel(.INFO, content: "设备已就绪")
JLLogManager.logLevel(.ERROR, content: "认证失败")
```

- App 启动时调用 `JLLogManager.setMaxLogFileCount(20)`，每次启动新建带时间戳的 `JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt`，超过 20 份自动删除最旧文件；
- 可通过 Xcode Console 或「文件共享」取出沙盒 `Documents` 中的日志文件。

### 6.2 常用过滤

| 场景 | 建议过滤关键字 |
|------|----------------|
| 连接与认证 | `BleManager`、`JL_Assist`、`认证`、`[AIAuthStore]` |
| AI 凭证 | `[TranslateKey]`、扫码失败、过期提示 |
| AI 对话 | `ChatManager`、`ASR`、`LLM`、`TTS` |
| 翻译 | `AST`、`Simul`、`Translation` |
| 文件与录音 | `JL_FileManager`、`Record`、`OPUS` |

### 6.3 排查资料

| 场景 | 建议 |
|------|------|
| 蓝牙扫不到设备 / 假连接 | 确认真机蓝牙与权限、设备是否在广播；查看 [02 连接](./Docs/AppProjectDocs/Project/02-connection.md) 与 [14 状态码](./Docs/AppProjectDocs/Project/14-status-errors.md) |
| AI 功能提示无凭证 | 确认二维码是否过期（7 天）、是否包含语音侧与方舟凭证；查看 [TranslateKeyManager.swift](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/JL_AI_Glasses/TransferHelper/Credentials/TranslateKeyManager.swift) |
| AI 对话无应答 / 识别异常 | 确认设备处于 `isReady`、未在录音/录像（麦克风互斥）；查看 [05 AI 对话](./Docs/AppProjectDocs/Project/05-ai-chat.md) |
| 翻译无字幕或无法下发 | 确认设备翻译能力位、同传凭证与音频会话；查看 [06 翻译](./Docs/AppProjectDocs/Project/06-translation.md) |
| 录音/相册文件同步失败 | 确认设备文件可读、手机剩余空间充足；查看 [08 文件传输](./Docs/AppProjectDocs/Project/08-file-transfer.md) |
| 日志缺失或需要排障附件 | 查看 [13 日志与调试](./Docs/AppProjectDocs/Project/13-logging.md)，使用 `JLLogManager.collectLog:` 导出 |

---

## 七、社区与支持

### 7.1 技术交流

| 平台 | 联系方式 | 说明 |
|------|----------|------|
| **代码仓库** | [GitHub · Jieli-Tech/iOS-JL_AI_Glasses](https://github.com/Jieli-Tech/iOS-JL_AI_Glasses) | 源码、Issue 与版本更新 |
| **官方网站** | [杰理科技](https://www.zh-jieli.com/) | 公司与合作信息 |
| **App 内反馈** | 【我的】→【意见反馈】 | 提交问题、截图与日志 |
| **文档中心** | [doc.zh-jieli.com](https://doc.zh-jieli.com/) | 杰理各平台开发文档 |

### 7.2 资源链接

| 资源 | 位置 |
|------|------|
| 📖 **主工程接入文档** | [Docs/AppProjectDocs/Project/index.md](./Docs/AppProjectDocs/Project/index.md) |
| 📖 **SDK 开发文档** | [Code/.../Documents/index.md](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md) |
| 📖 **SDK 静态站点** | [Docs/Document/index.html](./Docs/Document/index.html) |
| 📚 **核心库** | [Libs/](./Libs/) |
| 🐛 **问题反馈** | App 内【我的】→【意见反馈】 |

---

## 八、版本历史

| 版本 | 日期 | 修改记录 |
|------|------|----------|
| 1.0.0 | 2026/12/08 | 文档首版：<br />1. 补充中英文工程说明（概述、运行环境、快速开始、工程结构、配置、调试）<br />2. 梳理 SDK 模块与 CocoaPods 依赖<br />3. 整理 AI 鉴权与云端能力入口<br />4. 汇总工程接入文档与排障指引 |

---

## 九、许可证

本项目基于 **Apache License 2.0** 开源发布，完整协议文本见仓库根目录 [LICENSE](./LICENSE)。

```
Copyright 2026 Zhuhai Jieli Technology Co., Ltd.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
```

简要说明：

- ✅ 允许商用、修改、分发、私人使用，并可附加专利授权；
- 📌 分发时需保留版权声明、许可证副本，修改过的文件需标注改动；
- 📌 需在分发物中保留 `NOTICE` 文件（若存在）；
- ❌ 不提供任何担保，作者不承担因使用产生的连带责任；
- ❌ 不授予杰理科技商标、商号的使用权。

> 仓库内的 `Libs/`、`Frameworks/` 为杰理科技提供的 SDK 二进制分发库，其使用仍受杰理 SDK 授权条款约束；第三方 CocoaPods 依赖遵循各自许可证。

<div align="center">
<strong>© 珠海市杰理科技股份有限公司</strong>
</div>
