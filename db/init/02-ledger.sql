-- =============================================================
-- Tamper-evident history of card actions (table card_ledger, see 01-schema.sql)
-- MySQL has no blockchain table (Oracle does: CREATE BLOCKCHAIN TABLE), so it is built here:
--
--   1. ledger_head          the hash of the newest ledger row
--   2. ledger_checkpoint    how far the last successful verification went
--   3. ledger_hash()        SHA-256 of a row, chained to the previous row's hash
--   4. INSERT trigger       fills prev_hash and row_hash: the app never computes hashes
--   5. UPDATE/DELETE triggers   refuse any change to history
--   6. verify_card_ledger() recomputes the chain (QUICK: new rows only, FULL: every row)
-- =============================================================

-- 1. One row holding the hash of the newest ledger row.
--    Inserts lock it, so two inserts at the same time never fork the chain,
--    and verification compares it with the last row, so deleting the newest row is detected.
CREATE TABLE ledger_head (
  id        TINYINT  NOT NULL PRIMARY KEY,
  last_hash CHAR(64)
) ENGINE = InnoDB;

INSERT INTO ledger_head (id, last_hash) VALUES (1, NULL);

-- 2. Each successful verification saves the last row it covered.
--    A QUICK verification then only re-checks the rows added after it.
CREATE TABLE ledger_checkpoint (
  id           BIGINT      NOT NULL AUTO_INCREMENT PRIMARY KEY,
  last_id      BIGINT      NOT NULL,                  -- newest ledger row covered
  last_hash    CHAR(64)    NOT NULL,                  -- its row_hash at that moment
  rows_checked BIGINT      NOT NULL,
  full_check   BOOLEAN     NOT NULL,
  checked_at   DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6)
) ENGINE = InnoDB;

DELIMITER //

-- 3. The fingerprint of one ledger row. The only place where the formula is written.
CREATE FUNCTION ledger_hash(
  p_prev    CHAR(64),
  p_card    BIGINT,
  p_board   BIGINT,
  p_action  VARCHAR(20),
  p_actor   VARCHAR(50),
  p_details VARCHAR(4000),
  p_created DATETIME(6)
) RETURNS CHAR(64)
  DETERMINISTIC NO SQL
BEGIN
  RETURN SHA2(CONCAT_WS('|',
           IFNULL(p_prev, 'GENESIS'),
           p_card, p_board, p_action, p_actor,
           IFNULL(p_details, ''),
           DATE_FORMAT(p_created, '%Y-%m-%d %H:%i:%s.%f')), 256);
END //

-- 4. Every new row is linked to the newest one
CREATE TRIGGER card_ledger_before_insert
BEFORE INSERT ON card_ledger
FOR EACH ROW
BEGIN
  DECLARE v_prev CHAR(64) DEFAULT NULL;

  -- Lock the head: a second insert waits here until the first one commits
  SELECT last_hash INTO v_prev FROM ledger_head WHERE id = 1 FOR UPDATE;

  SET NEW.created_at = IFNULL(NEW.created_at, NOW(6));
  SET NEW.prev_hash  = v_prev;
  SET NEW.row_hash   = ledger_hash(v_prev, NEW.card_id, NEW.board_id, NEW.action,
                                   NEW.actor, NEW.details, NEW.created_at);

  UPDATE ledger_head SET last_hash = NEW.row_hash WHERE id = 1;
END //

-- 5. History can never be changed or removed through SQL
CREATE TRIGGER card_ledger_no_update
BEFORE UPDATE ON card_ledger
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'card_ledger is append-only: UPDATE is not allowed';
END //

CREATE TRIGGER card_ledger_no_delete
BEFORE DELETE ON card_ledger
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'card_ledger is append-only: DELETE is not allowed';
END //

-- 6. Verification
--    p_full      TRUE  = check every row
--                FALSE = check only the rows added since the last successful verification
--    p_verified  rows checked and found correct
--    p_first_bad id of the first tampered row; NULL if intact; (last id + 1) if rows were removed at the end
CREATE PROCEDURE verify_card_ledger(IN p_full BOOLEAN, OUT p_verified BIGINT, OUT p_first_bad BIGINT)
BEGIN
  DECLARE v_from_id   BIGINT   DEFAULT 0;      -- rows with id > v_from_id are checked
  DECLARE v_from_hash CHAR(64) DEFAULT NULL;   -- prev_hash expected on the first checked row
  DECLARE v_cp_id     BIGINT   DEFAULT NULL;
  DECLARE v_cp_hash   CHAR(64) DEFAULT NULL;
  DECLARE v_head      CHAR(64);
  DECLARE v_last      CHAR(64);
  DECLARE v_max       BIGINT;

  SET p_first_bad = NULL;

  -- a) QUICK: start after the last checkpoint, if the checkpoint row is still untouched
  IF NOT p_full THEN
    SELECT last_id, last_hash INTO v_cp_id, v_cp_hash
    FROM ledger_checkpoint ORDER BY id DESC LIMIT 1;

    IF v_cp_id IS NOT NULL THEN
      IF EXISTS (SELECT 1 FROM card_ledger WHERE id = v_cp_id AND row_hash = v_cp_hash) THEN
        SET v_from_id = v_cp_id;
        SET v_from_hash = v_cp_hash;
      ELSE
        SET p_first_bad = v_cp_id;
      END IF;
    END IF;
  END IF;

  -- b) Each checked row: correct hash, and pointing to the row just before it
  IF p_first_bad IS NULL THEN
    SELECT MIN(id) INTO p_first_bad
    FROM (
      SELECT id, prev_hash, row_hash, card_id, board_id, action, actor, details, created_at,
             LAG(row_hash, 1, v_from_hash) OVER (ORDER BY id) AS expected_prev
      FROM card_ledger
      WHERE id > v_from_id
    ) AS chain
    WHERE row_hash <> ledger_hash(prev_hash, card_id, board_id, action, actor, details, created_at)
       OR NOT (prev_hash <=> expected_prev);
  END IF;

  -- c) The newest row must match the head (catches rows deleted at the end)
  SELECT row_hash, id INTO v_last, v_max FROM card_ledger ORDER BY id DESC LIMIT 1;
  IF p_first_bad IS NULL THEN
    SELECT last_hash INTO v_head FROM ledger_head WHERE id = 1;
    IF NOT (v_head <=> v_last) THEN
      SET p_first_bad = IFNULL(v_max, 0) + 1;
    END IF;
  END IF;

  SELECT COUNT(*) INTO p_verified
  FROM card_ledger
  WHERE id > v_from_id AND (p_first_bad IS NULL OR id < p_first_bad);

  -- d) Intact: save a checkpoint, so the next QUICK verification starts here
  IF p_first_bad IS NULL AND v_max IS NOT NULL THEN
    INSERT INTO ledger_checkpoint (last_id, last_hash, rows_checked, full_check)
    VALUES (v_max, v_last, p_verified, p_full);
  END IF;
END //

DELIMITER ;
