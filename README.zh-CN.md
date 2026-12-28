# NIM UIKit OS（HarmonyOS / ArkTS）

[English](README.md) | [简体中文](README.zh-CN.md)

网易云信海外版即时通讯界面组件（简称 NIM UIKit OS）是基于 [NIM SDK](https://commsease.com/) 开发的 HarmonyOS 即时通讯 UI 组件库，提供会话、聊天、消息、通讯录、好友、群组、搜索、收藏、多语言与外观等能力。通过 NIM UIKit OS，您可以快速集成包含完整 UI 界面的即时通讯应用。

## 适用客群

NIM UIKit OS 简化了基于 NIM SDK 的 HarmonyOS 应用开发过程，适合需要快速集成即时通讯功能、构建海外多语言应用或对 UI 有定制需求的开发者和企业客户。

UIKit 提供开箱即用的页面与公共组件，业务代码可通过统一的 `ChatCore.sdk` 直接调用 NIM SDK 原生能力，既可快速完成基础集成，也便于按产品需要扩展自有业务逻辑。

## 主要功能

- **会话**：会话列表、未读、置顶、免打扰、删除和综合搜索
- **消息**：单聊/群聊消息收发、图片/视频/文件/语音、转发、合并转发、收藏、Pin、撤回、删除、引用、@ 和已读回执
- **媒体**：相册、拍照、文件选择、媒体预览、系统分享与保存
- **通讯录**：联系人列表、好友资料、好友验证、黑名单、备注和资料编辑
- **群组**：创建讨论组/高级群、群资料、群公告、成员管理、管理员、群权限、禁言和群主转让
- **搜索**：联系人、群组、本地消息和共享内容检索
- **国际化**：英文（默认及回退）、中文、阿拉伯语及 RTL 布局
- **外观**：手动浅色/深色外观，统一由 Core 管理
- **可选能力**：单聊音视频 CallKit 装配可按需启用或裁剪

## 功能优势

### 组件解耦

会话、联系人、消息和 Core 按 HAR 模块拆分。业务页面、公共组件和 SDK 管理边界清晰，可以按需组合模块并独立集成。

### 简洁易用

业务模块直接使用 `ChatCore.sdk`，不额外建立 Repo 或缓存 Service 层；Model 保留 NIM SDK 原生对象引用，只增加必要的界面状态，降低 UI 与 SDK 数据之间的转换成本。

### 海外多语言与 RTL

Core 统一维护英文、中文和阿拉伯语三语资源，默认英文并支持回退；阿拉伯语自动使用 RTL。公共文案、颜色、图标、表情和资料背景资源集中管理。

### 可配置与可裁剪

示例应用通过 `AppConfig` 集中管理应用初始化、登录凭据和可选能力；CallKit 只在示例模块装配，Core 与业务 HAR 不依赖 RTC 库，可按需裁剪。

### 统一 SDK 入口

`chat_core_os` 唯一持有 NIM SDK 实例并负责初始化；业务模块通过 `ChatCore.sdk` 访问 SDK，避免重复创建实例、重复缓存 Service 或绕过原生登录态。

## 工作原理

```text
imkit_sample_os
  ├── conversation_ui_os
  ├── contact_ui_os
  ├── message_ui_os
  └── chat_core_os
        └── ChatCore.sdk
              └── @nimsdk/*（云端 ohpm 依赖）
```

- **imkit_sample_os**：示例 entry HAP，负责应用入口、账号登录、Chats/Contacts/Settings 三 Tab、设置、通知和可选 CallKit 装配
- **conversation_ui_os**：会话列表、搜索和会话操作
- **contact_ui_os**：联系人、资料、好友申请、黑名单、群组和成员管理
- **message_ui_os**：聊天、消息操作、媒体、搜索、收藏和 Pin
- **chat_core_os**：SDK 单例、公共资源、三语与外观、展示规则、路由名称和公共组件

## 模块说明

| 模块 | 职责 |
| --- | --- |
| `chat_core_os` | SDK 单例与初始化、公共资源、三语与外观、展示规则、路由名称和公共组件 |
| `conversation_ui_os` | 会话列表、综合搜索、未读与会话操作 |
| `contact_ui_os` | 联系人、资料、好友验证、黑名单、群组与成员管理 |
| `message_ui_os` | 单聊/群聊、消息操作、搜索、收藏、Pin、媒体与转发 |
| `imkit_sample_os` | 示例应用：账号登录、Chats/Contacts/Settings、设置、通知与可选 CallKit 装配 |

模块间通过 `file:../<module>` 引用本仓库内的 UIKit HAR；`@nimsdk/*` 依赖安装自云端 ohpm 仓库，具体版本见各模块 `oh-package.json5`。Core 唯一持有 SDK 实例，业务模块通过 `ChatCore.sdk` 调用 SDK。

## 快速开始

### 环境

- HarmonyOS 5.0.5（API 17）
- DevEco Studio（包含 HarmonyOS SDK 与命令行构建工具）
- Node.js 与 ohpm

### 安装依赖

```bash
ohpm install --all --registry https://ohpm.openharmony.cn/ohpm --strict_ssl true
```

### 配置

示例应用配置集中在 [`imkit_sample_os/src/main/ets/config/AppConfig.ets`](imkit_sample_os/src/main/ets/config/AppConfig.ets)。

- 首次运行请填写自己的 `appKey`
- `accountId` / `token` 可选，用于预填登录凭据
- 仓库默认 `appKey`、`accountId`、`token` 均为空，不包含任何真实密钥或账号
- `callsEnabled` 控制 CallKit 运行时装配；仅设为 `false` 不会自动移除 RTC 依赖，彻底裁剪方式见 [`imkit_sample_os/README.md`](imkit_sample_os/README.md)
- 应用图标、窗口、权限和原生路由资源随模块提供；本地签名请在 DevEco Studio 或本机工程中配置，不要提交到仓库

### 构建

在仓库根目录执行：

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export DEVECO_TOOLS=/Applications/DevEco-Studio.app/Contents/tools

# 示例 HAP
"$DEVECO_TOOLS/node/bin/node" \
  "$DEVECO_TOOLS/hvigor/bin/hvigorw.js" \
  --no-daemon assembleHap -p module=imkit_sample_os -p product=default -p buildMode=debug

# 单个 HAR，例如 chat_core_os
"$DEVECO_TOOLS/node/bin/node" \
  "$DEVECO_TOOLS/hvigor/bin/hvigorw.js" \
  --no-daemon assembleHar -p module=chat_core_os -p product=default -p buildMode=debug
```

其中 `DEVECO_TOOLS` 指向本机 DevEco Studio 的 `tools` 目录，`DEVECO_SDK_HOME` 指向 SDK 目录。构建产物位于各模块的 `build/default/outputs/default/`。发布版本使用 `buildMode=release`；未配置签名时只能确认生成 unsigned HAP，不能确认安装到设备。

## 多语言与外观

Core 统一提供英文（默认及回退）、中文和阿拉伯语资源，阿拉伯语自动使用 RTL。外观支持手动浅色/深色黑白主题，默认浅色，不跟随系统。公共文案、颜色、图标、表情和资料背景资源集中在 `chat_core_os/src/main/resources/`。

## CallKit 可选能力

`imkit_sample_os` 直接依赖 `@yunxin/callkit`、`@yunxin/callkit_ui` 和 `@nertc/nertc_sdk`，Core 与三个业务 HAR 不导入 RTC 库。仅将 `AppConfig.callsEnabled` 设为 `false` 只会关闭运行时装配；彻底裁剪方式详见 [`imkit_sample_os/README.md`](imkit_sample_os/README.md)。

## 相关文档

- [CommsEase 官网](https://commsease.com/)
- [chat_core_os 说明](chat_core_os/README.md)
- [conversation_ui_os 说明](conversation_ui_os/README.md)
- [contact_ui_os 说明](contact_ui_os/README.md)
- [message_ui_os 说明](message_ui_os/README.md)
- [imkit_sample_os 说明](imkit_sample_os/README.md)
