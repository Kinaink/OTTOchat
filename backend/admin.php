<?php
// 简易推送管理页：部署后访问 https://ulic.cc/core/admin.php
declare(strict_types=1);

$config = require __DIR__ . '/config.php';
$messages = [];

function h(string $s): string
{
    return htmlspecialchars($s, ENT_QUOTES, 'UTF-8');
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $key = trim((string)($_POST['key'] ?? ''));
    if ($key !== '' && hash_equals((string)$config['admin_key'], $key)) {
        try {
            $pdo = new PDO($config['db_dsn'], $config['db_user'] ?? null, $config['db_pass'] ?? null, [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            ]);
            $title = trim((string)($_POST['title'] ?? ''));
            $body = trim((string)($_POST['body'] ?? ''));
            $url = trim((string)($_POST['url'] ?? ''));
            $uid = (int)($_POST['uid'] ?? 0);
            if ($title === '' || $body === '') {
                $messages[] = '标题和内容不能为空';
            } else {
                $isSqlite = $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite';
                $now = $isSqlite ? "datetime('now','localtime')" : 'NOW()';
                $stmt = $pdo->prepare(
                    "INSERT INTO pushes (title, body, url, target_uid, created_at)
                     VALUES (?, ?, ?, ?, $now)"
                );
                $stmt->execute([$title, $body, $url, $uid]);
                $messages[] = '已创建推送 #' . $pdo->lastInsertId() . '，客户端 5 秒内会收到';
            }
        } catch (Throwable $e) {
            $messages[] = '数据库错误，请检查 config.php';
        }
    } else {
        $messages[] = '管理密钥错误';
    }
}

$pushes = [];
$devices = 0;
if (!empty($_GET['key']) && hash_equals((string)$config['admin_key'], (string)$_GET['key'])) {
    try {
        $pdo = new PDO($config['db_dsn'], $config['db_user'] ?? null, $config['db_pass'] ?? null, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        ]);
        $pushes = $pdo->query('SELECT * FROM pushes ORDER BY id DESC LIMIT 30')->fetchAll();
        $devices = (int)$pdo->query('SELECT COUNT(*) FROM devices')->fetchColumn();
    } catch (Throwable $e) {
    }
}
$key = (string)($_POST['key'] ?? $_GET['key'] ?? '');
?>
<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>OTTOchat 推送后台</title>
<style>
body{font-family:system-ui,sans-serif;max-width:640px;margin:24px auto;padding:0 16px;color:#222}
h1{font-size:20px} label{display:block;margin-top:12px;font-size:13px;color:#555}
input,textarea{width:100%;box-sizing:border-box;padding:10px;border:1px solid #d0d7de;border-radius:8px;font-size:14px;margin-top:4px}
button{margin-top:16px;background:#1677ff;color:#fff;border:0;border-radius:8px;padding:10px 18px;font-size:14px}
.msg{background:#eef6ff;border-radius:8px;padding:8px 12px;margin:8px 0;font-size:13px}
.item{border-bottom:1px solid #eee;padding:8px 0;font-size:13px}
.item b{font-size:14px}
small{color:#888}
</style>
</head>
<body>
<h1>OTTOchat 推送后台</h1>
<?php foreach ($messages as $m): ?><div class="msg"><?= h($m) ?></div><?php endforeach; ?>
<form method="post">
  <label>管理密钥</label>
  <input type="password" name="key" value="<?= h($key) ?>" required>
  <label>标题</label>
  <input name="title" maxlength="120" required>
  <label>内容</label>
  <textarea name="body" rows="3" required></textarea>
  <label>点击打开的链接（可空）</label>
  <input name="url" placeholder="https://...">
  <label>目标用户 UID（0 = 所有用户）</label>
  <input name="uid" type="number" value="0" min="0">
  <button type="submit">发送推送</button>
</form>
<?php if ($pushes): ?>
<h2 style="font-size:16px;margin-top:28px">最近推送（共 <?= $devices ?> 台设备）</h2>
<?php foreach ($pushes as $p): ?>
  <div class="item"><b><?= h($p['title']) ?></b> <small>#<?= (int)$p['id'] ?> · UID <?= (int)$p['target_uid'] === 0 ? '全部' : (int)$p['target_uid'] ?> · <?= h($p['created_at']) ?></small><br><?= nl2br(h($p['body'])) ?></div>
<?php endforeach; ?>
<?php endif; ?>
<p><small>提示：发送后客户端最多 5 秒弹出系统通知。需要客户端保持后台保活。</small></p>
</body>
</html>
