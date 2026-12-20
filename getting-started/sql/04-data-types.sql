-- =============================================================
-- 4. MySQL data types, and strict mode
-- =============================================================
USE tutorial;

CREATE TABLE type_demo (
  -- numbers
  tiny_int     TINYINT,                 -- -128..127 (1 byte)
  small_int    SMALLINT,                -- 2 bytes
  normal_int   INT,                     -- 4 bytes, about ±2.1 billion
  big_int      BIGINT UNSIGNED,         -- 8 bytes, 0..18 446 744 073 709 551 615
  price        DECIMAL(10, 2),          -- exact: money
  ratio        DOUBLE,                  -- approximate floating point
  is_done      BOOLEAN,                 -- alias of TINYINT(1)
  flags        BIT(8),
  -- text
  code         CHAR(3),                 -- fixed length
  title        VARCHAR(200),            -- variable length
  notes        TEXT,                    -- up to 64 KB
  status       ENUM('todo', 'doing', 'done'),
  tags         SET('urgent', 'bug', 'feature'),
  raw_bytes    VARBINARY(16),
  -- dates and times
  birthday     DATE,
  starts_at    TIME,
  happened_at  DATETIME(6),             -- with microseconds, no time zone
  updated_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,  -- stored in UTC
  school_year  YEAR,
  -- structured
  data         JSON,                    -- validated JSON document
  location     POINT SRID 4326          -- geographic point
);

INSERT INTO type_demo VALUES (
  127, 32000, 2000000000, 18446744073709551615, 1999.99, 0.1 + 0.2, TRUE, b'10100001',
  'MAR', 'Configure the cluster', 'A long text...', 'doing', 'urgent,feature', UNHEX('CAFE'),
  '2004-05-17', '08:30:00', '2026-12-20 10:15:30.123456', DEFAULT, 2026,
  '{"priority": 1, "labels": ["db", "cluster"]}', ST_GeomFromText('POINT(34.02 -6.84)', 4326)
);

SELECT tiny_int, big_int, price, ratio, is_done, BIN(flags) AS flags, status, tags,
       HEX(raw_bytes) AS raw_bytes, happened_at, data->>'$.labels[1]' AS second_label,
       ST_AsText(location) AS location
FROM type_demo;

-- Strict mode (default): invalid values are refused instead of silently changed.
-- Each of these fails on purpose:
--   ERROR 1264 Out of range value   INSERT INTO type_demo (tiny_int) VALUES (300);
--   ERROR 1406 Data too long        INSERT INTO type_demo (code) VALUES ('ABCD');
--   ERROR 1265 Data truncated       INSERT INTO type_demo (status) VALUES ('blocked');
--   ERROR 3140 Invalid JSON         INSERT INTO type_demo (data) VALUES ('{not json}');
SELECT @@sql_mode AS sql_mode;
