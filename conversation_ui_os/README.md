# conversation_ui_os：会话列表与搜索

HAR 包名 `@nimkit-overseas/conversation_ui_os`。提供会话列表、综合搜索、未读数、置顶／免打扰／删除；当前没有 All／Unread／Groups 筛选、手动标未读、归档或 Channels。

## 公开入口与装配

[Index.ets](Index.ets) 导出 `ConversationListPage`、`ConversationState`、`ConversationModel`。

`ConversationState.shared.attach()` 在 SDK 登录后接入当前本地／云会话服务；`detach()` 释放监听与账号状态。通过 `items`／`visible`、加载／失败／未读／搜索状态向界面供数；`setSearch`、`loadMore`、`refresh`、`pin`、`mute`、`remove` 是现有具名操作。业务直接使用 `ChatCore.sdk`，不保存 Service 或创建第二个 SDK。

`ConversationListPage` 是可嵌入组件。宿主传入 `conversations`、加载／失败／搜索状态、好友／用户／群原生数组及 `onOpen`／`onPin`／`onMute`／`onDelete`／`onLoadMore` 等事件。Sample 的 [Index.ets](../imkit_sample_os/src/main/ets/pages/Index.ets) 给出当前装配；导航通过事件交给宿主同一 `NavPathStack`。

本模块 [route_map.json](src/main/resources/base/profile/route_map.json) 当前为空，列表作为 Chats Tab 内容。消息、好友和群资料目的页由所属 HAR 原生注册，通过 Core `RouteNames` 与稳定 ID 进入；综合搜索属于列表内状态。

## 数据与展示

`ConversationModel.conversation` 持 `V2NIMConversation | V2NIMLocalConversation` 原引用，Model 仅增加 `selected` 选择状态。分页、实时更新、删除及查询结果按原生会话 ID 合并；账号代次隔离旧请求。列表采用原生 List／LazyForEach，搜索使用当前真实好友、用户和讨论组／高级群数据，不填充设计人物。

置顶／删除根据 `ChatCore.localConversation` 选择原生本地或云会话服务，免打扰调用 SDK settingService；失败保留真实错误状态。业务资格与最终操作以 SDK 结果为准。

应用配置与鉴权归 Sample／Core；文案、图标、英文默认与回退、阿语 RTL、中文及手动浅／深黑白外观统一来自 Core。本模块不导入 RTC；[移除 CallKit](../imkit_sample_os/README.md#可选-callkit-裁剪) 无须改写会话 SDK 契约。

## 构建与检查

在 `NIM-WS-TS/` 执行，兼容／目标 API17，工具和 SDK 环境见 [总 README](../README.md)：

```sh
node --test nimkit_overseas/conversation_ui_os/tests/*.test.cjs
node nimkit_overseas/chat_core_os/tools/architecture.cjs
node nimkit_overseas/chat_core_os/tools/routes.cjs --check
"$OVERSEAS_DEVECO_TOOLS/node/bin/node" "$OVERSEAS_DEVECO_TOOLS/hvigor/bin/hvigorw.js" --no-daemon assembleHar -p module=conversation_ui_os -p product=default -p buildMode=debug
```

宿主回归检查列表更新、搜索时序、展示与操作边界；真实本地／云会话、多端同步、离线恢复和完整设备矩阵仍需对应环境验证。当前证据与限制见 [总 README](../README.md#范围与验收边界)，不据历史测试数量承诺当前版本全部通过。
