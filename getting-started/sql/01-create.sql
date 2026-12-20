-- =============================================================
-- 1. Create a database and its tables
--    docker exec -i mysql-single mysql -uroot -pRoot123! < sql/01-create.sql
-- =============================================================

DROP DATABASE IF EXISTS tutorial;

-- utf8mb4 = full Unicode (accents, Arabic, emoji); this is MySQL 8's default
CREATE DATABASE tutorial CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE tutorial;

-- InnoDB is the default engine: transactions, row locks, foreign keys, crash recovery
CREATE TABLE users (
  id         INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
  username   VARCHAR(50)  NOT NULL UNIQUE,
  email      VARCHAR(100),
  created_at DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE = InnoDB;

CREATE TABLE boards (
  id       INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
  name     VARCHAR(100) NOT NULL,
  owner_id INT          NOT NULL,
  CONSTRAINT fk_boards_owner FOREIGN KEY (owner_id) REFERENCES users (id)
) ENGINE = InnoDB;

CREATE TABLE board_columns (
  id         INT         NOT NULL AUTO_INCREMENT PRIMARY KEY,
  board_id   INT         NOT NULL,
  name       VARCHAR(50) NOT NULL,
  sort_order INT         NOT NULL,
  CONSTRAINT fk_columns_board FOREIGN KEY (board_id) REFERENCES boards (id) ON DELETE CASCADE
) ENGINE = InnoDB;

CREATE TABLE cards (
  id          INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
  column_id   INT          NOT NULL,
  title       VARCHAR(200) NOT NULL,
  sort_order  INT          NOT NULL,
  assignee_id INT,
  created_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_cards_column   FOREIGN KEY (column_id)   REFERENCES board_columns (id) ON DELETE CASCADE,
  CONSTRAINT fk_cards_assignee FOREIGN KEY (assignee_id) REFERENCES users (id) ON DELETE SET NULL
) ENGINE = InnoDB;

SHOW TABLES;
DESCRIBE cards;
