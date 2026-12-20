-- =============================================================
-- 5. Features that make MySQL 8 special, each with a test
-- =============================================================
USE tutorial;

-- 5.1 JSON: store documents, query inside them, and index a JSON field
ALTER TABLE cards
  ADD COLUMN meta JSON,
  ADD COLUMN priority INT GENERATED ALWAYS AS (meta->>'$.priority') STORED,   -- generated column
  ADD INDEX idx_cards_priority (priority);                                    -- index on a JSON field
UPDATE cards SET meta = JSON_OBJECT('priority', id % 3 + 1, 'labels', JSON_ARRAY('abd', 'mysql'));
SELECT title, meta->>'$.labels[0]' AS first_label, priority FROM cards WHERE priority = 1;
EXPLAIN SELECT title FROM cards WHERE priority = 1;          -- uses idx_cards_priority

-- 5.2 Instant DDL: adding a column only changes metadata, even on a huge table
--     (not possible on a table with a FULLTEXT index, so it is done before 5.6)
ALTER TABLE cards ADD COLUMN archived BOOLEAN NOT NULL DEFAULT FALSE, ALGORITHM = INSTANT;

-- 5.3 CHECK constraints (since 8.0.16)
ALTER TABLE cards ADD CONSTRAINT chk_sort_order CHECK (sort_order > 0);
-- fails on purpose: ERROR 3819 Check constraint 'chk_sort_order' is violated
-- UPDATE cards SET sort_order = 0 WHERE id = 1;

-- 5.4 Window functions: rank cards inside each column without GROUP BY
SELECT bc.name AS column_name, c.title,
       ROW_NUMBER() OVER (PARTITION BY c.column_id ORDER BY c.sort_order) AS position,
       COUNT(*)     OVER (PARTITION BY c.column_id)                       AS in_column
FROM cards c JOIN board_columns bc ON bc.id = c.column_id;

-- 5.5 Recursive CTE: generate the next 7 days (useful for reports with empty days)
WITH RECURSIVE days AS (
  SELECT CURDATE() AS day
  UNION ALL
  SELECT day + INTERVAL 1 DAY FROM days WHERE day < CURDATE() + INTERVAL 6 DAY
)
SELECT day, DAYNAME(day) AS weekday FROM days;

-- 5.6 Full-text search: find words, ranked by relevance
ALTER TABLE cards ADD FULLTEXT INDEX ft_cards_title (title);
SELECT title, MATCH(title) AGAINST ('report slides') AS relevance
FROM cards
WHERE MATCH(title) AGAINST ('report slides')
ORDER BY relevance DESC;

-- 5.7 Invisible index: test the impact of removing an index without dropping it
ALTER TABLE cards ALTER INDEX idx_cards_priority INVISIBLE;
EXPLAIN SELECT title FROM cards WHERE priority = 1;          -- now: full scan
ALTER TABLE cards ALTER INDEX idx_cards_priority VISIBLE;

-- 5.8 EXPLAIN ANALYZE: the real execution plan, with times
EXPLAIN ANALYZE
SELECT b.name, COUNT(c.id) FROM boards b
JOIN board_columns bc ON bc.board_id = b.id
LEFT JOIN cards c ON c.column_id = bc.id
GROUP BY b.id;

-- 5.9 Roles: group privileges, then give the role to users
CREATE ROLE IF NOT EXISTS tutorial_reader;
GRANT SELECT ON tutorial.* TO tutorial_reader;
CREATE USER IF NOT EXISTS 'reader'@'%' IDENTIFIED BY 'Reader123!' DEFAULT ROLE tutorial_reader;
SHOW GRANTS FOR 'reader'@'%' USING tutorial_reader;
