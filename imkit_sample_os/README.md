# imkit_sample_os：应用入口与装配

Sample 是 `entry` HAP，包名 `@nimkit-overseas/imkit_sample_os`，组合 Core、会话、联系人、消息四个 HAR。应用以 Chats／Contacts／Settings 三 Tab 为主，承接鉴权、设置、窗口、通知与可选单聊 RTC；没有独立 Calls 大页，也没有第六个公共模块。当前通过本地 `file:` 源码依赖集成，远端 HAR 尚属发布阶段。

## 集中配置与登录

应用配置集中在 [AppConfig.ets](src/main/ets/config/AppConfig.ets)，不要把真实账号、token、应用密钥或签名材料写入 README：

| 字段 | 当前用途 |
| --- | --- |
| `appKey`、`pushCertificate` | IM 应用与推送证书，传给 Core 初始化 |
| `userCenterOnline`／`userCenterTest`、`testServer`、`parentScope`／`scope`／`clientType` | 内部手机号鉴权环境与请求参数 |
| `localConversation` | 初始化时选择本地／云会话服务 |
| `automaticLogin`、`accountId`、`token` | 恢复时以配置的 IM 凭据登录；当前默认关闭 |
| `callsEnabled` | 是否运行可选 CallKit 装配 |
| `privacyUrl`、`termsUrl` | 协议页地址 |
| `debugDirectionControl` | 内部方向验证入口 |

内部使用手机号及固定测试码，由用户手工输入；登录页的 Get code 会请求鉴权服务，并非固定码填充入口。`PhoneAuth` 换取和保存业务服务返回的 IM 凭据，`SessionState.restore(context)` 默认尝试恢复本机凭据；启用 `automaticLogin` 时用配置的 `accountId`／`token` 覆盖恢复值。该配置不提供公共注册／鉴权服务，也不应把内部服务配置直接作为外部产品方案。

[EntryAbility.ets](src/main/ets/entryability/EntryAbility.ets) 调用唯一 `ChatCore.initialize`。`SessionState` 负责 SDK 登录、恢复、被踢清理与登出；登录／登出回调装配和释放消息、通知、CallKit。主页面按会话状态 attach／detach 联系人与会话 State。业务只直调 `ChatCore.sdk`，不持有 Service 或复制 SDK DTO。更换应用或会话模式前，需完成旧实例销毁再初始化。

## 页面、资源与平台能力

[pages/Index.ets](src/main/ets/pages/Index.ets) 持有原生 `Navigation/NavPathStack` 与三个 Tab。本模块 [route_map.json](src/main/resources/base/profile/route_map.json) 注册登录、协议、外观、语言、通知和关于页；消息与联系人目的页归各自 HAR，Core 只提供名称与公共参数。

Core 的 `OsUiState` 管理英文（默认及回退）、阿拉伯语／RTL、中文与手动浅色／深色黑白外观，默认浅色、不跟随系统。公共业务文案、颜色、图标、表情和资料背景归 Core；Sample 的应用图标、窗口及必要平台资源随 HAP 声明。

`view/WindowAppearance.ets` 负责窗口、安全区和系统栏，页面通过 Core `OsWindowSurface` 声明视觉意图。主 Ability 竖屏，manifest 声明 phone／tablet；宽屏、折叠收展与系统字号仍需完整设备矩阵确认。

`MessageNotifications` 接入消息、个人／群免打扰；`NotificationSettings` 管理本机偏好，`NotificationTone` 管理前台声音／振动。`onCreate/onNewWant` 接收会话参数，资格满足后由主页面导航。后台／离线推送、系统通知权限和多端行为需真实环境验证，Want 跳转测试不等于通知实际投递。

消息媒体平台装配在 `MessagePlatform.create`；相机、麦克风、位置等权限见 [module.json5](src/main/module.json5)，运行时仍需系统授权。系统 picker 不要求以全量相册读取权限替代。

## 可选 CallKit 裁剪

RTC 三方源码导入集中在 [CallIntegration.ets](src/main/ets/call/CallIntegration.ets)，直接依赖为 `@yunxin/callkit`、`@yunxin/callkit_ui`、`@nertc/nertc_sdk`。Core 与三个业务 HAR 均不导入这些库，通过 `OsCapabilities` 动作口发起好友单聊音／视频通话。

`AppConfig.callsEnabled=false` 仅关闭运行时装配，依赖仍会参与打包。当前源码的完整裁剪改动点为：

1. 关闭 `AppConfig.callsEnabled`；在宿主初始化时显式设置 `OsCapabilities.callsEnabled=false`、`OsCapabilities.onCall=undefined`。Core 默认开关为 true，删除装配文件后不能指望它自动同步 AppConfig。
2. 移除 `EntryAbility` 中 `CallIntegration` 的 import 及登录／登出调用，保留消息和通知装配；移除 Sample 的 `src/main/ets/call/` 源码。
3. 从 Sample [oh-package.json5](oh-package.json5) 移除上述三项直接依赖，经工程依赖工具更新锁文件和依赖树；不手改三方库。同步调整裁剪版专属 `tests/call-lifecycle.test.cjs`，它目前直接读取被移除的源码。
4. 串行重建并检查实际依赖树／HAP 无 RTC 库，验证资料及聊天入口隐藏／不可用、IM 媒体和 CALL 历史展示正常。确认完整包已登出和释放 RTC 后再替换裁剪包。

IM 拍摄／语音仍使用相机与麦克风，不能随 RTC 一并删除权限；消息工具面板的通话项会保留为不可用状态，需要完全移除展示时另改该面板。当前未执行这些裁剪改动，也没有当前五模块版本的无 RTC 产物验证；历史裁剪记录不能替代本版验收。

## 构建与测试

在 `NIM-WS-TS/` 执行，根工程兼容／目标均为 HarmonyOS 5.0.5（API17）。DevEco SDK、依赖与本机签名先配置就绪；工具路径示例与 TypeScript 测试环境要求见 [总 README](../README.md#检查与构建)。

```sh
node nimkit_overseas/chat_core_os/tools/architecture.cjs
node nimkit_overseas/chat_core_os/tools/routes.cjs --check
node --test nimkit_overseas/imkit_sample_os/tests/*.test.cjs
node --experimental-strip-types --test nimkit_overseas/*/tests/*.test.cjs nimkit_overseas/message_ui_os/tests/*.test.mjs
"$OVERSEAS_DEVECO_TOOLS/node/bin/node" "$OVERSEAS_DEVECO_TOOLS/hvigor/bin/hvigorw.js" --no-daemon assembleHap -p module=imkit_sample_os -p product=default -p buildMode=debug
```

各 HAR 构建见对应 README。正式模块类型保持 `entry`；设备验收中的临时包不作为正式交付形态。测试数量随源码变化，宿主检查不代替真实 SDK 网络、双端 RTC、媒体权限、后台通知、三语两外观、大字号和折叠设备验收。

完整产品验收尚未完成；[最新范围复核](../docs/goal-resume-audit-20261210.md)、[执行状态](../docs/execution-status.md)和[设备续验记录](../docs/full-acceptance-device-20261208.md)记录实际证据与未完成项。历史测试／包次只说明对应版本，本次文档更新不新增通过结论，也不代表远端发布已完成。
