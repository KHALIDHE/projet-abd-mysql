-- =============================================================
-- Security policy
--
--   Principle: each program gets its own account with only the rights it needs.
--
--   Role                 Rights                                             Given to
--   kanban_app_role      read/write the 4 app tables, read + ADD history,   kanban_app (backend)
--                        run the verification
--   kanban_report_role   read everything, change nothing                    kanban_report (analysis)
--   kanban_backup_role   what Percona XtraBackup needs, no data change      kanban_backup (backups)
--
--   All 3 accounts: encrypted connections only (TLS), locked for 1 day after
--   5 wrong passwords, and passwords checked by the validate_password component.
--   root is kept for administration and cluster management only.
-- =============================================================

-- Password strength: at least 10 characters, with upper and lower case, a digit and a symbol.
-- The component is installed here; its settings (policy MEDIUM, length 10) are startup options
-- of every node in docker-compose.yml, so all 3 nodes apply the same rules.
INSTALL COMPONENT 'file://component_validate_password';

-- ---------------------------------------------------------- roles

CREATE ROLE kanban_app_role, kanban_report_role, kanban_backup_role;

-- Backend: normal work on the app tables
GRANT SELECT, INSERT, UPDATE, DELETE ON kanban.users         TO kanban_app_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON kanban.boards        TO kanban_app_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON kanban.board_columns TO kanban_app_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON kanban.cards         TO kanban_app_role;
-- History: read and append only (no UPDATE, no DELETE, even without the triggers)
GRANT SELECT, INSERT ON kanban.card_ledger                   TO kanban_app_role;
GRANT EXECUTE ON PROCEDURE kanban.verify_card_ledger         TO kanban_app_role;

-- Reporting: read only
GRANT SELECT ON kanban.* TO kanban_report_role;

-- Backups (Percona XtraBackup): copy files and lock for a consistent copy, never change data
GRANT BACKUP_ADMIN, RELOAD, PROCESS, LOCK TABLES, REPLICATION CLIENT ON *.* TO kanban_backup_role;
GRANT SELECT ON performance_schema.log_status                TO kanban_backup_role;
GRANT SELECT ON performance_schema.keyring_component_status  TO kanban_backup_role;
GRANT SELECT ON performance_schema.replication_group_members TO kanban_backup_role;

-- ---------------------------------------------------------- accounts

CREATE USER 'kanban_app'@'%'    IDENTIFIED BY 'KanbanApp123!'
  DEFAULT ROLE kanban_app_role    REQUIRE SSL FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
CREATE USER 'kanban_report'@'%' IDENTIFIED BY 'KanbanReport123!'
  DEFAULT ROLE kanban_report_role REQUIRE SSL FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
CREATE USER 'kanban_backup'@'%' IDENTIFIED BY 'KanbanBackup123!'
  DEFAULT ROLE kanban_backup_role REQUIRE SSL FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;

GRANT kanban_app_role    TO 'kanban_app'@'%';
-- Also granted directly: MySQL hides a procedure's parameters from accounts that only get
-- EXECUTE through a role, and the Java driver (Connector/J) needs them to call the procedure.
GRANT EXECUTE ON PROCEDURE kanban.verify_card_ledger TO 'kanban_app'@'%';
GRANT kanban_report_role TO 'kanban_report'@'%';
GRANT kanban_backup_role TO 'kanban_backup'@'%';
