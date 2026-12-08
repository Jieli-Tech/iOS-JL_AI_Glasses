# 变更记录

> 所属层：附录 ｜ 记录文档与 SDK 接口的重要变更。

## 2026-11-12

- `JLDeviceConfigAIGlasses` 新增 `twsFunc`（`JLGlassesTwsFunc`）：智能眼镜 TWS 功能域能力位，含 `supported`、`supportRename`、`supportFactoryReset`。
- `JLDeviceConfigTws` 新增 `isSupportFactoryReset`：TWS 耳机 TWS 功能域是否支持恢复出厂设置。
- 恢复出厂设置是否可用统一以配置能力位判断，实际下发走 `cmdDeviceFactoryResetResult:`。

## 2026-11-09

- `JLDeviceConfig` 新增 `deviceConfigGet:result:`：自动识别设备类型并返回对应配置模型，避免调用方按固定类型请求时与设备实际类型不匹配。
- `JLTranslationManager` 初始化改为自动识别设备配置：同时支持 TWS 耳机与智能眼镜的翻译能力位。

## 2026-11-06

- 修复 GATT Over BR/EDR 设备在重启（如改名后自动重启）期间发起连接、因经典蓝牙链路尚未恢复而偶发「连接超时」的问题：SDK 在系统通知经典蓝牙链路恢复后，会等待约 500ms 让链路就绪，再自动补发一次连接请求（每个连接周期最多一次），等待期间不计入连接超时。业务侧无需改动调用方式，详见《连接细节参考》。
- 修复设备改名成功后回连仍显示旧名的问题：设备重启后广播包里的名称可能在一段时间内仍是旧名，此前该广播名会覆盖实体名称并回写历史缓存，导致改名结果丢失。SDK 现改为记录每个设备改名后的名称，扫描解析与实体构造均以该名称优先，业务侧无需改动调用方式。

## 2026-09-18

- `JL_BLEMultiple` 新增 `enableTransportBridging` 属性（默认 `YES`）：控制连接时是否携带 `CBConnectPeripheralOptionEnableTransportBridgingKey`。设备/固件不支持 CTKD 连接参数时可置为 `NO` 以兼容，详见《连接细节参考》。

## 2026-09-02

- 文档编号统一：全部发布文档按分层编号组织（0x 引导 / 1x 业务流程 / 3x 模块参考 / 4x 示例专题 / 9x 附录），14 篇文档重命名，index 与 mkdocs 导航同步更新。

## 2026-09

- 文档体系重构：按「引导层 / 业务流程层 / 模块参考层 / 附录」三层组织，index 重新分组。
- 《JLBLEKitDoc》重写为快速开始（保留原接入示例并修整）。
- 《JLAVControlManager》更新：
  - 新增录像/录音状态同步接口 `syncVideoRecordStatusWithCallBack:` / `syncAudioRecordStatusWithCallBack:`。
  - 录像配置时长字段调整为最短/最长时长（秒），移除旧时长单位枚举。
- 新增《JLAIChatManager》：AI 对话管理器（进入/退出协商、状态通报、传输操作通知），含业务流程与示例。
- 新增 `JLBDTAIPayload`（AI 云数据/语音播报载荷封装），并在《JL_BigDataManager》补章。
- 《JLDeviceConfig》新增：智能眼镜 AI 功能域（含对话能力位）、大数据传输功能域、音频功能域录音文件能力位。
- 《JLPublicSetting》新增：存储空间管理（读取/格式化/格式化通知）。

## Auracast 接口调整（历史）

- `addSourceToDev:` → `addSourceToDev:result:`（回调仅为命令收发回执，以 `didUpdateCurrentSource` 判断是否真正开始收听）。
- `auracastGetDevState` 统一为无参版本，拉取常用状态。
- 加密广播密钥长度规范为 16 字节（不足补 0，超过截取前 16）。
- 设备状态模型（`JLAuracastDevStateModel`）当前仅包含登录状态 `loginState`；其余字段请以设备端实际支持为准。
