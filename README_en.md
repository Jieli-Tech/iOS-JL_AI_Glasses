# iOS-JL_AI_Glasses ![Tag](https://img.shields.io/badge/Tag-V1.0.0__SDK__V1.15.0-informational?style=plastic&logo=apple&labelColor=ffffff&color=informational&logoColor=blue) ![License](https://img.shields.io/badge/License-Apache%202.0-blue?style=plastic&labelColor=ffffff)

<div align="center">

**Jieli AI Glasses for iOS — A reference app for smart-glasses control and AI capabilities over the RCSP protocol**

[中文](./README.md) · [English](./README_en.md) · [Integration Guide](./Docs/AppProjectDocs/Project/index.md) · [SDK Docs](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md) · [Version History](#8-version-history)

</div>

---

## 📋 Table of Contents

- [1. Overview](#1-overview)
- [2. Requirements](#2-requirements)
- [3. Quick Start](#3-quick-start)
- [4. Project Structure](#4-project-structure)
- [5. Configuration](#5-configuration)
- [6. Debugging](#6-debugging)
- [7. Community and Support](#7-community-and-support)
- [8. Version History](#8-version-history)
- [9. License](#9-license)

---

## 1. Overview

`iOS-JL_AI_Glasses` is the **iOS reference app for Jieli AI Glasses** provided by **Zhuhai Jieli Technology Co., Ltd.** The app uses `JL_BLEKit` from the Jieli Home SDK (iOS) and communicates with the glasses over the <strong style="color:red">RCSP protocol (Remote Control System Protocol)</strong>. On top of Bluetooth pairing, device control and media browsing, it integrates **Volcengine Doubao LLM and speech services** for AI chat, AI translation and AI recording transcription.

This repository is both a fully buildable app and an integration example for customers and third-party developers: the Bluetooth link, device capability configuration, audio codec bridging, cloud AI orchestration and local persistence are all provided as source code. A standalone `AITranslateDemo` target is also included for validating the translation and simultaneous-interpretation pipeline in isolation.

### 1.1 App Features

| Module | Capabilities | Code entry |
|--------|--------------|------------|
| **Device connection & management** | Scan filtering, pairing/authentication, auto-reconnect, single/multi-device switching, connection status and battery level | `Bluetooth/BleManager.swift`, `Bluetooth/BleDeviceNode.swift` |
| **Glasses control & settings** | EQ modes, volume, system time, player, factory reset, find device | `Modules/Glasses/ViewModel/`, `Modules/Glasses/Views/` |
| **Capture & interaction settings** | Photo, video and audio recording with large-file readback; schedule reminders (system reminders); gesture settings UI | `Modules/Glasses/`, `Modules/Glasses/Schedule/`, `Modules/Glasses/GestureSettings/` |
| **Album** | Browse device media, download, photo/video preview, save to Photos, delete and favorite | `Modules/Album/`, `Bluetooth/DeviceFile/` |
| **AI chat** | Device-triggered chat, streaming ASR → LLM → TTS, multi-turn sessions, image understanding, Function Calling for device control | `TransferHelper/ChatManager/`, `Modules/AI/AIChat/` |
| **AI translation** | Face-to-face translation, simultaneous interpretation, language selection, subtitles written back to the glasses or played locally, history | `Modules/Glasses/FaceToFaceTranslation/`, `Modules/Glasses/SimultaneousInterpretation/`, `TransferHelper/AST/` |
| **AI recording** | Query/download/decode device recordings, streaming or file-based transcription, subtitle translation, record management | `Modules/AI/AIRecoder/`, `TransferHelper/Recognition/` |
| **Account & user** | Phone code/password login, registration, profile and avatar, account security, feedback, experience-improvement plan | `Modules/Login/`, `Modules/My/`, `Networks/CommunicateWithServer/` |
| **AI authentication** | Scan the AI auth QR code, encrypted credential storage, validity checks and renewal prompts | `Modules/QRCode/`, `TransferHelper/Credentials/` |
| **System settings** | Device info, firmware upgrade screen, about/version info, log entry | `Modules/My/`, `Modules/Glasses/ViewModel/` |

> Some capabilities depend on the glasses firmware and device capability bits (for example AI chat, AI translation, schedule reminders and factory reset). Entrances are shown dynamically based on `JLDeviceConfig`; when the configuration has not arrived yet, the app allows the action and falls back to the command response.

### 1.2 AI Capabilities and Cloud Services

| Capability | Cloud service / resource ID | Notes |
|------------|-----------------------------|-------|
| **LLM-based ASR** | Volcengine Speech ASR (`volc.seedasr.sauc.duration`, `X-Api-Key`) | Upstream speech recognition for AI chat |
| **LLM chat** | Volcengine Ark Responses API (`https://ark.cn-beijing.volces.com/api/v3`, model `doubao-seed-2-1-pro-260628`) | Multi-turn chat and Function Calling |
| **TTS** | Doubao TTS (`seed-tts-1.0`, default voice `zh_female_cancan_mars_bigtts`) | Local playback or encoded and sent to the glasses |
| **Simultaneous interpretation (AST)** | Volcengine AST (`volc.service_type.10053`, AppId + AccessToken) | Translate while speaking; returns source and target subtitles |
| **Machine translation (MT)** | Volcengine MT (`volc.speech.mt`) | Translate existing text such as records and subtitles |
| **Image understanding** | Captured photo/video readback passed to the chat pipeline | Requires device capture and AI-chat capabilities |

All cloud credentials come from the **AI auth QR code** and are centralized in `TransferHelper/Credentials/TranslateKeyManager.swift`. Validity is checked by `Modules/QRCode/Services/AIAuthStore.swift`. **No default keys are compiled into the app.**

---

## 2. Requirements

| Item | Requirement | Notes |
|------|-------------|-------|
| **OS** | iOS 15.0 or later | `IPHONEOS_DEPLOYMENT_TARGET = 15.0` |
| **Toolchain** | Xcode 15.0 or later | Open the project via `.xcworkspace` |
| **Dependency install** | CocoaPods 1.13 or later | **`Pods/` is not committed, so run `pod install` first after cloning**; see [3.2](#32-install-dependencies-required-before-first-opening-the-project) |
| **Hardware** | Jieli AI glasses with RCSP support | Matching firmware with AI chat/translation/recording capabilities |
| **Dependency management** | CocoaPods + local frameworks / xcframeworks | `platform :ios, '15.0'` in the `Podfile` |
| **SDK version** | Jieli Home SDK (iOS) 1.15.0 | `JL_BLEKit` and companion libraries are referenced by the project |
| **Languages** | Swift (main app), Objective-C (SDK) | UIKit + RxSwift + SnapKit |
| **Network** | Account service + Volcengine | Login, AI authentication and cloud AI features require internet access |

> Bluetooth scans, device connections and AI audio capture must be verified on a real device; the simulator cannot pair over Bluetooth.

---

## 3. Quick Start

### 3.1 Get the Source

```bash
# Clone the repository (configure GitHub credentials first if it is private)
git clone https://github.com/Jieli-Tech/iOS-JL_AI_Glasses.git
cd iOS-JL_AI_Glasses
```

> Repository: [https://github.com/Jieli-Tech/iOS-JL_AI_Glasses](https://github.com/Jieli-Tech/iOS-JL_AI_Glasses)

### 3.2 Install Dependencies (Required Before First Opening the Project)

> ⚠️ **This repository does not commit the `Pods/` directory** (it is listed in `.gitignore`). After cloning you therefore **cannot build the project directly**. You must run `pod install` first to generate `Pods/` and `JL_AI_Glasses.xcworkspace`; otherwise the build fails because `RxSwift`, `SnapKit`, `Alamofire` and other dependencies cannot be found.

**Pre-check**: make sure CocoaPods is installed (1.13 or later recommended):

```bash
pod --version
# If it reports "command not found", install it first:
# sudo gem install cocoapods
# or with Homebrew: brew install cocoapods
```

**Run the install**:

```bash
cd Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0
pod install
open JL_AI_Glasses.xcworkspace
```

> 💡 On first install, or if dependency fetching is slow, run `pod repo update` to refresh the local index; a mirror source may help on restricted networks.
>
> A successful `pod install` generates `JL_AI_Glasses.xcworkspace` automatically. **Always open the project through `.xcworkspace` afterwards**; opening `.xcodeproj` directly drops the `Pods/` dependencies and produces many `No such module` errors.

**Troubleshooting**:

| Symptom | Resolution |
|---------|------------|
| `Podfile.lock` out of sync with `Podfile` | Run `pod install --repo-update` to re-resolve dependencies |
| `The sandbox is not in sync with the Podfile.lock` | Quit Xcode and run `pod install` again |
| Dependencies installed but `No such module` persists | Confirm you opened `.xcworkspace`, not `.xcodeproj`; run `Product → Clean Build Folder` if needed |
| You edited the `Podfile` | Run `pod install` (not `pod update`) to keep versions pinned |

### 3.3 Dependencies

Dependencies come from two different sources; note the distinction:

| Category | Provided by the repo | How to obtain |
|----------|----------------------|---------------|
| **CocoaPods third-party libraries** | ❌ No `Pods/` included | Downloaded automatically by `pod install` (see [3.2](#32-install-dependencies-required-before-first-opening-the-project)) |
| **Jieli core libraries** | ✅ Included in the repo | Already in `Libs/` and the project's `Frameworks/`; no download needed |

Main CocoaPods dependencies:

| Pod | Purpose |
|-----|---------|
| `RxSwift` / `RxCocoa` | Reactive bindings and state driving |
| `SnapKit` | Auto Layout |
| `Alamofire` | Networking |
| `Kingfisher` | Image loading and caching |
| `FMDB` | Local persistence |
| `Starscream` | WebSocket for cloud speech services |
| `ZIPFoundation` | Archive compression/extraction |
| `R.swift` | Type-safe resources and localized strings |
| `Toast-Swift`, `SVProgressHUD`, `BRPickerView`, `SwiftyAttributes` | HUDs, pickers and attributed text |
| `SwiftProtobuf` | AST protobuf encoding/decoding in `AITranslateDemo` |

Jieli core libraries are provided in `Libs/` at the repository root and in `Frameworks/` inside the project:

| Library | Purpose |
|---------|---------|
| `JL_BLEKit.xcframework` | Core link: connection management, device info, configuration, AI chat, recording, AV, translation, files and big-data channel |
| `JL_AdvParse.xcframework` | Parse advertisement packets and filter AI glasses during scanning |
| `JL_HashPair.xcframework` | Device authentication (used via `JL_Assist.mAuthEnable`) |
| `JL_OTALib.xcframework` | Firmware upgrade library (the current app screen is a local demo; real OTA is not yet wired up) |
| `JLLogHelper.xcframework` | Global logging and log-file management |
| `JLDialUnit.xcframework` | Dial/file operations; currently used only to read free storage |
| `JLAudioUnitKit.xcframework` | Opus codec, PCM playback and format conversion |
| `JLVideoTool.xcframework` | Video metadata, thumbnails, JPEG/H264 decoding and transcoding |
| `JLBmpConvertKit.xcframework` | Image conversion (unused by current features, kept for future use) |

### 3.4 Project Configuration

- Add `-ObjC` to **Build Settings → Other Linker Flags**: the SDK contains category properties, and omitting this flag causes runtime "method not found" errors;
- Set every dynamic library to **Embed & Sign**; `JL_BLEKit` and `JLBmpConvertKit` also need the system `libz.tbd`;
- Bluetooth, microphone, camera, Photos and reminders usage descriptions are configured in `JL_AI_Glasses.xcodeproj` Build Settings (`INFOPLIST_KEY_*`); see [5.2 Permissions](#52-permissions);
- `Info.plist` enables `UIFileSharingEnabled` (for log export) and `NSAllowsArbitraryLoads` (development network access).

### 3.5 Run the App

1. Select the `JL_AI_Glasses` scheme and run on a real device;
2. Grant Bluetooth and microphone permissions on first launch;
3. On the **Glasses** tab, scan and pair a device, then wait for device info synchronization (`isReady = true`);
4. On first use of an AI feature, scan the AI auth QR code when prompted;
5. To debug translation alone, switch to the `AITranslateDemo` scheme. That target stores credentials in the iOS Keychain via its **Settings** screen; the defaults are placeholders, so replace them with your own credentials first.

---

## 4. Project Structure

```
iOS-JL_AI_Glasses/
├── Code/
│   └── JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/       # Source project root
│       ├── JL_AI_Glasses.xcworkspace                  # CocoaPods workspace (entry, generated by pod install)
│       ├── JL_AI_Glasses.xcodeproj                    # Project settings (permissions, versions, ...)
│       ├── Podfile
│       ├── Podfile.lock                               # Locked dependency versions (committed)
│       ├── Pods/                                      # Dependencies (not committed, generated by pod install)
│       ├── JL_AI_Glasses/
│       │   ├── AppDelegate.swift / SceneDelegate.swift / MainViewController.swift
│       │   ├── Bluetooth/                             # Scan, connect, auth, reconnect, device nodes
│       │   │   └── DeviceFile/                        # Device file browsing and download
│       │   ├── Modules/                               # Feature/UI layer
│       │   │   ├── Glasses/                           # Control, face-to-face & simultaneous translation, schedule, gestures
│       │   │   ├── AI/                                # AI chat, AI recording, translation history
│       │   │   ├── Album/                             # Album and media preview
│       │   │   ├── Login/ My/ QRCode/ LaunchScreen/
│       │   ├── TransferHelper/                        # Cloud AI orchestration
│       │   │   ├── ChatManager/                       # ASR / LLM / TTS pipeline and Function Calling
│       │   │   ├── AST/ ASR/ Recognition/             # Interpretation, recognition and transcription
│       │   │   ├── Credentials/                       # Centralized AI credentials
│       │   │   ├── Models/ Helpers/
│       │   ├── Networks/CommunicateWithServer/        # Account service and APIs
│       │   ├── DataBase/                              # Device history, sessions and records
│       │   ├── FileManager/                           # Local files and directories
│       │   ├── Basics/                                # Permissions, common views and helpers
│       │   ├── Tools/                                 # Utilities
│       │   └── Sources/                               # Assets and localization (en / zh-Hans / en-GB)
│       ├── AITranslateDemo/                           # Standalone SwiftUI translation test app
│       │   ├── Services/Translation/                  # AST / MT / TTS / subtitle bridge
│       │   ├── Services/Audio/ PCMRecorder/
│       │   ├── ViewModels/ Views/ Models/ Security/
│       ├── Frameworks/                                # Embedded XCFrameworks
│       ├── Documents/                                 # JL_BLEKit SDK docs (Chinese)
│       └── JL_AI_GlassesTests/、JL_AI_GlassesUITests/、AITranslateDemoTests/
├── Docs/
│   ├── AppProjectDocs/Project/                        # App integration and flow docs (Chinese)
│   └── Document/                                      # SDK HTML site
├── Libs/                                              # Distribution copies of core libraries
├── README.md                                          # This document (Chinese)
└── README_en.md                                       # English version
```

### 4.1 Layering

The app uses **external Bluetooth management** plus a business-oriented layer structure:

```mermaid
flowchart LR
    CB[CBCentralManager] -->|discover/connect/callbacks| BM[BleManager]
    BM -->|device node| Node[BleDeviceNode]
    Node --> Assist[JL_Assist]
    Assist --> Mgr[JL_ManagerM]
    Mgr --> Biz[Feature managers]
    Mgr -->|responses/notifications| Assist
    Assist --> Node
    Node --> BM
    BM --> UI[RxSwift / UI]
```

- **Connection layer** (`Bluetooth/`): the app owns `CBCentralManager`; `JL_Assist` translates CoreBluetooth service discovery, reads/writes, notifications and disconnections into SDK events;
- **Device capability layer** (`Modules/Glasses/ViewModel/`): device initialization, recording services, storage and settings state;
- **Chat orchestration layer** (`TransferHelper/ChatManager/`): device event bridging, ASR/LLM/TTS pipeline and Function Calling;
- **Translation layer** (`Modules/Glasses/FaceToFaceTranslation/`, `SimultaneousInterpretation/`, `TransferHelper/AST/`);
- **Media layer** (`Modules/Album/`, `Bluetooth/DeviceFile/`): file readback, OPUS decoding and playback;
- **Data layer** (`DataBase/`): device history, sessions and translation records;
- **UI layer** (`Modules/`, `Basics/`): UIKit + RxSwift + SnapKit.

> Successful authentication does **not** mean the device is ready: a node is marked `isReady` and its device-level AI session created only after both `cmdTargetFeatureResult` and `cmdGetSystemInfo(.COMMON)` succeed. See [01 Architecture](./Docs/AppProjectDocs/Project/01-architecture.md).

### 4.2 Key Data Flows

| Feature | Flow |
|---------|------|
| **AI chat** | Device capture → Opus upload → `JLOpusDecoder` → cloud ASR → LLM (with Function Calling) → text via big-data channel + TTS → Opus-encoded audio sent to the glasses or played locally |
| **AI translation** | Phone/device microphone → AST streaming recognition and translation → subtitles written back → TTS played locally or translated text sent to the glasses → record persisted |
| **AI recording** | Device recording file → `JL_FileManager` download → OPUS decoding → local storage → ASR (streaming or file) transcription → subtitle translation and records |
| **Album & files** | Device media files ↔ phone storage: paged browsing, download by cluster number, photo/video preview, save to Photos |

### 4.3 Integration Documents

`Docs/AppProjectDocs/Project/` contains app integration and business-flow documentation:

| Document | Description |
|----------|-------------|
| [index.md](./Docs/AppProjectDocs/Project/index.md) | Document map, SDK module list and task-based reading guide |
| [01-architecture.md](./Docs/AppProjectDocs/Project/01-architecture.md) | Integration and architecture: permissions, linker flags, Bluetooth modes, init sequence, layering |
| [02-connection.md](./Docs/AppProjectDocs/Project/02-connection.md) | Scanning, connection, authentication, reconnect and multi-device |
| [03-device-info-config.md](./Docs/AppProjectDocs/Project/03-device-info-config.md) | Device info and `JLDeviceConfig` capability bits |
| [04-device-settings.md](./Docs/AppProjectDocs/Project/04-device-settings.md) | Device settings and control (EQ, volume, time, player, ...) |
| [05-ai-chat.md](./Docs/AppProjectDocs/Project/05-ai-chat.md) | AI chat and audio path: state machine, Opus, text/TTS delivery, image understanding |
| [06-translation.md](./Docs/AppProjectDocs/Project/06-translation.md) | Face-to-face translation and simultaneous interpretation |
| [07-av-control.md](./Docs/AppProjectDocs/Project/07-av-control.md) | Photo, video, recording and large-file readback |
| [08-file-transfer.md](./Docs/AppProjectDocs/Project/08-file-transfer.md) | File browsing and recording sync |
| [09-bigdata.md](./Docs/AppProjectDocs/Project/09-bigdata.md) | Big-data channel and AI payloads |
| [10-dial-storage.md](./Docs/AppProjectDocs/Project/10-dial-storage.md) | Dial and storage space |
| [11-media-toolkit.md](./Docs/AppProjectDocs/Project/11-media-toolkit.md) | Audio and video toolkits |
| [12-ota.md](./Docs/AppProjectDocs/Project/12-ota.md) | OTA integration plan and current project status |
| [13-logging.md](./Docs/AppProjectDocs/Project/13-logging.md) | Logging and debugging |
| [14-status-errors.md](./Docs/AppProjectDocs/Project/14-status-errors.md) | Status codes and error handling |

SDK module reference documentation: [Code/.../Documents/index.md](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md).

---

## 5. Configuration

### 5.1 Bluetooth Configuration

The app uses **external Bluetooth management** (its own `CBCentralManager` plus `JL_Assist`) instead of the SDK's `JL_BLEMultiple`, so it can filter glasses by advertisement data, handle system-level reconnection and keep an independent session per device.

Default `JL_Assist` channels; no assignment is needed unless firmware customized them:

| Property | Default | Purpose |
|----------|---------|---------|
| `mService` | `AE00` | Primary service |
| `mRcsp_W` | `AE01` | Command write |
| `mRcsp_R` | `AE02` | Command notification |
| `mStreamWrite` | `AE03` | Stream data write |
| `mStreamNotify` | `AE04` | Stream data notification |
| `mAuthEnable` | `true` | Device authentication (must match firmware) |

> If firmware changes these UUIDs, reassign them after creating `JL_Assist`. See [01 Architecture](./Docs/AppProjectDocs/Project/01-architecture.md) for the full initialization sequence.

### 5.2 Permissions

Usage descriptions are defined in `JL_AI_Glasses.xcodeproj` Build Settings:

| Permission key | Purpose |
|----------------|---------|
| `NSBluetoothAlwaysUsageDescription` / `NSBluetoothPeripheralUsageDescription` | Scan, pair and connect the glasses |
| `NSMicrophoneUsageDescription` | AI chat, voice translation and feedback video recording |
| `NSCameraUsageDescription` | Avatar and feedback media capture, AI auth QR scanning |
| `NSPhotoLibraryUsageDescription` / `NSPhotoLibraryAddUsageDescription` | Pick avatar/feedback media and save photos and videos |
| `NSRemindersUsageDescription` / `NSRemindersFullAccessUsageDescription` | Sync AI-generated schedules to system reminders |
| `UIFileSharingEnabled` | Export log files via file sharing |

### 5.3 AI Service Authentication

AI features read credentials imported from the **AI auth QR code**. Credentials expire **7 days after scanning**, or earlier if the QR code itself expires first. Expired or undecryptable data is deleted from disk and the user is prompted to scan again; there is no fallback to built-in keys. Credentials are stored as AES-256-GCM encrypted data in the sandbox at `Application Support/AIAuth/ai_auth.enc`.

| Credential | Capabilities | Key fields |
|------------|--------------|------------|
| **Speech credential** (`X-Api-Key`) | ASR, TTS | `apiKey` + `resourceId` (`volc.seedasr.sauc.duration` / `seed-tts-1.0`) |
| **Interpretation credential** (legacy AppId + AccessToken) | Simultaneous interpretation, machine translation | `appId` + `accessToken` + `resourceId` (`volc.service_type.10053` / `volc.speech.mt`) |
| **Ark credential** (`Authorization: Bearer`) | LLM chat, Function Calling | `apiKey` plus the centralized base URL and model name |

- Entry point: `TransferHelper/Credentials/TranslateKeyManager.swift`;
- Storage and validity: `Modules/QRCode/Services/AIAuthStore.swift`;
- Scanning UI: `Modules/QRCode/`;
- `AITranslateDemo` is a standalone validation target whose credentials live in the iOS Keychain (`Security/KeyAuthManager.swift`). Its defaults are placeholders; enter your own credentials in the **Settings** screen.

### 5.4 Feature and Mode Switches

| Switch / setting | Default | Notes |
|------------------|---------|-------|
| `BleManager.isSingleDeviceMode` | `true` | Single-device mode; multi-device mode supports up to 5 devices, each with its own `JL_Assist` / `ChatManager` |
| `JLLogManager.setMaxLogFileCount(20)` | 20 | Log rotation count, valid range 1–20 |
| `JLAIChatConfig.ttsToDevice` | Negotiated | `true`: glasses play TTS; `false`: app plays TTS locally |
| `JLDeviceConfig` capability bits | Device-reported | Control visibility of AI chat/translation entrances; allowed by default until the command response decides |

---

## 6. Debugging

### 6.1 Logs

The project uses `JLLogManager` exclusively (do not use `print()`). Logs go to the console and to the sandbox `Documents` directory:

```swift
JLLogManager.logLevel(.DEBUG, content: "connected uuid=\(uuid)")
JLLogManager.logLevel(.INFO, content: "device ready")
JLLogManager.logLevel(.ERROR, content: "authentication failed")
```

- At launch the app calls `JLLogManager.setMaxLogFileCount(20)`. A new timestamped `JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt` file is created on each launch; the oldest file is removed beyond 20 files;
- Retrieve logs from Xcode Console or via file sharing from the sandbox `Documents` directory.

### 6.2 Useful Filters

| Scenario | Suggested filter keywords |
|----------|---------------------------|
| Connection and authentication | `BleManager`, `JL_Assist`, authentication, `[AIAuthStore]` |
| AI credentials | `[TranslateKey]`, scan failures, expiry messages |
| AI chat | `ChatManager`, `ASR`, `LLM`, `TTS` |
| Translation | `AST`, `Simul`, `Translation` |
| Files and recording | `JL_FileManager`, `Record`, `OPUS` |

### 6.3 Troubleshooting

| Scenario | Suggestion |
|----------|------------|
| No devices found / fake connection | Check Bluetooth and permissions on a real device and confirm the glasses are advertising. See [02 Connection](./Docs/AppProjectDocs/Project/02-connection.md) and [14 Status Codes](./Docs/AppProjectDocs/Project/14-status-errors.md) |
| AI features report missing credentials | Check QR-code expiry (7 days) and whether it includes both speech and Ark credentials; see [TranslateKeyManager.swift](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/JL_AI_Glasses/TransferHelper/Credentials/TranslateKeyManager.swift) |
| AI chat has no response / bad recognition | Verify `isReady` state and that recording is not active (microphone mutual exclusion); see [05 AI Chat](./Docs/AppProjectDocs/Project/05-ai-chat.md) |
| Translation has no subtitles / cannot send to device | Verify translation capability bits, interpretation credentials and the audio session; see [06 Translation](./Docs/AppProjectDocs/Project/06-translation.md) |
| Recording/album sync fails | Verify device files are readable and the phone has free storage; see [08 File Transfer](./Docs/AppProjectDocs/Project/08-file-transfer.md) |
| Logs missing or needed as an attachment | See [13 Logging and Debugging](./Docs/AppProjectDocs/Project/13-logging.md) and export with `JLLogManager.collectLog:` |

---

## 7. Community and Support

### 7.1 Technical Exchange

| Platform | Contact | Notes |
|----------|---------|-------|
| **Repository** | [GitHub · Jieli-Tech/iOS-JL_AI_Glasses](https://github.com/Jieli-Tech/iOS-JL_AI_Glasses) | Source code, issues and releases |
| **Official website** | [Jieli Technology](https://www.zh-jieli.com/) | Company and partnership information |
| **In-app feedback** | **My** → **Feedback** | Submit issues, screenshots and logs |
| **Documentation center** | [doc.zh-jieli.com](https://doc.zh-jieli.com/) | Jieli developer documentation across platforms |

### 7.2 Resources

| Resource | Location |
|----------|----------|
| 📖 **App integration guide** | [Docs/AppProjectDocs/Project/index.md](./Docs/AppProjectDocs/Project/index.md) |
| 📖 **SDK documentation** | [Code/.../Documents/index.md](./Code/JieLi_AIGlasses_APP_V1.0.0_SDK_V1.15.0/Documents/index.md) |
| 📖 **SDK HTML site** | [Docs/Document/index.html](./Docs/Document/index.html) |
| 📚 **Core libraries** | [Libs/](./Libs/) |
| 🐛 **Report an issue** | In-app **My** → **Feedback** |

---

## 8. Version History

| Version | Date | Changes |
|---------|------|---------|
| 1.0.0 | 2026/12/08 | First documentation release:<br />1. Added Chinese and English project documentation (overview, requirements, quick start, structure, configuration and debugging)<br />2. Catalogued SDK modules and CocoaPods dependencies<br />3. Documented AI authentication and cloud capability entry points<br />4. Collected integration docs and troubleshooting guides |

---

## 9. License

This project is released under the **Apache License 2.0**. The full text is available in [LICENSE](./LICENSE) at the repository root.

```
Copyright 2026 Zhuhai Jieli Technology Co., Ltd.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
```

Summary:

- ✅ Commercial use, modification, distribution and private use are permitted, with an express patent grant;
- 📌 Redistributions must retain the copyright notice and a copy of the license; modified files must carry prominent change notices;
- 📌 Any `NOTICE` file shipped with the work must be preserved in redistributions;
- ❌ Provided without warranties of any kind; contributors are not liable for consequential damages;
- ❌ No trademark or trade name rights of Jieli Technology are granted.

> `Libs/` and `Frameworks/` contain Jieli SDK binary distributions and remain subject to the Jieli SDK licensing terms; third-party CocoaPods dependencies follow their respective licenses.

<div align="center">
<strong>© Zhuhai Jieli Technology Co., Ltd.</strong>
</div>
