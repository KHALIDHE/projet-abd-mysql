# Démo : la table blockchain d'Oracle

L'application principale utilise MySQL (la base attribuée à notre groupe). Ce dossier garde la première version de l'historique, construite sur **Oracle Database 23ai Free**, pour comparer les deux bases dans le rapport.

| | Oracle 23ai | MySQL 8.4 (application principale) |
|---|---|---|
| Table d'historique non modifiable | native : `CREATE BLOCKCHAIN TABLE` | construite à la main : des triggers bloquent `UPDATE`/`DELETE` |
| Hash de chaque ligne chaîné à la ligne précédente | automatique (colonne cachée `ORABCTAB_HASH$`, SHA2-512) | calculé par un trigger avec `SHA2(..., 256)` |
| Vérification de l'intégrité | `DBMS_BLOCKCHAIN_TABLE.VERIFY_ROWS` | procédure stockée `verify_card_ledger` |
| Règles de conservation | `NO DROP UNTIL ...`, `NO DELETE UNTIL ...` | aucune (seulement les droits) |
| Coût | édition Free limitée (2 CPU, 2 Go de RAM, 12 Go de données) | gratuit, open source |

## Lancer

```
cd oracle-demo
docker compose up -d
docker exec -it kanban-oracle-demo sqlplus kanban/Kanban123@//localhost:1521/FREEPDB1
```

## Tests

```sql
INSERT INTO card_ledger (card_id, board_id, action, actor) VALUES (1, 1, 'CREATE', 'ali');
COMMIT;

-- Échoue avec ORA-05715 : l'historique ne peut pas être modifié
UPDATE card_ledger SET actor = 'hacker';

-- Recalcule chaque hash
SET SERVEROUTPUT ON
DECLARE n NUMBER;
BEGIN
  DBMS_BLOCKCHAIN_TABLE.VERIFY_ROWS(
    schema_name             => 'KANBAN',
    table_name              => 'CARD_LEDGER',
    number_of_rows_verified => n);
  DBMS_OUTPUT.PUT_LINE('verified rows: ' || n);
END;
/

-- Voir les colonnes cachées de la table blockchain
SELECT card_id, action, ORABCTAB_SEQ_NUM$, ORABCTAB_HASH$ FROM card_ledger;
```
