-- OTTOchat 简易推送后台数据库（MySQL 5.7+/8.0，utf8mb4）
CREATE TABLE IF NOT EXISTS devices (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  uid BIGINT NOT NULL,
  token_hash CHAR(64) NOT NULL,
  created_at DATETIME NOT NULL,
  last_seen DATETIME NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uniq_device (uid, token_hash),
  KEY idx_uid (uid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS pushes (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  title VARCHAR(120) NOT NULL,
  body TEXT NOT NULL,
  url VARCHAR(500) NOT NULL DEFAULT '',
  target_uid BIGINT NOT NULL DEFAULT 0 COMMENT '0 = 所有用户',
  created_at DATETIME NOT NULL,
  PRIMARY KEY (id),
  KEY idx_target (target_uid, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS deliveries (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  push_id BIGINT NOT NULL,
  uid BIGINT NOT NULL,
  delivered_at DATETIME NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uniq_delivery (push_id, uid),
  KEY idx_uid (uid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
