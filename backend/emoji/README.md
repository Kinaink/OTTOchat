# OTTOchat 表情市场后端（PHP + SQLite）

部署位置：`https://ulic.cc/core/emoji/`
客户端写死在 `lib/emoji_api.dart`（`https://ulic.cc/core/emoji/api.php`）。

## 部署

1. 把整个 `emoji/` 目录上传到网站 `core/emoji/`。
2. 确保 `data/` 目录可写（PHP 会自动创建 `data/emoji.sqlite` 并建表，无需手动导入 SQL）。
3. 建议复制 `config.example.php` 为 `config.php`，至少设置一个随机的 `admin_key`。
4. 浏览器打开 `https://ulic.cc/core/emoji/api.php?action=list` 应返回 `{"status":"success","data":[],...}`。
5. 管理页：`https://ulic.cc/core/emoji/admin.php`（输入 admin_key 后可下架/删除违规图集）。

## 安全与性能

- 身份：写操作与服务端操作都需 `uid + token`，token 通过 OttoHub 的 `/api/profile` 验证；
  验证结果按 token 哈希缓存 10 分钟，避免频繁请求官方接口。
- 只用 PDO 预处理语句，防 SQL 注入；输出统一 JSON，HTML 管理页转义防 XSS。
- 图片链接只接受 http(s) 且域名/后缀像图片（`img.ottohub.cn` 或常见图片后缀），长度限制 500。
- 仅存图片 URL，不上传/不存储图片文件本身，减少服务器负担。
- SQLite 开启 WAL、设置 busy_timeout；有索引；每用户最多 30 个图集、每图集最多 80 张表情。
- 同一条 token 验证结果缓存，降低高并发下对官方 API 的压力。

## 接口

| action | 方法 | 参数 | 说明 |
| --- | --- | --- | --- |
| `list` | GET | offset, limit(≤50), q | 已发布图集列表（公开） |
| `get` | POST | id, uid, token | 图集详情（含 stickers；未发布的只有作者能取） |
| `mine` | POST | uid, token | 我的图集（含草稿） |
| `create` | POST | uid, token, title, description, stickers[], published, author_name | 创建 |
| `update` | POST | uid, token, id, [title, description, stickers, published] | 修改/上下架 |
| `delete` | POST | uid, token, id | 删除 |

返回统一为 `{"status":"success",...}` 或 `{"status":"error","message":"..."}`。

## 未用 HTTPS 或 Nginx

`data/.htaccess` 已禁止 Apache 直接访问数据库文件。如用 Nginx，请在站点配置里加：

```nginx
location ~* ^/core/emoji/data/ { deny all; }
```

## 数据库结构

见 `db.sql`（首次请求自动建表，手动导入也可以）。
