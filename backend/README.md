# OTTOchat 简易推送后台（PHP + SQL）

客户端每 5 秒请求一次，拉到推送就弹出系统通知（类似闲鱼的活动消息弹窗）。点击通知可打开链接。

## 部署到 https://ulic.cc/core/

1. 把本目录所有文件上传到网站根目录的 `core/` 下（`api.php` 最终地址为 `https://ulic.cc/core/api.php`）。
2. 创建一个 MySQL 数据库（utf8mb4），导入 `db.sql`：
   ```bash
   mysql -u你的用户 -p 你的数据库 < db.sql
   ```
3. 复制 `config.example.php` 为 `config.php`，填好 `db_dsn` / `db_user` / `db_pass`，并把 `admin_key` 改成一串随机长密钥。
4. 浏览器打开 `https://ulic.cc/core/admin.php`，输入密钥即可发推送。
5. 验证接口：
   ```bash
   curl 'https://ulic.cc/core/api.php?action=poll&uid=1&token=test'
   # 期望：{"ok":true,"data":[]}
   ```
6. 发一条测试推送（把 KEY 换成你的 admin_key）：
   ```bash
   curl -X POST https://ulic.cc/core/api.php -d 'action=send&key=KEY&title=测试&body=你好&uid=0'
   ```
   客户端（已登录、保活）5 秒内会收到系统通知弹窗。

## 接口说明

| 接口 | 参数 | 说明 |
| --- | --- | --- |
| `action=register` | uid, token | 登记设备（轮询时也会自动登记） |
| `action=poll` | uid, token | 拉取未送达推送（每次最多 5 条），返回 `data:[{id,title,body,url}]` |
| `action=send` | key, title, body, url, uid | 发送推送，`uid=0` 表示所有用户 |

- 每台设备对同一条推送只收到一次（`deliveries` 表去重）。
- 需要 HTTPS；若用 SQLite，把 `db_dsn` 改为 `sqlite:/绝对路径/push.sqlite`，并自行建表。
- 客户端地址写死在 `lib/push_service.dart` 的 `baseUrl`，换了域名要改那里。
