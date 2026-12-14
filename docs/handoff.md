# 交接说明

> 覆盖 2026-12-13 至 2026-12-14 的对话结论。下次接手先读本文，再看 [current-status.md](current-status.md)。不要把下面已经否决的做法重新做一遍。

## 已推到 origin/main

| 提交 | 内容 |
|---|---|
| `9f30a0b` | 重新进入会话不再闪重复气泡、不再先出未下载图片；网络历史关掉后仍显示本机消息 |
| `155a665` | 页面壳、好友资料操作、长按虚化 |
| `5088607` | 语音/文件/未下载图片长按不再崩溃 |

## 聊天记录怎么加载

- 「更多」里的「显示网络聊天记录」默认开启。缺省值就是 true。
- 开启时：先画本机缓存，再拉服务器漫游。已经在屏幕上的气泡不要被网络页整表替换，只追加屏幕上没有的消息。第一次滚到底用 `jumpTo`，不要动画。
- 关闭时：不要调用 `fetchHistoryMessagesByOption`。会话列表读的是 SDK 本地库，聊天页也必须读 SDK 本地库（`loadLocalMessages`），不能只读应用 SQLite。`loadOlder` 在开关关闭时继续走本地。
- 同一条发出的消息按 `clientId` 合并。附件路径同时记在消息 id 和 `clientId` 上。合并时保留已有本地路径。空字符串当作没有路径。

## 好友资料

页面走 `FriendDetailViewModel`，只依赖 `ProfileRepository`、`ContactRepository`、`ChatRepository`。换 SDK 时只改 `ChatService` 实现。

- 清空聊天记录只作用于这台设备。kv 键 `cache.cleared_before.v1.{userId}.{conversationId}` 是水位，这个时间点及更早的消息即使重新打开网络历史也不再出现。不会删掉对方设备上的消息。正在打开的会话通过 `conversationCleared` 立刻变空。
- 黑名单是 Agora 服务端单向名单（`addUserToBlockList`）。对方的单聊不再投递过来，自己仍可以给对方发。群聊不受影响，不要在客户端再滤掉群消息。
- 删除好友先清空本机会话，再 `deleteContact`，然后只弹出资料页。
- 确认框用圆角白底和胶囊按钮，和资料页退出登录的浅红按钮同一套，不要用系统默认弹窗配一块实心大红按钮。

## 长按消息

- 背后虚化，被按住的那条消息在浮层里再画一份，所以只有它保持清晰。菜单贴在消息上方，空间不够就放到下方。菜单宽度按实际操作收缩，不要固定 344，也不要把每个按钮都钉成同样宽度后再留一大块空白。
- 浮层在聊天页 Scaffold 外面。语音、文件、未下载图片的 `InkWell` 必须包在 `Material(type: MaterialType.transparency)` 里，否则长按直接抛 `No Material widget found`。文字消息没有这个问题，改动时仍要用语音消息回归。

## 页面壳

只抽了用到两次以上的三块，放在 `lib/ui/core/widgets/`：

- `FeaturePage`：渐变顶栏、返回、内容最大宽度、底部安全区。个人资料和「更多」用 `embedded: true`，不要再套一层 Scaffold。会话列表的顶栏由外壳绘制，不要再包 `FeaturePage`。
- `PageStatus`：加载、可重试失败、空状态。
- `ProfileField`：个人资料的紧凑行，好友资料的白卡片。

表单和详情宽 760，列表宽 820。不要再扩成通用组件库，也不要为简单 CRUD 加 use-case 层。

## 不要做

- 不要拆 `ConversationViewModel`（时间线和附件预取仍在一起），除非用户明确要求。
- 不要恢复更早一次未完成的架构拆分：领域仓库重切、`AppShell` 重写、改写 `AGENTS.md` 的大重构。那些待办已经过时。
- 不要加注册、音视频通话、推送，除非单独开范围。
- 不要在 widget 里调用 Agora SDK、`dart:io`、`image_picker`、`record`、`audioplayers`。
- 用户没说提交或推送时，不要 commit，也不要 push。推 `main` 需要用户明确要求。
- 常规 Android/iOS 改动不要跑 `flutter build web`。
- 用户用中文沟通。说明直接说结论，少用「不是 A，而是 B」这种对照句。

## 验证

```shell
dart format lib test
flutter analyze
flutter test
```

本机 shell 是 PowerShell，命令用分号连接，不要用 `&&`。测试用 `test/support/fakes.dart`，不要初始化真实 Agora SDK 或 SharedPreferences。
