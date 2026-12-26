<?php
// OTTOchat 简易推送接口（PHP 7.4+，PDO）
// 部署位置示例：https://ulic.cc/core/api.php
declare(strict_types=1);

$config = require __DIR__ . '/config.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

function respond(bool $ok, $data = null, ?string $error = null): void
{
    echo json_encode(['ok' => $ok, 'data' => $data, 'error' => $error], JSON_UNESCAPED_UNICODE);
    exit;
}

function db(array $config): PDO
{
    $pdo = new PDO($config['db_dsn'], $config['db_user'] ?? null, $config['db_pass'] ?? null, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ]);
    return $pdo;
}

function isSqlite(PDO $pdo): bool
{
    return $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'sqlite';
}

function nowExpr(PDO $pdo): string
{
    return isSqlite($pdo) ? "datetime('now','localtime')" : 'NOW()';
}

function param(string $name, string $default = ''): string
{
    if (isset($_POST[$name])) return trim((string)$_POST[$name]);
    if (isset($_GET[$name])) return trim((string)$_GET[$name]);
    return $default;
}

function requireAdmin(array $config): void
{
    $key = param('key', $_SERVER['HTTP_X_ADMIN_KEY'] ?? '');
    if ($key === '' || !hash_equals((string)$config['admin_key'], $key)) {
        http_response_code(403);
        respond(false, null, 'forbidden');
    }
}

function touchDevice(PDO $pdo, int $uid, string $token): void
{
    if ($uid <= 0 || $token === '') return;
    $hash = hash('sha256', $token);
    $now = nowExpr($pdo);
    if (isSqlite($pdo)) {
        $stmt = $pdo->prepare(
            "INSERT INTO devices (uid, token_hash, created_at, last_seen)
             VALUES (:uid, :h, $now, $now)
             ON CONFLICT(uid, token_hash) DO UPDATE SET last_seen = $now"
        );
    } else {
        $stmt = $pdo->prepare(
            "INSERT INTO devices (uid, token_hash, created_at, last_seen)
             VALUES (:uid, :h, NOW(), NOW())
             ON DUPLICATE KEY UPDATE last_seen = NOW()"
        );
    }
    $stmt->execute([':uid' => $uid, ':h' => $hash]);
}

try {
    $action = param('action');
    $pdo = db($config);

    switch ($action) {
        case 'register':
            $uid = (int)param('uid');
            $token = param('token');
            if ($uid <= 0 || $token === '') respond(false, null, 'bad_request');
            touchDevice($pdo, $uid, $token);
            respond(true, ['registered' => true]);

        case 'poll':
            $uid = (int)param('uid');
            $token = param('token');
            if ($uid <= 0 || $token === '') respond(false, null, 'bad_request');
            // 首次轮询自动登记设备（客户端没调 register 也能收到）
            touchDevice($pdo, $uid, $token);

            // 只拉该用户还没送达过的推送，每次最多 5 条
            $stmt = $pdo->prepare(
                'SELECT p.id, p.title, p.body, p.url, p.created_at
                 FROM pushes p
                 WHERE (p.target_uid = 0 OR p.target_uid = :uid)
                   AND NOT EXISTS (
                     SELECT 1 FROM deliveries d
                     WHERE d.push_id = p.id AND d.uid = :uid2
                   )
                 ORDER BY p.id ASC
                 LIMIT 5'
            );
            $stmt->execute([':uid' => $uid, ':uid2' => $uid]);
            $rows = $stmt->fetchAll();

            if ($rows) {
                $insSql = isSqlite($pdo)
                    ? "INSERT OR IGNORE INTO deliveries (push_id, uid, delivered_at)
                       VALUES (:pid, :uid, datetime('now','localtime'))"
                    : 'INSERT IGNORE INTO deliveries (push_id, uid, delivered_at)
                       VALUES (:pid, :uid, NOW())';
                $ins = $pdo->prepare($insSql);
                foreach ($rows as $r) {
                    $ins->execute([':pid' => $r['id'], ':uid' => $uid]);
                }
            }
            respond(true, $rows);

        case 'send':
            requireAdmin($config);
            $title = param('title');
            $body = param('body');
            $url = param('url');
            $target = (int)param('uid', '0');
            if ($title === '' || $body === '') respond(false, null, 'empty_message');
            $now = nowExpr($pdo);
            $stmt = $pdo->prepare(
                "INSERT INTO pushes (title, body, url, target_uid, created_at)
                 VALUES (:t, :b, :u, :uid, $now)"
            );
            $stmt->execute([':t' => $title, ':b' => $body, ':u' => $url, ':uid' => $target]);
            respond(true, ['id' => (int)$pdo->lastInsertId()]);

        default:
            respond(false, null, 'unknown_action');
    }
} catch (Throwable $e) {
    http_response_code(500);
    respond(false, null, 'server_error');
}
