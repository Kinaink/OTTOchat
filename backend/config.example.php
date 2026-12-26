<?php
// 复制为 config.php 并填写你自己的数据库信息与后台密钥
return [
    // MySQL（推荐）。如用 SQLite 可改成：'sqlite:' . __DIR__ . '/push.sqlite'
    'db_dsn'  => 'mysql:host=localhost;dbname=ottochat_push;charset=utf8mb4',
    'db_user' => 'your_db_user',
    'db_pass' => 'your_db_password',
    // 管理密钥：发推送和后台页面都要用它，务必改成随机长字符串
    'admin_key' => 'change-this-to-a-long-random-string',
];
