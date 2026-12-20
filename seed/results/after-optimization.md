# Rapport de performances (2026-12-20 03:31)

## 2. Mêmes données sur les 3 nœuds ?

| Nœud | users | boards | cards | card_ledger | taille (Mo) |
|---|---|---|---|---|---|
| mysql1 | 1,002 | 3,001 | 60,001 | 240,005 | 137.2 |
| mysql2 | 1,002 | 3,001 | 60,001 | 240,005 | 137.2 |
| mysql3 | 1,002 | 3,001 | 60,001 | 240,005 | 126.2 |

## 3. Temps des requêtes (médiane sur 30 exécutions)

| Requête | Temps | Plan (EXPLAIN) |
|---|---|---|
| Connexion : utilisateur par nom | 0.49 ms | users: const, key=username, rows≈1 |
| Mes tableaux | 0.51 ms | boards: ref, key=fk_boards_owner, rows≈3 |
| Colonnes d'un tableau | 0.59 ms | board_columns: ref, key=fk_columns_board, rows≈3 |
| Cartes d'un tableau (jointure 2 tables) | 0.70 ms | bc: ref, key=fk_columns_board, rows≈3; c: ref, key=idx_cards_column_order, rows≈5 |
| Cartes d'une colonne | 0.57 ms | cards: ref, key=idx_cards_column_order, rows≈7 |
| Historique d'une carte | 0.56 ms | card_ledger: ref, key=idx_ledger_card, rows≈4 |
| Historique d'un tableau | 1.08 ms | card_ledger: ref, key=idx_ledger_board, rows≈80 |
| Charge par utilisateur (jointure 3 tables) | 30.64 ms | bc: ALL, key=none, rows≈8953; c: ref, key=idx_cards_column_assignee, rows≈6; u: eq_ref, key=PRIMARY, rows≈1 |
| Actions par type (tout l'historique) | 41.78 ms | card_ledger: index, key=idx_ledger_action, rows≈235700 |
| Vérification complète de l'historique (procédure stockée) | 13477 ms | 240,005 lignes vérifiées, première falsifiée : aucune |

