# chat_core_os：公共能力与资源

公共 HAR，包名 `@nimkit-overseas/chat_core_os`。SDK 初始化、登录状态观察、三语、手动外观和公共组件均已接入；应用鉴权与业务页面装配由 Sample 负责。

## SDK 契约

- `ChatCore.initialize(context, options)`：由宿主在登录前初始化；`ChatCoreOptions` 包含 `appKey`、`localConversation`、可选 `pushCertificate`／`debug`。
- `ChatCore.sdk`：唯一 SDK 入口，未初始化时抛错。业务直接调用 SDK，不增加 Repo、请求转发层或 Service 成员缓存。
- `ChatCore.loginState`／`ImLoginState`：观察原生登录状态与被踢标记；手机号鉴权、凭据恢复、登录／登出编排归 Sample `SessionState`。
- `ChatCore.destroy()`：异步销毁实例。更换应用或本地／云会话模式前必须等待销毁完成，再初始化；页面不另建 SDK。

Model 保留原生 SDK 对象引用，仅补充界面状态。Core 不依赖上层业务 HAR，也不导入 CallKit／NERtc。

## 公开入口与资源

完整导出以 [Index.ets](Index.ets) 为准：

| 入口组 | 导出 |
| --- | --- |
| 外观／状态 | `OsAppearance`、`OsLanguage`、`OS_LANGUAGE_ORDER`、`OsUiState`、`OsMetrics`、`OsWindowSurface`、`OsWindowSurfaceKind` |
| SDK／导航／能力 | `ChatCore`、`ChatCoreOptions`、`ImLoginState`、`RouteNames`、`ChatRouteParams`、`OsCapabilities` |
| 公共组件 | `OsIcon`、`OsAvatar`、`OsTeamAvatar`、`OsPageHeader`、`OsDestinationHeader`、`OsSearchField`、`OsSearchName`、`OsEmpty`、`OsSettingRow`、`OsGlassButton`、`OsEdgeGlass`、`OsProfileBackground` |
| 显示／检索 | `avatarInitials`、`avatarColorIndex`、`formatConversationTime`、`formatCalendarDate`、`formatCalendarMonth`、`formatChatTimestamp`、`osDisplayName`、`osDisplayAvatar`、`osAvatarName`、`OsPersonSearchResult`、`OsSearchSegments`、`osPersonSearch`、`osSearchSegments` |
| 表情／群显示 | `OsEmoji`、`OsEmojiCatalog`、`OS_TEAM_AVATAR_PRESETS`、`randomTeamAvatar`、`teamAvatarResource`、`osIsDiscussionTeam`、`osJoinedTeams` |

`OsUiState.shared.restore(context)` 恢复偏好，窗口就绪后 `apply()`；`setAppearance`／`setLanguage` 负责持久化和应用。默认英文、浅色，仅手动浅／深黑白外观，不跟随系统。资源集中在 [src/main/resources](src/main/resources)：英文 `base` 作为默认与回退，阿语 `ar`、中文 `zh_CN`，阿语使用 RTL。颜色、文案、图标、表情、资料背景集中维护，公共尺寸在 `OsMetrics`。

`OsWindowSurface` 只声明页面视觉意图，实际系统栏、安全区与窗口由 Sample 处理。`OsCapabilities` 只提供 `callsEnabled`／`onCall` 动作口，不引用 RTC 类型；配置与裁剪见 [Sample README](../imkit_sample_os/README.md)。

## 原生路由

Core 没有业务 Builder 或路由注册表。上层模块各自维护 `$profile:route_map`；[tools/routes.cjs](tools/routes.cjs) 从这些映射生成 `RouteNames`，`--check` 仅校验。`ChatRouteParams` 传 `conversationId`／`messageClientId`；原生会话 ID 使用 SDK `conversationIdUtil` 生成。

## 构建与检查

在 `NIM-WS-TS/` 执行，API17 和工具环境配置见 [总 README](../README.md)：

```sh
node nimkit_overseas/chat_core_os/tools/architecture.cjs
node nimkit_overseas/chat_core_os/tools/routes.cjs --check
node --test nimkit_overseas/chat_core_os/tests/*.test.cjs
"$OVERSEAS_DEVECO_TOOLS/node/bin/node" "$OVERSEAS_DEVECO_TOOLS/hvigor/bin/hvigorw.js" --no-daemon assembleHar -p module=chat_core_os -p product=default -p buildMode=debug
```

架构检查覆盖五模块目录、资源引用、三语键集合、SDK 所有权和依赖方向；宿主测试覆盖单例、状态与显示规则。它们不证明 SDK 网络或完整设备验收通过。当前源码集成、发布及验收限制见 [总 README](../README.md#范围与验收边界)。
