# Rapport de remplissage et de performances (2026-12-20 04:29)

## 1. Remplissage

Objectif : 1,000 utilisateurs, 3 tableaux chacun, 20 cartes par tableau, 3 événements d'historique en plus par carte. Lots de 1000 lignes, via MySQL Router.

| Table | Lignes | Temps | Vitesse |
|---|---|---|---|
| users | 1,000 | 0.2 s | 4,891 lignes/s |
| boards | 3,000 | 0.9 s | 3,457 lignes/s |
| board_columns | 9,000 | 1.8 s | 5,081 lignes/s |
| cards | 60,000 | 16.7 s | 3,586 lignes/s |
| card_ledger (hachée par le trigger) | 240,000 | 252.0 s | 952 lignes/s |

Durée totale du remplissage : **278.8 s**

## 2. Mêmes données sur les 3 nœuds ?

| Nœud | users | boards | cards | card_ledger | taille (Mo) |
|---|---|---|---|---|---|
| mysql1 | 1,000 | 3,000 | 60,000 | 240,000 | 129.2 |
| mysql2 | 1,000 | 3,000 | 60,000 | 240,000 | 141.3 |
| mysql3 | 1,000 | 3,000 | 60,000 | 240,000 | 144.3 |

## 3. Temps des requêtes (médiane sur 30 exécutions)

| Requête | Temps | Plan (EXPLAIN) |
|---|---|---|
| Connexion : utilisateur par nom | 0.49 ms | users: const, key=username, rows≈1 |
| Mes tableaux | 0.50 ms | boards: ref, key=fk_boards_owner, rows≈3 |
| Colonnes d'un tableau | 0.50 ms | board_columns: ref, key=fk_columns_board, rows≈3 |
| Cartes d'un tableau (jointure 2 tables) | 0.68 ms | bc: ref, key=fk_columns_board, rows≈3; c: ref, key=idx_cards_column_assignee, rows≈6 |
| Cartes d'une colonne | 0.58 ms | cards: ref, key=idx_cards_column_order, rows≈8 |
| Historique d'une carte | 0.56 ms | card_ledger: ref, key=idx_ledger_card, rows≈4 |
| Historique d'un tableau | 0.98 ms | card_ledger: ref, key=idx_ledger_board, rows≈80 |
| Charge par utilisateur (jointure 3 tables) | 30.20 ms | bc: ALL, key=none, rows≈8953; c: ref, key=idx_cards_column_assignee, rows≈6; u: eq_ref, key=PRIMARY, rows≈1 |
| Actions par type (tout l'historique) | 41.12 ms | card_ledger: index, key=idx_ledger_action, rows≈237037 |
| Vérification complète de l'historique (procédure stockée) | 16436 ms | 240,000 lignes vérifiées, première falsifiée : aucune |

