# message_ui_os：聊天、消息与媒体

HAR 包名 `@nimkit-overseas/message_ui_os`。`MessageState` 通过唯一 `ChatCore.sdk` 直接请求消息等 SDK 服务；不建立 Repo、Service 缓存或业务 Action 总线。`MessageModel.message` 持 `V2NIMMessage` 原引用，用户、好友、成员、回执及快捷评论也保留原生实体；`ChatSession` 只补充单会话界面和请求状态。

## 公开入口与原生路由

以下页面及对应 Builder 均从 [Index.ets](Index.ets) 导出，由本模块 [route_map.json](src/main/resources/base/profile/route_map.json) 注册：

| 路由 | 页面／Builder |
| --- | --- |
| OsChat | `ChatPage`／`ChatPageBuilder` |
| OsMessageText | `MessageTextPage`／`MessageTextPageBuilder` |
| OsMessageSearch | `MessageSearchPage`／`MessageSearchPageBuilder` |
| OsReadReceipts | `ReadReceiptsPage`／`ReadReceiptsPageBuilder` |
| OsMergeDetail | `MergeDetailPage`／`MergeDetailPageBuilder` |
| OsSharedMedia | `SharedMediaPage`／`SharedMediaPageBuilder` |
| OsSharedFiles | `SharedFilesPage`／`SharedFilesPageBuilder` |
| OsMediaPreview | `MediaPreviewPage`／`MediaPreviewPageBuilder` |
| OsForwardSelect | `ForwardSelectPage`／`ForwardSelectPageBuilder` |
| OsSavedItems | `SavedItemsPage`／`SavedItemsPageBuilder` |
| OsMessagePins | `MessagePinsPage`／`MessagePinsPageBuilder` |

额外导出 `openChatDestination`，用于宿主通知/会话入口复用或替换唯一聊天目的页；跨模块传入会话ID，不传SDK快照。单聊头部提供语音/视频，头像昵称进名片；群聊更多直接进群设置，头像昵称进群名片。

另导出 `MessageState`、`SavedMessage`、`MessagePlatformHooks`、`MessageConversation`、`ChatSession`、`ComposerPanel`、`ForwardMode`、`ForwardRouteParams`、`MessageModel`、`ReactionCount`、`MessageContactParams`、`MessagePlatform`、`CustomMessageExtension`、`CustomMessageFormat`。

宿主登录回调调用 `MessageState.attach(context)`，再设置 `MessageState.shared.platform = MessagePlatform.create(context, MessageState.shared)`；退出调用 `MessageState.detach()`。页面从原生目的页取得宿主导航栈，跨页参数使用稳定 ID；Core 不持 Builder。现有 Sample 装配见 [EntryAbility.ets](../imkit_sample_os/src/main/ets/entryability/EntryAbility.ets)。

## 能力与协议边界

- 历史／前向分页、收发、修改／撤回／删除、清历史、重试、引用、@、表情、typing、单群聊回执及群阅读详情。
- 快捷评论、收藏、普通／合并转发、单目标选择、本地文字／媒体／文件检索及共享内容；消息 Mark／Unpin 对应 SDK Pin，列表从会话设置进入，不提供顶部 Pin Banner。
- 平台 picker、相机、语音录制／播放、图片／视频／文件上传、媒体预览、系统分享／保存、位置及链接打开。平台入口由 `MessagePlatformHooks` 隔离，发送仍通过 State 的资格与推送配置逻辑。
- 内置自定义消息 101 合并转发、102 多行文本使用既有协议及附件链路；猜拳沿既定 `type=1`、`data.value=1..3` 协议。CALL 原生消息保持可读，不提供独立 Calls 大页。

客户可设置 `CustomMessageExtension.formatter`（`formatSend`／`parseReceived`／`summary`）和 `contentBuilder`（`WrappedBuilder<[V2NIMMessage, string]>`）扩展自己的 custom raw／富 UI；不覆盖内置 101／102。没有能力契约的候选项目不擅自新增发送协议。

业务状态有账号／会话代次和请求票据检查；网络与多端行为仍需真实环境证据。功能入口存在不等于全部异常路径已验收，候选补丁也不代表已应用，参见[最新范围复核](../docs/goal-resume-audit-20261210.md)。

本模块使用 Core 的集中资源、英文默认与回退、阿语 RTL、中文和手动浅／深黑白外观，不导入 CallKit／NERtc；单聊 RTC 经 `OsCapabilities` 由 Sample 装配，裁剪后 CALL 消息仍可展示，见 [Sample README](../imkit_sample_os/README.md#可选-callkit-裁剪)。

## 构建与检查

在 `NIM-WS-TS/` 执行，兼容／目标 API17，Node／DevEco 环境见 [总 README](../README.md)：

```sh
node --experimental-strip-types --test nimkit_overseas/message_ui_os/tests/*.test.cjs nimkit_overseas/message_ui_os/tests/*.test.mjs
node nimkit_overseas/chat_core_os/tools/architecture.cjs
node nimkit_overseas/chat_core_os/tools/routes.cjs --check
"$OVERSEAS_DEVECO_TOOLS/node/bin/node" "$OVERSEAS_DEVECO_TOOLS/hvigor/bin/hvigorw.js" --no-daemon assembleHar -p module=message_ui_os -p product=default -p buildMode=debug
```

宿主测试覆盖协议、生产方法替身、时序、列表定位、媒体资源与输入资格，不代表真实发送、跨端回执、相机／麦克风或权限恢复均已通过。设备与发布边界见 [总 README](../README.md#范围与验收边界)。
