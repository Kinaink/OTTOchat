# OTTOchat

> OTTOhub 社区的第三方 Android 聊天客户端，使用 Flutter 编写。

一个简洁、轻量的社区聊天 / 动态客户端：私聊、聊天室、动态、收藏、图片查看、系统通知与后台保活。
界面为简洁的 Material 3 蓝色主题，布局干净，操作直接。

## 功能

- 🔐 账号登录、会话保持
- 💬 私聊消息（2 秒轮询）、图片发送与查看、消息撤回、备注、聊天背景
- 🌐 全站聊天室（WebSocket 实时 + 历史消息）
- ✨ 动态（信息流 / 发布 / 评论 / 点赞 / 收藏 / 4000+ 内容模糊处理）
- 🔎 本地正则搜索联系人（用户名 / 备注 / UID）
- 🔔 系统通知：新消息弹窗、点击跳转、头像、声音与**震动提醒开关**
- 表情包：本地表情（调用 OttoHub 图片上传）+ 在线表情（表情市场下载 JSON 图集）+ 自建表情市场后台
- 📦 表情市场后端（PHP + SQLite）见 [backend/emoji/README.md](backend/emoji/README.md)
- 🛡 后台保活：前台服务 + 电池白名单引导，划掉 App 也能继续收消息
- 🖼 图片加载失败的「审核中＆处理中」占位，每 5 秒自动重试
- 📢 可选的**自建推送后台**（PHP + SQL），可主动弹系统通知（类似闲鱼活动弹窗）
- 🎨 简单动画、左侧边缘滑动返回、预测型返回手势

## 界面预览

> 可在此处替换为你的应用截图。

## 下载安装

- 最新 APK 见仓库的 **Releases** 页面。
- 需要 Android 7.0（API 24）及以上。

## 构建

环境要求：

- Flutter（Dart SDK ^3.12）
- Android SDK（platform 37、build-tools 36）
- JDK 17

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

> 发布给用户前请使用你自己的正式签名（见 [docs/RELEASE.md](docs/RELEASE.md)），
> 不要使用 debug 签名或公开自己的 keystore。

## 目录结构

```
lib/
  api.dart              OTTOhub API 封装（12 秒超时 / GET 自动重试）
  session.dart          登录会话
  notification_service.dart  系统通知 / 通知渠道 / 推送弹窗
  push_service.dart     自建推送后台轮询客户端
  sound_store.dart      提示音与震动开关
  keepalive.dart        前台服务保活桥接
  pages/                各页面（消息、动态、聊天、聊天室、我的……）
  widgets/              头像、网络图片、自定义分页等
backend/                可选的 PHP + SQL 推送后台（见 backend/README.md）
backend/emoji/          可选的 PHP + SQLite 表情市场后台（见 backend/emoji/README.md）
android/                Android 原生部分（保活服务、引擎常驻）
docs/RELEASE.md         正式发行与分发指南
```

## 自建推送后台

见 [backend/README.md](backend/README.md)。部署后在 `lib/push_service.dart` 中确认 `baseUrl` 指向你的接口地址即可。

## 声明

- 本项目是社区第三方客户端，与 OTTOhub 官方无关；接口由 `api.ottohub.cn` 提供，如接口变动可能需要自行适配。
- 请遵守当地法律法规及目标网站的使用条款，不要将本项目用于骚扰、垃圾信息等用途。
- 推送后台的「推送」是主动通知功能，请仅用于必要的公告，并尊重用户。

## 许可证

[MIT](LICENSE)
