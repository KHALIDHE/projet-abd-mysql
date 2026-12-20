# Remplissage avec Faker + performances

`seed.py` remplit la base avec des données fictives réalistes (noms et phrases en français, dates sur 6 mois) en passant par MySQL Router, puis mesure le comportement du cluster.

```
docker compose run --rm seed
```

Plus ou moins de données : `docker compose run --rm -e USERS=2000 -e CARDS_PER_BOARD=50 seed`

| Variable | Défaut | Signification |
|---|---|---|
| `USERS` | 1000 | utilisateurs fictifs (tous se connectent avec `password123`) |
| `BOARDS_PER_USER` | 3 | tableaux par utilisateur |
| `CARDS_PER_BOARD` | 20 | cartes par tableau |
| `EVENTS_PER_CARD` | 3 | lignes d'historique en plus par carte (MOVE, ASSIGN, UPDATE), après son CREATE |
| `MODE` | `seed` | `measure` : ne remplit pas, mesure seulement (pour comparer avant/après) |
| `REPORT` | `seed-report.md` | nom du fichier de rapport |

Le rapport complet est enregistré dans [`results/`](results) : `seed-report.md` (dernier remplissage) et `after-optimization.md`.

## Nos résultats (taille par défaut, PC portable 16 Go, avant optimisation)

### Vitesse d'insertion

| Table | Lignes | Temps | Vitesse |
|---|---|---|---|
| users | 1 000 | 0,2 s | 4 627 lignes/s |
| boards | 3 000 | 1,1 s | 2 612 lignes/s |
| board_columns | 9 000 | 2,3 s | 3 983 lignes/s |
| cards | 60 000 | 11,2 s | 5 358 lignes/s |
| card_ledger | 240 000 | 188,2 s | **1 275 lignes/s** |

### Réplication

Après le remplissage, les 3 nœuds contenaient exactement les mêmes lignes (1 002 utilisateurs, 60 001 cartes, 240 002 lignes d'historique), environ 130 Mo chacun.

### Temps des requêtes (médiane sur 30 exécutions)

| Requête | Temps | Index utilisé |
|---|---|---|
| Connexion : utilisateur par nom | 0,50 ms | `username` (unique) |
| Mes tableaux | 0,58 ms | `fk_boards_owner` |
| Cartes d'un tableau (jointure 2 tables) | 0,79 ms | `fk_columns_board` + `idx_cards_column_order` |
| Historique d'une carte | 0,59 ms | `idx_ledger_card` |
| Historique d'un tableau | 1,01 ms | `idx_ledger_board` |
| Charge par utilisateur (jointure 3 tables) | 47,6 ms | aucun sur `board_columns.name` : **parcours complet** |
| Actions par type (tout l'historique) | 96,1 ms | aucun : **parcours complet** de 240 000 lignes |
| Vérification de tout l'historique | **11,9 s** | recalcule 240 000 hash SHA-256 |

Via l'API, avec un utilisateur fictif : page d'un tableau 0,13 s, historique d'un tableau 0,08 s, liste des utilisateurs 0,12 s, **vérification 17 s**.

## Ce que l'on observe

| Observation | Pourquoi |
|---|---|
| Les insertions dans l'historique sont environ 4 fois plus lentes que celles des cartes | chaque ligne passe par le trigger : verrou sur `ledger_head`, calcul du SHA-256, mise à jour de la tête. Le verrou fait passer les insertions une par une : c'est le prix d'une chaîne sans rupture. |
| Chaque écran de l'application reste autour de 1 ms dans la base | chaque requête utilise un index (clés étrangères et `idx_cards_column_order`) : elle lit quelques lignes, pas toute la table |
| Deux requêtes de rapport parcourent des tables entières | pas d'index sur `board_columns.name` ni sur `card_ledger.action` |
| La vérification prend plusieurs secondes et grandit avec l'historique | elle doit recalculer le hash de chaque ligne : l'intégrité a un coût. C'est la cible de l'étape d'optimisation. |
| La taille diffère un peu d'un nœud à l'autre (125 à 137 Mo) | chaque nœud organise ses propres pages de données ; les lignes sont identiques |

## Après optimisation

Ce que nous avons changé (index dans `db/init/01-schema.sql`, vérification dans `db/init/02-ledger.sql`, et le backend), puis mesuré à nouveau avec
`docker compose run --rm -e MODE=measure -e REPORT=after-optimization.md seed`.
Rapport complet : [`results/after-optimization.md`](results/after-optimization.md).

### Base de données

| Changement | Requête | Avant | Après |
|---|---|---|---|
| Index `idx_ledger_action (action)` | Actions par type | 96 à 409 ms, parcours complet | **42 ms**, lecture du petit index seulement |
| Index couvrant `idx_cards_column_assignee (column_id, assignee_id)` | Charge par utilisateur (jointure 3 tables) | 48 à 53 ms | **30 ms** |
| Essai d'un index sur `board_columns.name` | Charge par utilisateur | 50 ms | 66 ms : **plus lent**, retiré. Seulement 3 valeurs différentes : l'index ne filtre pas assez. |
| Vérification RAPIDE : seulement les lignes ajoutées depuis le dernier point de contrôle | Bouton Verify | 12 à 17 s | **60 à 90 ms** |
| Essai de la formule de hachage écrite directement dans la requête, au lieu d'appeler `ledger_hash()` pour chaque ligne | Vérification COMPLÈTE | 12 à 15 s | 12 à 13 s : gain trop faible pour garder deux copies de la formule ; la fonction reste la seule définition. C'est la fenêtre `LAG()` sur 240 000 lignes qui coûte le plus. |

### Backend (Hibernate)

| Changement | Appel de l'API | Requêtes SQL avant | Après |
|---|---|---|---|
| Relations en `LAZY` + `@EntityGraph` sur les requêtes qui en ont besoin | Ouvrir un tableau | 17 (une par carte pour sa colonne et son utilisateur : le **problème N+1**) | **3** |
| UPDATE regroupés (`hibernate.jdbc.batch_size`, `rewriteBatchedStatements`) | Déplacer une carte (renumérote la colonne) | chaque UPDATE envoyé seul | UPDATE regroupés par lots de 50 maximum (configuré ; non mesuré séparément) |
| Affichage des requêtes SQL désactivé par défaut (`SHOW_SQL=true` pour l'activer) | chaque appel | chaque requête affichée | rien d'affiché |

Ouvrir un tableau via l'API est passé de **0,14 s à 0,045 s**.

### Compromis de la vérification rapide

La vérification rapide ne recalcule que les nouvelles lignes, et contrôle que la ligne du point de contrôle n'a pas changé. Une modification d'une ligne **plus ancienne**, faite par un administrateur qui contourne aussi les triggers, n'est détectée que par la vérification **complète**. L'application propose d'abord la vérification rapide, et la complète dans la même fenêtre.
