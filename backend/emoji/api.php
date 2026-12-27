<?php
// OTTOchat 表情市场 API（PHP + SQLite）
// 部署到 https://ulic.cc/core/emoji/api.php
//
// 列表/读取：公开
// 我的/创建/修改/删除：uid + token（向 OttoHub 验证，10 分钟缓存）
declare(strict_types=1);

require __DIR__ . '/lib.php';

header('Cache-Control: no-store');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept');
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

try {
    $pdo = emoji_db();
    $config = emoji_config();
    $action = strtolower(trim((string)emoji_param('action', 'list')));

    switch ($action) {
        case 'list': {
            $offset = max(0, (int)emoji_param('offset', 0));
            $limit = (int)emoji_param('limit', 20);
            if ($limit < 1) $limit = 20;
            if ($limit > 50) $limit = 50;
            $q = trim((string)emoji_param('q', ''));
            $where = 'published = 1';
            $args = [];
            if ($q !== '') {
                $where .= " AND (title LIKE ? ESCAPE '\\' OR description LIKE ? ESCAPE '\\')";
                $like = '%' . str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], $q) . '%';
                $args[] = $like;
                $args[] = $like;
            }
            $cnt = $pdo->prepare("SELECT COUNT(*) FROM packs WHERE $where");
            $cnt->execute($args);
            $total = (int)$cnt->fetchColumn();
            $st = $pdo->prepare("SELECT id, uid, author_name, title, description, cover, stickers_count, published, created_at, updated_at
                FROM packs WHERE $where ORDER BY updated_at DESC, id DESC LIMIT ? OFFSET ?");
            $st->execute(array_merge($args, [$limit, $offset]));
            $data = [];
            foreach ($st->fetchAll() as $row) $data[] = emoji_pack_row($row);
            emoji_out(['status' => 'success', 'data' => $data, 'total' => $total,
                'has_more' => ($offset + count($data)) < $total]);
        }

        case 'get': {
            $id = (int)emoji_param('id', 0);
            if ($id <= 0) emoji_error('missing_id', 400);
            $st = $pdo->prepare('SELECT * FROM packs WHERE id = ?');
            $st->execute([$id]);
            $row = $st->fetch();
            if (!$row) emoji_error('not_found', 404);
            if ((int)$row['published'] !== 1) {
                // 未发布的只允许作者自己读取
                $uid = (int)emoji_param('uid', 0);
                $token = (string)emoji_param('token', '');
                if ($uid <= 0 || (int)$row['uid'] !== $uid || !emoji_verify($pdo, $uid, $token)) {
                    emoji_error('not_found', 404);
                }
            }
            emoji_out(['status' => 'success', 'data' => emoji_pack_row($row)]);
        }

        case 'mine': {
            $uid = emoji_require_auth($pdo);
            $st = $pdo->prepare('SELECT * FROM packs WHERE uid = ? ORDER BY updated_at DESC, id DESC');
            $st->execute([$uid]);
            $data = [];
            foreach ($st->fetchAll() as $row) $data[] = emoji_pack_row($row);
            emoji_out(['status' => 'success', 'data' => $data]);
        }

        case 'create': {
            $uid = emoji_require_auth($pdo);
            $title = trim((string)emoji_param('title', ''));
            $desc = trim((string)emoji_param('description', emoji_param('desc', '')));
            $published = (int)emoji_param('published', 1) ? 1 : 0;
            $authorName = trim((string)emoji_param('author_name', ''));
            if (emoji_slen($authorName) > 40) $authorName = '';
            if ($title === '') emoji_error('empty_title', 400);
            if (emoji_slen($title) > 60) emoji_error('title_too_long', 400);
            if (emoji_slen($desc) > 300) emoji_error('desc_too_long', 400);
            $stickers = emoji_normalize_stickers(emoji_param('stickers', []));
            if ($stickers === null) emoji_error('invalid_stickers', 400);
            if (count($stickers) === 0) emoji_error('empty_stickers', 400);

            $cnt = $pdo->prepare('SELECT COUNT(*) FROM packs WHERE uid = ?');
            $cnt->execute([$uid]);
            if ((int)$cnt->fetchColumn() >= (int)$config['max_packs_per_user']) {
                emoji_error('too_many_packs', 400);
            }

            $now = time();
            $st = $pdo->prepare('INSERT INTO packs (uid, author_name, title, description, stickers, stickers_count, cover, published, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
            $st->execute([
                $uid, $authorName, $title, $desc,
                json_encode($stickers, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
                count($stickers), $stickers[0], $published, $now, $now,
            ]);
            emoji_out(['status' => 'success', 'id' => (int)$pdo->lastInsertId()]);
        }

        case 'update': {
            $uid = emoji_require_auth($pdo);
            $id = (int)emoji_param('id', 0);
            if ($id <= 0) emoji_error('missing_id', 400);
            $st = $pdo->prepare('SELECT * FROM packs WHERE id = ?');
            $st->execute([$id]);
            $row = $st->fetch();
            if (!$row) emoji_error('not_found', 404);
            if ((int)$row['uid'] !== $uid) emoji_error('forbidden', 403);

            $sets = [];
            $args = [];
            if (emoji_param('title', null) !== null) {
                $title = trim((string)emoji_param('title', ''));
                if ($title === '') emoji_error('empty_title', 400);
                if (emoji_slen($title) > 60) emoji_error('title_too_long', 400);
                $sets[] = 'title = ?';
                $args[] = $title;
            }
            if (emoji_param('description', null) !== null || emoji_param('desc', null) !== null) {
                $desc = trim((string)emoji_param('description', emoji_param('desc', '')));
                if (emoji_slen($desc) > 300) emoji_error('desc_too_long', 400);
                $sets[] = 'description = ?';
                $args[] = $desc;
            }
            if (emoji_param('stickers', null) !== null) {
                $stickers = emoji_normalize_stickers(emoji_param('stickers', []));
                if ($stickers === null) emoji_error('invalid_stickers', 400);
                if (count($stickers) === 0) emoji_error('empty_stickers', 400);
                $sets[] = 'stickers = ?';
                $args[] = json_encode($stickers, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
                $sets[] = 'stickers_count = ?';
                $args[] = count($stickers);
                $sets[] = 'cover = ?';
                $args[] = $stickers[0];
            }
            if (emoji_param('published', null) !== null) {
                $sets[] = 'published = ?';
                $args[] = ((int)emoji_param('published', 1)) ? 1 : 0;
            }
            if (emoji_param('author_name', null) !== null) {
                $authorName = trim((string)emoji_param('author_name', ''));
                if (emoji_slen($authorName) <= 40) {
                    $sets[] = 'author_name = ?';
                    $args[] = $authorName;
                }
            }
            if (!$sets) emoji_error('nothing_to_update', 400);
            $sets[] = 'updated_at = ?';
            $args[] = time();
            $args[] = $id;
            $st = $pdo->prepare('UPDATE packs SET ' . implode(', ', $sets) . ' WHERE id = ?');
            $st->execute($args);
            emoji_out(['status' => 'success', 'id' => $id]);
        }

        case 'delete': {
            $uid = emoji_require_auth($pdo);
            $id = (int)emoji_param('id', 0);
            if ($id <= 0) emoji_error('missing_id', 400);
            $st = $pdo->prepare('SELECT uid FROM packs WHERE id = ?');
            $st->execute([$id]);
            $row = $st->fetch();
            if (!$row) emoji_error('not_found', 404);
            if ((int)$row['uid'] !== $uid) emoji_error('forbidden', 403);
            $st = $pdo->prepare('DELETE FROM packs WHERE id = ?');
            $st->execute([$id]);
            emoji_out(['status' => 'success']);
        }

        default:
            emoji_error('unknown_action', 400);
    }
} catch (Throwable $e) {
    emoji_error('server_error', 500);
}
