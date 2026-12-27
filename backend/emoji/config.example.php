<?php
// 复制为 config.php 后按需修改（不复制也能用：默认 SQLite 在 data/emoji.sqlite）
return [
    // SQLite 数据库路径（绝对路径或相对本目录）
    'db' => __DIR__ . '/data/emoji.sqlite',
    // 向 OttoHub 验证 token（强烈建议保持 true）
    'verify_token' => true,
    'profile_url' => 'https://api.ottohub.cn/api/profile',
    // 管理密钥（用于 admin.php 与 admin_delete），留空则禁用管理员操作
    'admin_key' => '',
    // 每个图集最多表情数、每个用户最多图集数
    'max_stickers' => 80,
    'max_packs_per_user' => 30,
    // token 验证结果缓存秒数（降低对 OttoHub 的请求）
    'token_cache_seconds' => 600,
];
