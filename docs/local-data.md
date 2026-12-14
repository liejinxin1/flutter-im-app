# 本地数据层

> 目标：把聊天缓存、用户资料、好友关系和设置从“临时 JSON”迁移到可演进的本地数据库，同时保持未来替换 IM SDK 或接入业务服务器的边界。

## 当前实现

- SQLite 数据库：`agora_im.sqlite`
- 入口：`lib/data/local/app_database.dart`
- Store：`lib/data/local/sqlite_local_store.dart`
- 平台选择：
  - Android/iOS/桌面：SQLite
  - Web：`SharedPreferences` fallback
- 旧版本 SharedPreferences 数据在首次读取时按 key 自动提升到 SQLite，避免升级后丢缓存。

## Schema 概览

```text
kv               key-value，承接现有分页/outbox/设置等缓存
profiles         account_id + user_id + nickname/avatar/remark
friendships      account_id + user_id + remark + status
friend_requests  account_id + target_key + payload + occurred_at
conversations    account_id + conversation_id + payload + last_activity
messages         account_id + conversation_id + message_id + payload + sent_at
```

`profiles` 已由 `SqliteProfileRepository` 作为资料缓存主路径；包含昵称、头像、手机号、邮箱、生日、性别和备注。编辑自己的资料时先通过 `UserDirectory.updateUserProfile` 更新 Agora，再写本地 `profiles` 表；查询他人资料时优先读缓存，好友详情/群成员页会强制向 Agora 刷新字段，但刷新时会保留本地联系人备注（Agora 用户信息不包含备注）。`friendships` 由 `FriendCache` 作为联系人/备注缓存，写入联系人时只更新昵称/头像/备注，不会覆盖手机号、邮箱、生日、性别。

清空某个会话的聊天记录时，会在账号作用域的 kv 里写下 `cache.cleared_before.v1.{userId}.{conversationId}`。之后读缓存、SDK 本地库或服务器漫游，都会丢掉这个时间点及更早的消息。删除好友会先走同一条清空路径，再从 `friendships` 删掉这条关系。黑名单存在 IM 服务端，不写入本地表。

`messages` 已接入 `SqliteChatMessageStore`：消息按 `account_id + conversation_id + message_id` 逐条写入，`payload` 保存内容 JSON，数据库不做条数或会话数裁剪。打开聊天页时只查询最近 30 条用于首屏，后续历史通过分页加载并按需写入数据库。旧的整段会话 JSON 缓存会在首次读取时惰性迁移到 `messages` 表。发送成功后本地乐观行（`id == clientId`）和服务端行会同时存在；读取和再次写入时按 `clientId` 合并，并删掉被替换的那条，重新进入会话不会先画出两条一样的气泡。图片的本地路径记在附件路径缓存里，键是消息 id，同一条发送也会记在 clientId 下。读取时按这两个键合并回消息体；合并乐观行和服务端行时保留已有本地路径。打开会话还会用 SDK 本地消息库补齐路径，并在画出气泡前解析已经在本机的图片，避免先显示未下载占位。

## 分层边界

```text
UI / ViewModel
  ↓
ChatRepository / ContactRepository / ProfileRepository / AppSettings
  ↓
AgoraChatRepository / AgoraContactRepository / PrefsProfileRepository ...
  ↓
ChatConnection → ChatService
  ↓
AgoraChatService → agora_chat_sdk
```

- UI 不 import SQLite、Agora SDK 或 SharedPreferences。
- `ChatService` 是 IM 传输 seam；未来业务服务器版本实现同样的接口。
- `ProfileRepository` 是用户资料 seam；资料编辑先调用 `UserDirectory.updateUserProfile` 更新 Agora 用户属性，再写本地 `profiles` 表。
- `UserDirectory` 是资料同步 seam：未来业务服务器版本可以实现 `loadUserProfiles` 从业务服务器读取、`updateUserProfile` 更新业务服务器，再刷新本地 `profiles` 表；UI 和 SQLite 仓库不需要改。
- `ContactRepository` 是好友关系/备注/申请 seam；当前 SDK 实现负责动作，本地缓存负责离线可见。
- 消息内容仍用 `ChatMessageContent` + envelope，不把 SDK body 写进数据库。

## 仍待完成

- 业务服务器模式下，由服务器返回资料/好友关系，SQLite 只作为只读缓存。
- 将消息 payload 从 JSON 列逐步拆成可索引的摘要列（当前按 conversation + sent_at 建索引）。
- 迁移旧 SharedPreferences 后清理旧 key（当前是惰性迁移并删除旧 key）。
- 资料/好友/备注编辑页面。

## 为什么现在只做到这一步

先把“数据库后端 + 平台选择 + 旧数据迁移 + 仓库边界”落稳，比直接重写所有仓库风险低。下一步可以逐仓库替换，不需要一次性改 UI 或消息协议。
