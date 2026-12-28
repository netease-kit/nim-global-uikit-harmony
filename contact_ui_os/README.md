# contact_ui_os：联系人、资料与群管理

HAR 包名 `@nimkit-overseas/contact_ui_os`。联系人、本人／好友／陌生人资料、好友与群申请、讨论组／高级群管理通过 `ContactState` 和页面轻量状态直接调用 `ChatCore.sdk`；保留用户、好友、群、成员和申请的 SDK 原对象，不建立 Repo、Service 缓存或第二套 DTO。

## 公开入口与路由

完整导出以 [Index.ets](Index.ets) 为准：

| 用途 | 导出 |
| --- | --- |
| Tab／状态 | `ContactsPage`、`ContactState`、`ContactRouteParams`、`resolveContactOnline` |
| 联系人／本人资料 | `ContactInfoBuilder`、`AddFriendBuilder`、`NewContactsBuilder`、`BlockListBuilder`、`BlockSelectBuilder`、`MineInfoBuilder`、`EditUserBuilder` |
| 群／成员 | `CreateDiscussionBuilder`、`MyGroupsBuilder`、`CreateGroupBuilder`、`GroupInfoBuilder`、`GroupMembersBuilder`、`GroupEditBuilder`、`GroupManagersBuilder`、`GroupPermissionsBuilder`、`GroupTransferBuilder`、`GroupMemberBuilder`、`SearchGroupBuilder`、`GroupProfileBuilder`、`GroupAnnouncementBuilder` |

宿主嵌入 `ContactsPage({ pathStack })`。单聊不提供独立会话设置，头像／昵称进入好友名片，Mark在好友名片进入；群名片与群会话设置分别由GroupProfile／GroupInfo承担。其余目的页由本模块 [route_map.json](src/main/resources/base/profile/route_map.json) 原生注册；页面从 `NavDestination.onReady` 取得同一导航栈。`ContactRouteParams` 只传账号、群、会话、消息 ID 和编辑字段／模式，不传实体快照。

登录就绪调用 `ContactState.shared.attach()`，失去会话、切账号或销毁前调用 `detach()`；监听成对释放，账号代次和请求版本防止旧查询回填。

## 当前能力与边界

- 联系人使用真实名字搜索、分节索引和原生 List／LazyForEach；资料名称与头像沿 Core 的统一优先级。
- 好友申请／审批、备注、删除、屏蔽与黑名单；本人头像、昵称、签名编辑。陌生人不开放聊天／通话，资料其他字段按真实有值内容显示。
- 讨论组／高级群创建、群名本地筛选及按群 ID 查询、申请／邀请审批、资料与公告、本人群昵称、成员邀请／移除、管理员、权限、转让、禁言、退出／解散。提交依据 SDK 原生角色与权限复核。
- 共享媒体／文件查询使用对应会话的本地消息，完整查询成功后显示总数；不提供 Links 或共同群查询。
- 群头像支持查看、五张独立预设以及系统相册与相机，不提供颜色／Icon／文字生成器；上传后沿既有 `onUpdateTeam({ avatar })` 保存，取消编辑不上传。相册／拍照确认返回会提交，验收时需使用自控数据。
- 群 Notifications 为个人群消息免打扰，Pin 使用当前本地／云会话服务，Group mute 独立使用群禁言；无会话时不为开启 Pin 主动创建会话。

头像缓存与平台资源具有清理路径，上传／保存复核页面与账号；真实上传、跨端角色变化、审批和失败恢复仍需设备及服务端证据，不能用打开页面代替实际提交。

配置、英／阿／中资源、英文回退、阿语 RTL、手动浅／深黑白外观均归 Sample／Core。窗口只声明视觉意图，由 Sample 处理系统栏和安全区；RTC 经 `OsCapabilities` 进入可选装配，本 HAR 不导入 CallKit／NERtc。裁剪见 [Sample README](../imkit_sample_os/README.md#可选-callkit-裁剪)。

## 构建与检查

在 `NIM-WS-TS/` 执行，兼容／目标 API17，环境见 [总 README](../README.md)：

```sh
node --test nimkit_overseas/contact_ui_os/tests/*.test.cjs
node nimkit_overseas/chat_core_os/tools/architecture.cjs
node nimkit_overseas/chat_core_os/tools/routes.cjs --check
"$OVERSEAS_DEVECO_TOOLS/node/bin/node" "$OVERSEAS_DEVECO_TOOLS/hvigor/bin/hvigorw.js" --no-daemon assembleHar -p module=contact_ui_os -p product=default -p buildMode=debug
```

宿主测试检查权限、账号隔离、查询时序、头像清理及页面操作边界，不替代真实业务验收。当前限制和证据见 [总 README](../README.md#范围与验收边界)与[群专项记录](../docs/group-latest-20261210.md)。
