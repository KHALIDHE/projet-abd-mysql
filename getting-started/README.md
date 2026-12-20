# Prise en main de MySQL

Une seule instance MySQL 8.4, séparée du cluster, pour apprendre les bases étape par étape.

```
cd getting-started
docker compose up -d
```

## 1. Démarrer une instance

### Ce qui se passe au premier démarrage

Le script d'entrée de l'image officielle (`docker logs mysql-single`) :

| Étape | Ligne du journal |
|---|---|
| 1. passer de root à l'utilisateur système `mysql` | `Switching to dedicated user 'mysql'` |
| 2. créer les tables système et les fichiers de données | `Initializing database files` → `Database files initialized` |
| 3. démarrer un serveur temporaire, **sans réseau** (`port: 0`), pour définir le mot de passe root et exécuter les scripts de `/docker-entrypoint-initdb.d/` | `Starting temporary server` |
| 4. l'arrêter | `Temporary server stopped` |
| 5. démarrer le vrai serveur | `ready for connections. Version: '8.4.13' socket: '/var/run/mysqld/mysqld.sock' port: 3306` |

Les démarrages suivants sautent les étapes 2 à 4 : le dossier de données existe déjà.

### Processus

```
docker exec mysql-single sh -c 'cat /proc/1/cmdline'
```

Un seul processus, **`mysqld`** (le serveur), qui tourne en PID 1 dans le conteneur. À l'intérieur, MySQL travaille avec des threads, pas avec des processus séparés. Quelques threads d'arrière-plan d'InnoDB :

```sql
SELECT NAME FROM performance_schema.threads WHERE TYPE = 'BACKGROUND' AND NAME LIKE '%innodb%';
```

| Thread | Rôle |
|---|---|
| `io_read_thread` / `io_write_thread` | lire et écrire les pages de données sur le disque |
| `page_flush_coordinator_thread` | écrire sur le disque les pages modifiées en mémoire |
| `log_writer`, `log_flusher` | écrire le redo log (sécurité en cas de crash) |
| `srv_purge_thread` | supprimer les anciennes versions de lignes devenues inutiles |

### Fichiers de configuration

```
docker exec mysql-single sh -c 'mysqld --verbose --help | grep -A1 "Default options"'
```

Lus dans cet ordre : `/etc/my.cnf`, `/etc/mysql/my.cnf`, `/usr/etc/my.cnf`, `~/.my.cnf`. Valeurs principales :

```sql
SELECT @@datadir, @@port, @@socket, @@innodb_buffer_pool_size / 1024 / 1024 AS buffer_pool_mb,
       @@max_connections, @@log_bin, @@innodb_redo_log_capacity / 1024 / 1024 AS redo_mb;
```

| Paramètre | Valeur | Signification |
|---|---|---|
| `datadir` | `/var/lib/mysql/` | emplacement des fichiers de données |
| `port` | 3306 | port TCP |
| `socket` | `/var/run/mysqld/mysqld.sock` | connexion locale sans réseau |
| `innodb_buffer_pool_size` | 128 Mo | cache mémoire des données et des index |
| `max_connections` | 151 | clients simultanés |
| `log_bin` | ON | journal binaire (nécessaire à la réplication et à la restauration à un instant précis) |
| `innodb_redo_log_capacity` | 100 Mo | taille du redo log |

### Fichiers de données (`/var/lib/mysql`)

```
docker exec mysql-single ls -la /var/lib/mysql
```

| Fichier | Contenu |
|---|---|
| `ibdata1` | tablespace système d'InnoDB |
| `mysql.ibd` | le dictionnaire de données : définition de toutes les tables, des utilisateurs, … |
| dossier `<base>/` avec un `<table>.ibd` par table | les lignes et les index de la table (un fichier par table) |
| `#innodb_redo/` | redo log : rejoué après un crash |
| `undo_001`, `undo_002` | undo logs : anciennes versions des lignes (rollback, lectures cohérentes) |
| `#ib_16384_*.dblwr` | doublewrite buffer : protège contre les pages à moitié écrites |
| `ibtmp1`, `#innodb_temp/` | tables temporaires |
| `binlog.000001`, `binlog.index` | journal binaire : chaque modification, dans l'ordre |
| `auto.cnf` | l'identifiant unique du serveur (`server_uuid`) |
| `*.pem` | certificats et clés TLS, créés automatiquement |

## 2. Se connecter

### Depuis le terminal (client mysql)

```
docker exec -it mysql-single mysql -uroot -pRoot123!
```

Depuis le PC avec n'importe quel client (MySQL Workbench, DBeaver) : hôte `localhost`, port `3306`, utilisateur `root`, mot de passe `Root123!`.

| Option | Signification |
|---|---|
| `-u` / `-p` | utilisateur / mot de passe |
| `-h` / `-P` | hôte / port (sans `-h`, c'est le socket local qui est utilisé) |
| `--ssl-mode=REQUIRED` | refuser de se connecter sans chiffrement |
| `-e "SQL"` | exécuter une instruction puis quitter |

### Depuis un programme (driver Python)

[`python-client/connect.py`](python-client/connect.py) utilise **mysql-connector-python**, le driver officiel (l'équivalent MySQL de psycopg2) :

```
docker compose run --rm python-client
```

Il montre : les informations du serveur et le chiffrement TLS utilisé, une requête **paramétrée** (protection contre l'injection SQL), une **transaction** annulée par rollback, les codes d'erreur (`1062 ER_DUP_ENTRY`), et un **pool de connexions**.

Le projet principal se connecte de la même façon depuis Java, avec le driver JDBC (Connector/J) :
`jdbc:mysql://localhost:6446/kanban`.

## 3. Manipuler les données

Exécuter les scripts dans l'ordre :

```
docker exec -i mysql-single mysql -uroot -pRoot123! -t < sql/01-create.sql
```

| Script | Contenu |
|---|---|
| [`01-create.sql`](sql/01-create.sql) | créer la base (`utf8mb4`) et 4 tables avec clés primaires et étrangères |
| [`02-crud.sql`](sql/02-crud.sql) | INSERT, SELECT, UPDATE, DELETE (avec `ON DELETE CASCADE`), transaction avec ROLLBACK |
| [`03-joins.sql`](sql/03-joins.sql) | INNER JOIN sur 3 tables, LEFT JOIN, utilisateurs sans carte, GROUP BY/HAVING, sous-requête |
| [`04-data-types.sql`](sql/04-data-types.sql) | toutes les familles de types (nombres, texte, ENUM/SET, dates, JSON, spatial) et le mode strict |
| [`05-features.sql`](sql/05-features.sql) | ce qui rend MySQL 8 particulier, chaque point avec un test (ci-dessous) |

## 4. Fonctionnalités de MySQL, testées dans `05-features.sql`

| Fonctionnalité | Test |
|---|---|
| Type **JSON**, opérateur `->>`, index sur un champ JSON via une colonne générée | `EXPLAIN` montre que l'index est utilisé |
| **DDL instantané** (`ALGORITHM = INSTANT`) | ajoute une colonne en ne modifiant que les métadonnées |
| Contraintes **CHECK** | `sort_order = 0` est refusé |
| **Fonctions de fenêtrage** (`ROW_NUMBER() OVER`) | position de chaque carte dans sa colonne |
| **CTE récursive** (`WITH RECURSIVE`) | génère les 7 prochains jours |
| **Recherche plein texte** (`MATCH … AGAINST`) | cartes classées par pertinence |
| **Index invisible** | `EXPLAIN` passe à un parcours complet, puis revient |
| **EXPLAIN ANALYZE** | plan d'exécution réel avec les temps |
| **Rôles** | un rôle en lecture seule donné à un utilisateur |

Le projet principal ajoute : les triggers et procédures stockées (l'historique chaîné par hachage), la Group Replication (cluster de 3 nœuds) et MySQL Router.

## Arrêter

```
docker compose down        # garde les données
docker compose down -v     # les supprime
```
