# 正式发行与分发指南

## 1. 正式签名（必须）

当前开发构建使用 debug 签名，仅适合自用；**正式发布必须换自己的 keystore**，否则以后升级会因签名不一致而无法覆盖安装。

```bash
# 生成一次，妥善保管（丢失将无法给已安装用户升级）
keytool -genkeypair -v -keystore ottochat-release.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias ottochat -storepass 你的密码 -keypass 你的密码 \
  -dname "CN=OTTOchat, O=OTTOchat, C=CN"
```

在 `android/key.properties`（不要提交到仓库）：

```properties
storePassword=你的密码
keyPassword=你的密码
keyAlias=ottochat
storeFile=/绝对路径/ottochat-release.jks
```

仓库里的 `android/app/build.gradle.kts` 已经支持：存在 `android/key.properties` 时自动用其中的
`signingConfigs.release`（否则回退 debug，方便本地构建）。`keystore` / `key.properties` 已加入 `.gitignore`。

> 维护者注意：正式 keystore 与密码不要提交、不要发到公开渠道；丢失后无法给已安装用户升级。
> 当前维护者密钥保存在本机 `/root/workspace/ottochat-signing/`（含使用说明），请另行离线备份。

## 2. 发布前检查

- [ ] 更新 `pubspec.yaml` 的 `version`（如 `5.1.5+515`）和 `lib/update_checker.dart` 的 `kAppVersion`
- [ ] 更新 CHANGELOG 和 README
- [ ] 在真机上回归：登录、聊天、动态、通知、震动、保活
- [ ] 确认没有把 keystore、数据库密码、后台密钥提交进仓库
- [ ] 应用图标 / 名称 / 包名确认

## 3. 构建与签名

```bash
flutter clean
flutter pub get
flutter build apk --release --target-platform android-arm64
# 可选：App Bundle（上架应用商店）
flutter build appbundle --release
```

检查签名：`apksigner verify --verbose build/app/outputs/flutter-apk/app-release.apk`

## 4. 应用内更新

App 启动时请求 `https://ulic.cc/ottochat_update.json`，格式示例：

```json
{"version":"5.1.5","url":"https://example.com/download/OTTOchat-5.1.5.apk","notes":"更新内容","force":false}
```

新版本号大于 `kAppVersion` 时弹出更新提示并下载/打开链接。发布新包后更新该 JSON 即可。

## 5. 分发渠道

1. **GitCode Releases**：仓库 → Releases → 上传 APK 与源码压缩包，写更新说明；
2. **官网**（`www.ottohub.cn` / `ulic.cc`）：放置下载链接和更新说明，同时提供 `ottochat_update.json`；
3. **应用商店**（国内如应用宝/华为/小米/OPPO/vivo、海外如 Google Play）：通常需要
   - 软件著作权或应用备案信息；
   - 隐私政策链接（本项目已提供 `PRIVACY.md`，可放官网）；
   - 应用截图、图标、简短描述；
   - Google Play 需要 `.aab` 和签名上传密钥。
4. **酷安 / 社区发布**：适合早期用户反馈；注意遵守社区规则。

## 6. 域名与合规

- 若使用自建推送后台（`https://ulic.cc/core/`）：域名需备案、开启 HTTPS，数据库仅存必要信息；
- 服务器建议限制 `admin.php` 访问（IP 白名单或额外密码），及时更换 `admin_key`；
- 定期备份数据库。

## 7. 桌面/其它平台

本项目当前只针对 Android 维护。`web/`、`ios/` 等目录来自 Flutter 模板，未做适配，如需发布请自行验证。
