# NIM UIKit OS（HarmonyOS / ArkTS）

[English](README.md) | [简体中文](README.zh-CN.md)

NIM UIKit OS is the overseas HarmonyOS instant messaging UI component library from CommsEase, built on the [NIM SDK](https://commsease.com/). It provides production-ready UI for conversations, chats, messages, contacts, friends, groups, search, favorites, languages, and appearance. With NIM UIKit OS, you can quickly integrate a complete instant messaging UI into your HarmonyOS application.

## Who It's For

NIM UIKit OS simplifies HarmonyOS application development on top of the NIM SDK. It is designed for developers and enterprises that need to integrate instant messaging quickly, build multilingual overseas applications, or customize the UI.

UIKit provides ready-to-use pages and shared components, while business code can call NIM SDK capabilities directly through the unified `ChatCore.sdk`. This makes it easy to get started and to extend the library for your own product logic.

## Key Features

- **Conversations**: conversation list, unread counts, pinning, mute, deletion, and global search
- **Messages**: one-to-one and group messaging, images/videos/files/voice, forwarding, merged forwarding, favorites, pin, recall, delete, quote, @ mentions, and read receipts
- **Media**: album selection, camera capture, file picking, media preview, system sharing, and saving
- **Contacts**: contact list, friend profiles, friend verification, block list, remarks, and profile editing
- **Groups**: discussion and advanced group creation, group profile, announcements, member management, administrators, permissions, mute, and ownership transfer
- **Search**: contacts, groups, local messages, and shared content
- **Internationalization**: English (default and fallback), Chinese, Arabic, and RTL layout
- **Appearance**: manual light/dark themes managed centrally by Core
- **Optional capability**: one-to-one audio/video CallKit integration can be enabled or trimmed as needed

## Why NIM UIKit OS

### Modular Components

Conversations, contacts, messages, and Core are separated into HAR modules. Business pages, shared components, and SDK ownership have clear boundaries, so modules can be composed and integrated independently.

### Simple Integration

Business modules use `ChatCore.sdk` directly without an extra repository or cached service layer. Models retain references to native NIM SDK objects and add only the UI state they need, reducing conversion overhead between the UI and SDK data.

### Global Languages and RTL

Core centrally maintains English, Chinese, and Arabic resources, with English as the default and fallback language. Arabic automatically uses RTL. Shared copy, colors, icons, emoji, and profile background resources are managed in one place.

### Configurable and Trimmable

The sample application manages initialization, login credentials, and optional capabilities through `AppConfig`. CallKit is integrated only in the sample module; Core and business HARs do not depend on RTC libraries, so it can be removed when not needed.

### Single SDK Entry

`chat_core_os` owns the single NIM SDK instance and its initialization. Business modules access the SDK through `ChatCore.sdk`, avoiding duplicate instances, duplicated service caches, or bypassing the native login state.

## How It Works

```text
imkit_sample_os
  ├── conversation_ui_os
  ├── contact_ui_os
  ├── message_ui_os
  └── chat_core_os
        └── ChatCore.sdk
              └── @nimsdk/* (cloud ohpm dependencies)
```

- **imkit_sample_os**: sample entry HAP for the application entry, account login, the Chats/Contacts/Settings tabs, settings, notifications, and optional CallKit integration
- **conversation_ui_os**: conversation list, search, and conversation actions
- **contact_ui_os**: contacts, profiles, friend requests, block list, groups, and group members
- **message_ui_os**: chat, message actions, media, search, favorites, and pinning
- **chat_core_os**: SDK singleton, shared resources, languages and appearance, display rules, route names, and shared components

## Modules

| Module | Responsibility |
| --- | --- |
| `chat_core_os` | SDK singleton and initialization, shared resources, languages and appearance, display rules, route names, and shared components |
| `conversation_ui_os` | Conversation list, global search, unread counts, and conversation actions |
| `contact_ui_os` | Contacts, profiles, friend verification, block list, groups, and member management |
| `message_ui_os` | One-to-one and group chat, message actions, search, favorites, pin, media, and forwarding |
| `imkit_sample_os` | Sample app: account login, Chats/Contacts/Settings, settings, notifications, and optional CallKit integration |

Modules reference UIKit HARs in this repository through `file:../<module>`; `@nimsdk/*` dependencies are installed from the cloud ohpm registry, with versions listed in each module's `oh-package.json5`. Core owns the single SDK instance, and business modules call the SDK through `ChatCore.sdk`.

## Quick Start

### Requirements

- HarmonyOS 5.0.5 (API 17)
- DevEco Studio with the HarmonyOS SDK and command-line build tools
- Node.js and ohpm

### Install Dependencies

```bash
ohpm install --all --registry https://ohpm.openharmony.cn/ohpm --strict_ssl true
```

### Configure

Sample application settings are centralized in [`imkit_sample_os/src/main/ets/config/AppConfig.ets`](imkit_sample_os/src/main/ets/config/AppConfig.ets).

- Fill in your own `appKey` before the first run
- `accountId` / `token` are optional and can prefill login credentials
- The repository ships with empty `appKey`, `accountId`, and `token` values; no real keys or accounts are included
- `callsEnabled` controls CallKit runtime integration; setting it to `false` alone does not remove RTC dependencies. See [`imkit_sample_os/README.md`](imkit_sample_os/README.md) for full removal steps
- The app icon, window, permissions, and native routes are provided by the modules. Configure local signing in DevEco Studio or your local project; do not commit signing material

### Build

Run from the repository root:

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export DEVECO_TOOLS=/Applications/DevEco-Studio.app/Contents/tools

# Sample HAP
"$DEVECO_TOOLS/node/bin/node" \
  "$DEVECO_TOOLS/hvigor/bin/hvigorw.js" \
  --no-daemon assembleHap -p module=imkit_sample_os -p product=default -p buildMode=debug

# A single HAR, for example chat_core_os
"$DEVECO_TOOLS/node/bin/node" \
  "$DEVECO_TOOLS/hvigor/bin/hvigorw.js" \
  --no-daemon assembleHar -p module=chat_core_os -p product=default -p buildMode=debug
```

`DEVECO_TOOLS` points to the `tools` directory of your local DevEco Studio installation, and `DEVECO_SDK_HOME` points to its SDK directory. Build outputs are written to each module's `build/default/outputs/default/`. Use `buildMode=release` for releases. Without signing configuration, only an unsigned HAP can be confirmed; installation on a device cannot be confirmed.

## Languages and Appearance

Core provides English (default and fallback), Chinese, and Arabic resources; Arabic automatically uses RTL. Appearance supports manual light/dark themes, defaults to light, and does not follow the system. Shared copy, colors, icons, emoji, and profile background resources live in `chat_core_os/src/main/resources/`.

## Optional CallKit

`imkit_sample_os` depends directly on `@yunxin/callkit`, `@yunxin/callkit_ui`, and `@nertc/nertc_sdk`. Core and the three business HARs do not import RTC libraries. Setting `AppConfig.callsEnabled` to `false` only disables runtime integration; see [`imkit_sample_os/README.md`](imkit_sample_os/README.md) for complete removal steps.

## Documentation

- [CommsEase website](https://commsease.com/)
- [chat_core_os](chat_core_os/README.md)
- [conversation_ui_os](conversation_ui_os/README.md)
- [contact_ui_os](contact_ui_os/README.md)
- [message_ui_os](message_ui_os/README.md)
- [imkit_sample_os](imkit_sample_os/README.md)
