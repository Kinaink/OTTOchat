<?php
// OTTOchat 表情市场公共库（PHP 7.4+ / PDO SQLite）
declare(strict_types=1);

function emoji_config(): array
{
    static $config = null;
    if ($config !== null) return $config;
    $config = [
        'db' => __DIR__ . '/data/emoji.sqlite',
        'verify_token' => true,
        'profile_url' => 'https://api.ottohub.cn/api/profile',
        'admin_key' => '',
        'max_stickers' => 80,
        'max_packs_per_user' => 30,
        'token_cache_seconds' => 600,
    ];
    if (is_file(__DIR__ . '/config.php')) {
        $c = require __DIR__ . '/config.php';
        if (is_array($c)) $config = array_merge($config, $c);
    }
    return $config;
}

function emoji_out($arr, int $code = 200): void
{
    http_response_code($code);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($arr, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function emoji_error(string $message, int $code = 400): void
{
    emoji_out(['status' => 'error', 'message' => $message], $code);
}

function emoji_db(): PDO
{
    static $pdo = null;
    if ($pdo !== null) return $pdo;
    $config = emoji_config();
    $dbFile = $config['db'];
    if (strpos($dbFile, 'sqlite:') === 0) $dbFile = substr($dbFile, 7);
    $dir = dirname($dbFile);
    if (!is_dir($dir)) @mkdir($dir, 0775, true);
    $pdo = new PDO('sqlite:' . $dbFile, null, null, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ]);
    $pdo->exec('PRAGMA journal_mode=WAL');
    $pdo->exec('PRAGMA synchronous=NORMAL');
    $pdo->exec('PRAGMA busy_timeout=5000');
    $pdo->exec("CREATE TABLE IF NOT EXISTS packs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uid INTEGER NOT NULL,
        author_name TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        stickers TEXT NOT NULL DEFAULT '[]',
        stickers_count INTEGER NOT NULL DEFAULT 0,
        cover TEXT NOT NULL DEFAULT '',
        published INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
    )");
    $pdo->exec('CREATE INDEX IF NOT EXISTS idx_packs_feed ON packs(published, updated_at)');
    $pdo->exec('CREATE INDEX IF NOT EXISTS idx_packs_uid ON packs(uid)');
    $pdo->exec("CREATE TABLE IF NOT EXISTS auth_cache (
        token_hash TEXT PRIMARY KEY,
        uid INTEGER NOT NULL,
        checked_at INTEGER NOT NULL
    )");
    return $pdo;
}

function emoji_input(): array
{
    static $data = null;
    if ($data !== null) return $data;
    $raw = file_get_contents('php://input');
    if (is_string($raw) && $raw !== '') {
        $d = json_decode($raw, true);
        if (is_array($d)) {
            $data = $d;
            return $data;
        }
    }
    $data = $_POST;
    return $data;
}

function emoji_param(string $key, $default = null)
{
    $in = emoji_input();
    if (array_key_exists($key, $in)) return $in[$key];
    if (isset($_POST[$key])) return $_POST[$key];
    if (isset($_GET[$key])) return $_GET[$key];
    return $default;
}

function emoji_slen(string $s): int
{
    if (function_exists('mb_strlen')) return (int)mb_strlen($s, 'UTF-8');
    return strlen($s);
}

function emoji_image_url(string $url): bool
{
    if ($url === '' || strlen($url) > 500) return false;
    if (!preg_match('#^https?://#i', $url)) return false;
    if (preg_match('#^https?://img\.ottohub\.cn/#i', $url)) return true;
    return (bool)preg_match('#\.(jpe?g|png|gif|webp)(\?.*)?$#i', $url);
}

/** 规范化为纯 URL 数组；无效返回 null */
function emoji_normalize_stickers($raw): ?array
{
    if (is_string($raw)) {
        $decoded = json_decode($raw, true);
        $raw = is_array($decoded) ? $decoded : null;
    }
    if (!is_array($raw)) return null;
    $config = emoji_config();
    $max = max(1, (int)$config['max_stickers']);
    $out = [];
    $seen = [];
    foreach ($raw as $it) {
        $url = is_array($it) ? ($it['url'] ?? '') : $it;
        $url = trim((string)$url);
        if (!emoji_image_url($url)) return null;
        if (isset($seen[$url])) continue;
        $seen[$url] = true;
        $out[] = $url;
        if (count($out) >= $max) break;
    }
    return $out;
}

function emoji_http_get(string $url): string
{
    if (function_exists('curl_init')) {
        $ch = curl_init($url);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_CONNECTTIMEOUT, 5);
        curl_setopt($ch, CURLOPT_TIMEOUT, 8);
        curl_setopt($ch, CURLOPT_HTTPHEADER, ['Accept: application/json']);
        $raw = curl_exec($ch);
        curl_close($ch);
        return $raw === false ? '' : (string)$raw;
    }
    $ctx = stream_context_create([
        'http' => [
            'method' => 'GET',
            'timeout' => 8,
            'header' => "Accept: application/json\r\n",
            'ignore_errors' => true,
        ],
    ]);
    $raw = @file_get_contents($url, false, $ctx);
    return $raw === false ? '' : (string)$raw;
}

/** 验证 uid + token（结果缓存，默认 10 分钟） */
function emoji_verify(PDO $pdo, int $uid, string $token): bool
{
    $config = emoji_config();
    if (empty($config['verify_token'])) return $uid > 0;
    $token = trim($token);
    if ($uid <= 0 || $token === '') return false;

    $hash = hash('sha256', $token);
    $ttl = (int)$config['token_cache_seconds'];
    $st = $pdo->prepare('SELECT uid, checked_at FROM auth_cache WHERE token_hash = ?');
    $st->execute([$hash]);
    $row = $st->fetch();
    if ($row && (time() - (int)$row['checked_at']) < $ttl) {
        return (int)$row['uid'] === $uid;
    }

    $raw = emoji_http_get($config['profile_url'] . '?token=' . rawurlencode($token));
    if ($raw === '') return false;
    $data = json_decode($raw, true);
    if (!is_array($data)) return false;
    $status = $data['status'] ?? '';
    if ($status !== '' && $status !== 'success' && $status !== 'ok') return false;

    $got = null;
    foreach (['uid', 'data.uid', 'data.user.uid', 'data.user_id', 'user_id'] as $path) {
        $cur = $data;
        $ok = true;
        foreach (explode('.', $path) as $seg) {
            if (is_array($cur) && array_key_exists($seg, $cur)) {
                $cur = $cur[$seg];
            } else {
                $ok = false;
                break;
            }
        }
        if ($ok && (is_int($cur) || is_string($cur)) && (string)$cur !== '') {
            $got = (string)$cur;
            break;
        }
    }
    if ($got !== null) {
        if ($got !== (string)$uid) return false;
    } else {
        // 接口没返回 uid 时：至少有成功状态或资料字段才信任
        if ($status !== 'success' && $status !== 'ok'
            && !isset($data['data']) && !isset($data['username']) && !isset($data['user_name'])) {
            return false;
        }
    }

    $ins = $pdo->prepare('INSERT INTO auth_cache (token_hash, uid, checked_at) VALUES (?, ?, ?)
        ON CONFLICT(token_hash) DO UPDATE SET uid = excluded.uid, checked_at = excluded.checked_at');
    $ins->execute([$hash, $uid, time()]);
    return true;
}

/** 要求写权限：返回 uid */
function emoji_require_auth(PDO $pdo): int
{
    $config = emoji_config();
    $uid = (int)emoji_param('uid', 0);
    $token = (string)emoji_param('token', '');
    if ($uid <= 0) emoji_error('invalid_uid', 400);
    if ($token === '') emoji_error('missing_token', 401);
    $adminKey = trim((string)emoji_param('key', ''));
    if ($adminKey !== '' && !empty($config['admin_key'])
        && hash_equals((string)$config['admin_key'], $adminKey)) {
        return $uid;
    }
    if (!emoji_verify($pdo, $uid, $token)) emoji_error('error_token', 401);
    return $uid;
}

function emoji_pack_row(array $row): array
{
    $out = [
        'id' => (int)$row['id'],
        'uid' => (int)$row['uid'],
        'author_name' => (string)$row['author_name'],
        'title' => (string)$row['title'],
        'description' => (string)$row['description'],
        'cover' => (string)$row['cover'],
        'stickers_count' => (int)$row['stickers_count'],
        'published' => (int)$row['published'],
        'created_at' => (int)$row['created_at'],
        'updated_at' => (int)$row['updated_at'],
    ];
    if (array_key_exists('stickers', $row)) {
        $list = json_decode((string)$row['stickers'], true);
        $out['stickers'] = is_array($list) ? $list : [];
    }
    return $out;
}
