# Sauvegardes vers MinIO (S3)

Le service `backup` sauvegarde automatiquement le nœud **mysql3** du cluster dans un bucket MinIO.

```
mysql3 ──► conteneur backup ──► MinIO  bucket "kanban-backups"
           (XtraBackup, tar)            ├── hot/chain-<date>/00-full-<date>.xbstream.gz
                                        │                    01-inc-<date>.xbstream.gz
                                        │                    02-inc-<date>.xbstream.gz
                                        └── cold/cold-<date>.tar.gz
```

## Les 3 types de sauvegarde

| Type | Comment | MySQL s'arrête ? | Fréquence par défaut |
|---|---|---|---|
| **Complète à chaud** | Percona XtraBackup copie les fichiers de données pendant que MySQL tourne, plus le redo log écrit pendant la copie : le résultat est cohérent | non | une fois par jour |
| **Incrémentale** | XtraBackup copie seulement les pages modifiées depuis la sauvegarde précédente (il retient la position, le **LSN**) | non | toutes les heures |
| **À froid** | arrêter mysql3, archiver son dossier de données avec `tar`, le redémarrer | seulement mysql3 : l'application continue sur les 2 autres nœuds, et mysql3 rattrape son retard au redémarrage | une fois par semaine |

Les sauvegardes partent directement vers MinIO (`xtrabackup | gzip | mc pipe`), sans jamais être stockées sur le disque du conteneur.

**Pourquoi mysql3 ?** C'est normalement un SECONDARY : les sauvegardes ne chargent pas le PRIMARY. Toutes les sauvegardes viennent du même nœud, car une incrémentale ne s'applique que sur une complète du même nœud. Si mysql3 est PRIMARY au moment d'une sauvegarde à froid, elle est sautée pour éviter une bascule.

Le service utilise le compte limité **`kanban_backup`** (voir `db/init/03-security.sql`), pas root.

## Commandes

| Commande | Action |
|---|---|
| `docker compose exec backup backup full` | sauvegarde complète à chaud maintenant (commence une nouvelle chaîne) |
| `docker compose exec backup backup incremental` | sauvegarde incrémentale maintenant |
| `docker compose exec backup backup cold` | sauvegarde à froid maintenant |
| `docker compose exec backup backup list` | lister les sauvegardes dans MinIO |
| `docker compose exec backup backup restore-test hot` | restaurer la dernière chaîne (complète + incrémentales) et la vérifier |
| `docker compose exec backup backup restore-test cold` | restaurer la dernière sauvegarde à froid et la vérifier |
| `docker logs -f kanban-backup` | suivre le planificateur |

Console web de MinIO : **http://localhost:9001** (utilisateur `minioadmin`, mot de passe `MinioAdmin123!`).

## Planning

Réglé dans `docker-compose.yml`, service `backup` :

| Variable | Défaut | Signification |
|---|---|---|
| `FULL_EVERY_MIN` | 1440 | intervalle des sauvegardes complètes à chaud (minutes) |
| `INCR_EVERY_MIN` | 60 | intervalle des incrémentales (minutes) |
| `COLD_EVERY_MIN` | 10080 | intervalle des sauvegardes à froid (minutes) |
| `RETENTION_DAYS` | 7 | les sauvegardes plus anciennes sont supprimées de MinIO |

Pour une démonstration, mettre de petites valeurs (par exemple 10, 2 et 30).

## Restauration

`restore-test` prouve qu'une sauvegarde peut vraiment être restaurée :

1. il la télécharge depuis MinIO
2. à chaud : `xtrabackup --prepare --apply-log-only` sur la complète, puis application de chaque incrémentale dans l'ordre, puis un `--prepare` final
3. il démarre un MySQL temporaire, **sans réseau**, sur les fichiers restaurés
4. il compte les lignes et exécute `verify_card_ledger`, puis supprime le serveur temporaire

### Notre test

| Étape | users | cards | lignes d'historique |
|---|---|---|---|
| Sauvegarde complète à chaud + à froid | 1 | 0 | 0 |
| Ajout de données, incrémentale n°1 | 2 | 1 | 1 |
| Une ligne d'historique de plus, incrémentale n°2 | 2 | 1 | 2 |
| **Restauration de la chaîne à chaud** (complète + inc. n°1 + inc. n°2) | **2** | **1** | **2**, vérifiées |
| **Restauration à froid** (prise avant les données) | **1** | **0** | **0** |

Tailles : complète 4,2 Mio, incrémentale n°1 146 Kio, incrémentale n°2 18 Kio, à froid 5,0 Mio.

Avec les données Faker (240 000 lignes d'historique), la complète fait environ 57 Mio compressée, et sa restauration retrouve et vérifie toutes les lignes.

### Reconstruire le cluster à partir d'une sauvegarde (procédure)

Si les données des 3 nœuds étaient perdues :

1. Lancer `restore-test hot` (ou `cold`) : les fichiers préparés se trouvent dans le volume `kanban-restore-data`, dossier `data/`.
2. `docker compose down`, puis supprimer les volumes `mysql1-data`, `mysql2-data` et `mysql3-data`.
3. Copier les fichiers restaurés dans un nouveau volume `mysql1-data` et démarrer `mysql1`.
4. Lancer `docker compose up -d` : `cluster-setup` reconstruit le cluster, et mysql2 et mysql3 clonent leurs données depuis mysql1.

Cette procédure n'a pas été testée de bout en bout : seule la restauration elle-même (étapes 1 et le contrôle des données) l'a été.

## Remarque de sécurité

Le conteneur de sauvegarde monte le socket Docker pour pouvoir arrêter et redémarrer mysql3 lors des sauvegardes à froid. Cela lui donne le contrôle de Docker sur la machine : acceptable pour ce projet, mais en production on le remplacerait par une tâche de maintenance dédiée.
