<?php
// 简易管理页：查看所有图集、下架/删除（需要 config.php 里的 admin_key）
declare(strict_types=1);
require __DIR__ . '/lib.php';

$config = emoji_config();
$key = trim((string)($_POST['key'] ?? $_GET['key'] ?? ''));
$authed = $config['admin_key'] !== '' && hash_equals((string)$config['admin_key'], $key);
$msg = '';
$rows = [];

if ($authed) {
    try {
        $pdo = emoji_db();
        if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
            $act = (string)($_POST['act'] ?? '');
            $id = (int)($_POST['id'] ?? 0);
            if ($id > 0 && $act === 'toggle') {
                $st = $pdo->prepare('UPDATE packs SET published = 1 - published, updated_at = ? WHERE id = ?');
                $st->execute([time(), $id]);
                $msg = "已切换图集 #$id 的发布状态";
            } elseif ($id > 0 && $act === 'delete') {
                $st = $pdo->prepare('DELETE FROM packs WHERE id = ?');
                $st->execute([$id]);
                $msg = "已删除图集 #$id";
            }
        }
        $rows = $pdo->query('SELECT * FROM packs ORDER BY id DESC LIMIT 200')->fetchAll();
    } catch (Throwable $e) {
        $msg = '数据库错误，请检查 data/ 目录权限';
    }
}

function eh(string $s): string
{
    return htmlspecialchars($s, ENT_QUOTES, 'UTF-8');
}
?>
<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>OTTOchat 表情市场管理</title>
<style>
body{font-family:system-ui,sans-serif;max-width:760px;margin:24px auto;padding:0 16px;color:#222}
input{width:100%;box-sizing:border-box;padding:10px;border:1px solid #d0d7de;border-radius:8px}
button{background:#1677ff;color:#fff;border:0;border-radius:8px;padding:8px 14px;font-size:13px}
button.gray{background:#888} button.red{background:#e5484d}
.item{border-bottom:1px solid #eee;padding:10px 0;font-size:13px}
.item img{width:56px;height:56px;object-fit:cover;border-radius:8px;vertical-align:middle;margin-right:10px}
small{color:#888}
.msg{background:#eef6ff;border-radius:8px;padding:8px 12px;margin:8px 0;font-size:13px}
</style>
</head>
<body>
<h1>表情市场管理</h1>
<?php if ($msg !== ''): ?><div class="msg"><?= eh($msg) ?></div><?php endif; ?>
<?php if (!$authed): ?>
  <form method="get"><p><small>输入管理密钥（config.php 的 admin_key）</small></p>
  <input type="password" name="key" required><br><br><button type="submit">进入</button></form>
<?php else: ?>
  <p><small><?= count($rows) ?> 个图集 · <a href="admin.php?key=<?= urlencode($key) ?>">刷新</a></small></p>
  <?php foreach ($rows as $r): ?>
    <div class="item">
      <?php if ($r['cover'] !== ''): ?><img src="<?= eh($r['cover']) ?>" alt=""><?php endif; ?>
      <b><?= eh($r['title']) ?></b> #<?= (int)$r['id'] ?>
      <small>UID <?= (int)$r['uid'] ?> · <?= (int)$r['stickers_count'] ?> 张 · <?= ((int)$r['published'] === 1) ? '已发布' : '草稿' ?></small><br>
      <?= eh($r['description']) ?>
      <form method="post" style="display:inline">
        <input type="hidden" name="key" value="<?= eh($key) ?>">
        <input type="hidden" name="id" value="<?= (int)$r['id'] ?>">
        <button name="act" value="toggle" class="gray"><?= ((int)$r['published'] === 1) ? '下架' : '发布' ?></button>
        <button name="act" value="delete" class="red" onclick="return confirm('确定删除？')">删除</button>
      </form>
    </div>
  <?php endforeach; ?>
<?php endif; ?>
</body>
</html>
