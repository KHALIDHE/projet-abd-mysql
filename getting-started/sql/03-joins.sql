-- =============================================================
-- 3. Joins: combine the 4 tables
-- =============================================================
USE tutorial;

-- INNER JOIN (3 tables): every card with its column and board
SELECT b.name AS board, bc.name AS column_name, c.title
FROM cards c
JOIN board_columns bc ON bc.id = c.column_id
JOIN boards b         ON b.id  = bc.board_id
ORDER BY b.name, bc.sort_order, c.sort_order;

-- LEFT JOIN: keep cards without assignee (assignee shows NULL)
SELECT c.title, u.username AS assignee
FROM cards c
LEFT JOIN users u ON u.id = c.assignee_id;

-- LEFT JOIN + IS NULL: users who have no card at all
SELECT u.username
FROM users u
LEFT JOIN cards c ON c.assignee_id = u.id
WHERE c.id IS NULL;

-- GROUP BY + aggregates (4 tables): number of cards per board and column
SELECT b.name AS board, bc.name AS column_name, COUNT(c.id) AS cards
FROM boards b
JOIN board_columns bc ON bc.board_id = b.id
LEFT JOIN cards c     ON c.column_id = bc.id
GROUP BY b.id, bc.id
ORDER BY b.name, bc.sort_order;

-- HAVING filters groups: users with at least 2 cards
SELECT u.username, COUNT(*) AS cards
FROM users u JOIN cards c ON c.assignee_id = u.id
GROUP BY u.id
HAVING COUNT(*) >= 2;

-- Subquery: the board owner of each card
SELECT c.title,
       (SELECT u.username FROM users u JOIN boards b ON b.owner_id = u.id
        JOIN board_columns bc ON bc.board_id = b.id WHERE bc.id = c.column_id) AS board_owner
FROM cards c;
