-- =============================================================
-- 2. Insert, read, update, delete (CRUD) and transactions
-- =============================================================
USE tutorial;

-- INSERT: several rows in one statement
INSERT INTO users (username, email) VALUES
  ('ali',  'ali@example.com'),
  ('sara', 'sara@example.com'),
  ('omar', NULL);

INSERT INTO boards (name, owner_id) VALUES ('Final project', 1), ('Personal', 2);

INSERT INTO board_columns (board_id, name, sort_order) VALUES
  (1, 'To Do', 1), (1, 'In Progress', 2), (1, 'Done', 3),
  (2, 'To Do', 1), (2, 'In Progress', 2), (2, 'Done', 3);

INSERT INTO cards (column_id, title, sort_order, assignee_id) VALUES
  (1, 'Write the report',       1, 1),
  (1, 'Prepare the slides',     2, 2),
  (2, 'Configure the cluster',  1, 2),
  (3, 'Choose the database',    1, NULL),
  (4, 'Buy a new laptop',       1, 2);

-- SELECT: filter, sort, limit
SELECT id, username, email FROM users WHERE email IS NOT NULL ORDER BY username;

-- UPDATE: move "Write the report" to In Progress (column 2)
UPDATE cards SET column_id = 2 WHERE title = 'Write the report';
SELECT title, column_id FROM cards WHERE title = 'Write the report';

-- DELETE: the foreign key with ON DELETE CASCADE removes the board's columns and cards too
DELETE FROM boards WHERE name = 'Personal';
SELECT COUNT(*) AS cards_left FROM cards;

-- TRANSACTION: both changes are kept together, or neither (ROLLBACK cancels them)
START TRANSACTION;
  UPDATE cards SET assignee_id = 3 WHERE id = 3;
  UPDATE cards SET assignee_id = 3 WHERE id = 4;
  SELECT id, assignee_id FROM cards WHERE id IN (3, 4);   -- changed, inside the transaction
ROLLBACK;
SELECT id, assignee_id FROM cards WHERE id IN (3, 4);     -- back as before

-- Constraints protect the data: these statements fail on purpose
--   duplicate username      -> ERROR 1062 Duplicate entry
--   card in a missing column -> ERROR 1452 foreign key constraint fails
-- INSERT INTO users (username) VALUES ('ali');
-- INSERT INTO cards (column_id, title, sort_order) VALUES (999, 'Nowhere', 1);
