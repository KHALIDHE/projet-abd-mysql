# MySQL InnoDB Cluster (3 nœuds)

```
               backend / failover-test
                        │
                        ▼
              MySQL Router  :6446 (lecture-écriture)  :6447 (lecture seule)
                        │
        ┌───────────────┼───────────────┐
        ▼               ▼               ▼
     mysql1          mysql2          mysql3
    PRIMARY        SECONDARY       SECONDARY
        └──── Group Replication (mêmes données sur les 3) ────┘
```

| Élément | Rôle |
|---|---|
| `mysql1`, `mysql2`, `mysql3` | 3 serveurs MySQL 8.4. La Group Replication garde les mêmes données sur les trois. L'un est **PRIMARY** (accepte les écritures), les autres sont **SECONDARY** (copies en lecture seule). |
| `cluster-setup` | tâche ponctuelle qui exécute `setup-cluster.js` avec MySQL Shell : crée le cluster la première fois, et le répare après un arrêt complet |
| `router` | MySQL Router. L'application se connecte toujours à `router:6446`, qui transmet au primaire actuel. Si le primaire change, le router suit. |
| `failover-test` | client Python qui insère une ligne toutes les 0,2 s et compte les écritures perdues pendant les pannes |

## Fichiers

| Fichier | Rôle |
|---|---|
| `setup-cluster.js` | créer / redémarrer / réparer le cluster (MySQL Shell, JavaScript) |
| `status.js` | afficher le rôle et l'état de chaque nœud |
| `failover-test/inserter.py` | client d'INSERT en continu pour le test de bascule |

## Vérifier l'état du cluster

```
docker exec -i kanban-mysql1 mysqlsh --js --no-wizard --uri root:Root123!@mysql1:3306 < cluster/status.js
```

```
NODE            ROLE        STATE
mysql1:3306     PRIMARY     ONLINE
mysql2:3306     SECONDARY   ONLINE
mysql3:3306     SECONDARY   ONLINE
```

La même chose en SQL, sur n'importe quel nœud :

```sql
SELECT MEMBER_HOST, MEMBER_ROLE, MEMBER_STATE FROM performance_schema.replication_group_members;
```

## Test de bascule

Terminal 1, lancer le client d'insertion :

```
docker compose run --rm failover-test
```

Terminal 2, provoquer les pannes :

| Étape | Commande | Ce qu'on voit dans le terminal 1 |
|---|---|---|
| 1. Perte du primaire | `docker stop kanban-mysql1` | `WRITE FAILED`, puis `PRIMARY is mysql2` (ou mysql3) |
| 2. Retour du nœud | `docker start kanban-mysql1` | rien : mysql1 revient tout seul comme SECONDARY |
| 3. Perte du cluster entier | `docker stop kanban-mysql1 kanban-mysql2 kanban-mysql3` | toutes les écritures échouent |
| 4. Redémarrage des nœuds | `docker start kanban-mysql1 kanban-mysql2 kanban-mysql3` | toujours en échec : le groupe est hors ligne |
| 5. Reprise | `docker compose up cluster-setup` | `BACK after ...s` |

`Ctrl+C` dans le terminal 1 affiche le bilan.

### Nos résultats

| Événement | Écritures impossibles pendant | Écritures perdues |
|---|---|---|
| Arrêt du primaire `mysql1` | **0,3 s** (mysql2 est devenu primaire) | 1 |
| Redémarrage de `mysql1` | 0 s (revenu automatiquement comme secondaire) | 0 |
| Arrêt des 3 nœuds, puis reprise | 78,5 s (le temps où nous l'avons laissé arrêté, plus le redémarrage) | 389 |

Après le test, les 3 nœuds contenaient exactement les mêmes 434 lignes : **chaque écriture acceptée par le cluster a été conservée sur tous les nœuds**. Les écritures perdues sont uniquement celles envoyées pendant qu'il n'y avait aucun primaire.

## Après un redémarrage du PC ou de Docker

Tous les nœuds se sont arrêtés en même temps : le groupe est hors ligne. Lancer :

```
docker compose up -d
```

`cluster-setup` s'exécute à nouveau et redémarre le cluster après l'arrêt complet.
