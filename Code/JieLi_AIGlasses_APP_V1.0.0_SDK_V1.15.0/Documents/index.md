# JL_BLEKit 开发文档

欢迎使用 JL_BLEKit 文档。本页面整合了套件内各模块的使用说明、接口参考与示例工程入口，按「快速开始 → 业务流程 → 模块参考 → 示例与专题 → 附录」的分层体系组织，帮助你按需定位内容。

## 快速开始

- **快速开始**：SDK 架构、依赖导入、权限、初始化、连接设备
  - 参见《JLBLEKitDoc》：`01-JLBLEKitDoc.md`
- **架构与核心概念**：会话模型、命令收发、事件模式、存储句柄、能力位
  - 参见《02-CoreConcepts》：`02-CoreConcepts.md`

## 业务流程

- **AI 对话**（进入/退出协商、状态通报、文本与语音下发）
  - 参见《JLAIChatManager》：`12-JLAIChatManager.md`
- **录音文件同步**（设备录音文件的同步获取与落盘流程）
  - 参见《11-RecordFileSync》：`11-RecordFileSync.md`
- **拍照与媒体回读**（拍照/录像/录音控制与大文件回读）
  - 参见《JLAVControlManager》：`13-JLAVControlManager.md`
- **语音翻译**（翻译能力与示例）
  - 参见《JLTranslationManager》：`16-JLTranslationManager.md`
- **设备设置与控制**（灯光、播放器、充电仓、闹钟、查找设备、通话、设备日志等场景）
  - 参见《14-DeviceSettings》：`14-DeviceSettings.md`
- **OTA 与升级**（固件升级流程与注意事项）
  - 参见《15-OTAAndUpgrade》：`15-OTAAndUpgrade.md`

## 模块参考

- **连接参考**（连接全流程、多设备管理、重连断开与模型字段速查）
  - 参见《30-ConnectionReference》：`30-ConnectionReference.md`
- **设备配置信息**（各形态设备的功能能力开关与 gating）
  - 参见《JLDeviceConfig》：`31-JLDeviceConfig.md`
- **产品配置拉取与缓存**（按 VID/PID 拉取产品差异配置，内置 TTL/变更检测/失败退避）
  - 参见《ProductConfig》：`46-ProductConfig.md`
- **文件与存储**（文件系统操作与存储能力参考）
  - 参见《32-FileAndStorage》：`32-FileAndStorage.md`
- **音频与录音**（音频通道与录音能力参考）
  - 参见《33-AudioAndRecord》：`33-AudioAndRecord.md`
- **公共设置管理器**（亮度/手电筒/绑定/资源/提示音/SDK 信息/存储空间）
  - 参见《JLPublicSetting》：`34-JLPublicSetting.md`
- **大数据通道**（大数据双向传输与设备描述信息）
  - 参见《JL_BigDataManager》：`35-JL_BigDataManager.md`
- **流媒体传输**（流媒体数据收发与传输通道管理）
  - 参见《JLStreamTransfer》：`38-JLStreamTransfer.md`
- **穿戴与健康**（手表/手环的穿戴与健康数据能力）
  - 参见《36-WearableAndHealth》：`36-WearableAndHealth.md`
- **TWS 与 Auracast**（TWS 耳机与 Auracast 相关能力）
  - 参见《37-TwsAndAuracast》：`37-TwsAndAuracast.md`

## 示例与专题

- **音频设备管理器**（设备音频相关示例）
  - 参见《JLDevAudioManagerDemo》：`40-JLDevAudioManagerDemo.md`
- **TWS 健康管理器**（健康数据采集与处理）
  - 参见《JLTwsHealthManagerDemo》：`41-JLTwsHealthManagerDemo.md`
- **Auracast**（接收/发射管理，接口与示例）
  - 参见《JLAuracastDoc》：`42-JLAuracastDoc.md`
- **自定义管理器**（扩展管理器示例）
  - 参见《JL_CustomManager》：`43-JL_CustomManager.md`
- **广播解析**（ADV 数据解析说明）
  - 参见《JL_AdvParse》：`44-JL_AdvParse.md`
- **哈希配对**（配对流程与数据结构）
  - 参见《JL_HashPair》：`45-JL_HashPair.md`

<!-- TWS 耳机类型的数据格式（协议字段定义）暂不在发布文档中，如需查看请在仓库内检索该文件。 -->

## 附录

- **数据模型速查**（常用数据模型与字段一览）
  - 参见《90-DataModels》：`90-DataModels.md`
- **状态与错误码**（各模块状态与错误码对照）
  - 参见《91-StatusAndErrors》：`91-StatusAndErrors.md`
- **变更记录**（文档与接口的重要变更）
  - 参见《92-Changelog》：`92-Changelog.md`

更多细节请参阅对应文档页面与头文件说明。
