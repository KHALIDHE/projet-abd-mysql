# Projet ABD : MySQL 8.4

Groupe 3 : étude de **MySQL**, d'une instance unique jusqu'à un cluster haute disponibilité de 3 nœuds, avec sécurité, sauvegardes, tests de panne et optimisation (cours : Administration des bases de données, ENSMR, 3ᵉ année IDATA).

Pour travailler sur des données réalistes, la base sert une vraie application : un **tableau Kanban** (Spring Boot + React) dont l'historique des actions sur les cartes est infalsifiable, grâce à une chaîne de hachage construite avec des triggers et des procédures stockées MySQL.

| Partie | Technologie |
|---|---|
| Base de données | MySQL 8.4 **InnoDB Cluster** : 3 nœuds en Group Replication + MySQL Router (haute disponibilité) |
| Backend | Spring Boot 4 (Java 21) : Spring Web, Spring Data JPA, Spring Security avec JWT, MySQL Connector/J |
| Frontend | React 19 + Vite, glisser-déposer avec dnd-kit |
| Sauvegardes | Percona XtraBackup (à chaud, incrémentales) et copies à froid, stockées dans MinIO (S3) |
| Comparaison | Oracle Database 23ai Free avec une table blockchain native, dans [`oracle-demo/`](oracle-demo/README.md) |

## Cahier des charges ABD : où trouver chaque point

| Point du cahier des charges | Où | État |
|---|---|---|
| Présentation, cas d'usage, architecture interne, particularités | rapport | à rédiger |
| Comparaison avec Oracle Database | rapport + [`oracle-demo/`](oracle-demo/README.md) (même historique, table blockchain native d'Oracle) | démo faite, texte à rédiger |
| On-premise vs cloud (ex. Amazon Aurora) | rapport | à rédiger |
| Démarrer une instance unique, étapes du démarrage | [`getting-started/`](getting-started/README.md) §1 | ✅ |
| Connexion depuis le terminal et avec un driver | [`getting-started/`](getting-started/README.md) §2 (client mysql, driver Python, JDBC) | ✅ |
| Créer des tables, insérer, manipuler, types de données, 3+ tables avec jointures | [`getting-started/sql/`](getting-started/sql) + [`db/init/01-schema.sql`](db/init/01-schema.sql) | ✅ |
| Fonctionnalités particulières de MySQL, avec tests | [`getting-started/sql/05-features.sql`](getting-started/sql/05-features.sql) + triggers et procédures dans [`db/init/02-ledger.sql`](db/init/02-ledger.sql) | ✅ |
| Cluster de 3 machines avec Docker Compose | `docker-compose.yml`, [`cluster/`](cluster/README.md) | ✅ |
| Vérifier la connexion entre les nœuds | [`cluster/status.js`](cluster/status.js), `performance_schema.replication_group_members` | ✅ |
| Sécurisation backend ↔ base, utilisateurs, accès limités | [`db/init/03-security.sql`](db/init/03-security.sql), [Politique de sécurité](#politique-de-sécurité) | ✅ |
| Sauvegardes à chaud, à froid et incrémentales vers MinIO (S3) | [`backup/`](backup/README.md) | ✅ |
| Seeding avec Faker, performances | [`seed/`](seed/README.md) | ✅ |
| Simulation de panne : perte du primaire, puis du cluster entier, reprise ; client Python | [`cluster/README.md`](cluster/README.md#test-de-bascule), [`cluster/failover-test/`](cluster/failover-test) | ✅ |
| Optimisation pour un backend : requêtes, index | [`seed/README.md`](seed/README.md#après-optimisation) | ✅ |
| Optionnel : RAG avec Gemini, Ansible/Terraform, Grafana/Prometheus | | non fait |

## Fonctionnalités de l'application

- Créer un compte et se connecter (mots de passe hachés avec BCrypt, jetons JWT)
- Tableaux à trois colonnes : To Do, In Progress, Done
- Créer, modifier, déplacer (glisser-déposer), assigner et supprimer des cartes
- Chaque action sur une carte (CREATE, UPDATE, MOVE, ASSIGN, DELETE) est écrite dans la table `card_ledger`
- Historique par carte et par tableau, avec pour chaque entrée son numéro de bloc, le hash précédent et son hash
- Bouton **Verify ledger** qui exécute la procédure stockée `verify_card_ledger`

## Lancer le projet (seul Docker est nécessaire)

Installer [Docker Desktop](https://www.docker.com/products/docker-desktop/) et le démarrer. Puis, dans le dossier du projet :

```
docker compose up -d --build
```

| Service | Ce qu'il fait |
|---|---|
| `mysql1`, `mysql2`, `mysql3` | démarrent 3 serveurs MySQL ; `mysql1` exécute les scripts de `db/init/` |
| `cluster-setup` | crée l'InnoDB Cluster et copie les données vers `mysql2` et `mysql3` (premier démarrage : 1 à 2 minutes) |
| `router` | MySQL Router sur le port 6446, toujours dirigé vers le primaire actuel |
| `backend` | démarre sur le port 8081 et se connecte via le router |
| `frontend` | sert l'application React sur le port 5173 |
| `minio` | stockage S3 des sauvegardes, console sur le port 9001 |
| `backup` | fait les sauvegardes à chaud, incrémentales et à froid de mysql3, selon un planning |

Ouvrir **http://localhost:5173** et créer un compte.

Tout arrêter : `docker compose down`. Les données sont conservées, et le prochain `docker compose up -d` redémarre le cluster.
Tout remettre à zéro, données et historique compris : `docker compose down -v`.

## Lancer en mode développement (les modifications du code s'affichent directement)

Prérequis : Docker, Java 21, Node.js 20.19 ou plus récent.

1. Le cluster de bases uniquement :
   ```
   docker compose up -d router
   ```
2. Le backend (nouveau terminal) :
   ```
   cd backend
   mvnw spring-boot:run
   ```
   Sous macOS ou Linux : `./mvnw spring-boot:run`.
3. Le frontend (nouveau terminal) :
   ```
   cd frontend
   npm install
   npm run dev
   ```
4. Ouvrir **http://localhost:5173**.

## Structure du projet

```
├── docker-compose.yml          cluster MySQL de 3 nœuds + router + backend + frontend
├── db/init/                    exécutés une seule fois, au premier démarrage de MySQL
│   ├── 01-schema.sql           tables : users, boards, board_columns, cards, card_ledger
│   ├── 02-ledger.sql           chaîne de hachage : fonction, triggers, procédure de vérification
│   └── 03-security.sql         rôles, comptes limités, politique de mots de passe
├── cluster/                    InnoDB Cluster : création, état, test de bascule (voir cluster/README.md)
├── backup/                     sauvegardes vers MinIO : à chaud, incrémentales, à froid, test de restauration
├── seed/                       remplissage avec Faker + rapport de performances (voir seed/README.md)
├── getting-started/            prise en main : instance unique, connexion, SQL de base, fonctionnalités
├── backend/                    API Spring Boot
│   └── src/main/java/com/kanban/backend/
│       ├── entity/             User, Board, BoardColumn, Card (JPA)
│       ├── repository/         accès à la base
│       ├── service/            logique métier + LedgerService (historique et vérification)
│       ├── controller/         routes REST
│       ├── config/             sécurité (JWT, CORS)
│       ├── security/           création des jetons
│       ├── dto/                données échangées avec le frontend
│       └── exception/          réponses d'erreur
├── frontend/                   application React
│   └── src/
│       ├── api.js              tous les appels au backend
│       ├── pages/              connexion, liste des tableaux, tableau
│       └── components/         colonne, carte, fenêtres, bouton Verify
└── oracle-demo/                même historique avec la table blockchain native d'Oracle (comparaison)
```

## Base de données

| Table | Contenu |
|---|---|
| `users` | comptes (nom d'utilisateur, hash BCrypt du mot de passe) |
| `boards` | tableaux, chacun appartient à un utilisateur |
| `board_columns` | les 3 colonnes de chaque tableau, avec leur ordre |
| `cards` | cartes : colonne, position, titre, description, personne assignée |
| `card_ledger` | historique de chaque action sur une carte (ajout seulement, chaîné par hachage) |
| `ledger_head` | une ligne qui contient le hash de la dernière ligne de l'historique |
| `ledger_checkpoint` | jusqu'où est allée la dernière vérification réussie |

### Comment l'historique est protégé

MySQL n'a pas de table blockchain (Oracle en a une) : la protection est donc construite dans `db/init/02-ledger.sql`.

| Protection | Comment |
|---|---|
| Chaque ligne a une empreinte | un trigger `BEFORE INSERT` calcule `row_hash = SHA2(prev_hash + données de la ligne, 256)` |
| Les lignes sont chaînées | chaque ligne garde `prev_hash`, le hash de la ligne précédente |
| Ni modification, ni suppression | des triggers `BEFORE UPDATE` et `BEFORE DELETE` lèvent une erreur, et le compte de l'application n'a que `SELECT, INSERT` sur la table |
| La falsification est détectée | `CALL verify_card_ledger(TRUE, @verified, @first_bad)` recalcule chaque hash et chaque lien (`FALSE` = seulement les lignes depuis la dernière vérification), et `ledger_head` détecte les lignes supprimées à la fin |

Exemple de lignes :

| id | action | actor | prev_hash | row_hash |
|---|---|---|---|---|
| 1 | CREATE | ali | NULL | `cbe3980…` |
| 2 | MOVE | sara | `cbe3980…` | `ea21236…` |
| 3 | CREATE | ali | `ea21236…` | `f09176a…` |

Si un administrateur supprime un trigger et modifie la ligne 2, son hash recalculé ne correspond plus, et la vérification signale **« Tampering detected at block #2 »**.

### Politique de sécurité

Chaque programme a son propre compte, avec uniquement les droits dont il a besoin (`db/init/03-security.sql`) :

| Compte (rôle) | Utilisé par | Droits |
|---|---|---|
| `root` | administration, création du cluster | tous |
| `kanban_app` (`kanban_app_role`) | le backend | lecture/écriture sur les 4 tables de l'application ; **uniquement lecture et ajout** sur `card_ledger` ; exécution de `verify_card_ledger` |
| `kanban_report` (`kanban_report_role`) | analyses, rapports | lecture seule |
| `kanban_backup` (`kanban_backup_role`) | le service de sauvegarde | ce dont XtraBackup a besoin (`BACKUP_ADMIN`, `RELOAD`, …) ; ne peut pas modifier les données |

| Règle | Comment | Testé |
|---|---|---|
| Connexions chiffrées uniquement | `REQUIRE SSL` sur les 3 comptes | une connexion sans TLS est refusée |
| Mots de passe robustes | composant `validate_password` : politique MEDIUM, 10 caractères minimum | `abc123` est refusé |
| Protection contre la force brute | `FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1` | 6ᵉ mauvais mot de passe : compte bloqué 1 jour |
| L'historique ne peut pas changer | triggers + aucun droit `UPDATE`/`DELETE` sur `card_ledger` | `UPDATE` refusé pour l'application et pour root |
| Nœuds non exposés | seul le router (6446/6447) est publié ; les 3 nœuds ne sont joignables que dans Docker | |

## Haute disponibilité

La base tourne en **MySQL InnoDB Cluster** de 3 nœuds. Détails et test de bascule dans [`cluster/README.md`](cluster/README.md).

| Test | Résultat |
|---|---|
| Arrêt du primaire | un secondaire est devenu primaire en **0,3 s**, 1 écriture perdue |
| Redémarrage du nœud arrêté | il a rejoint le groupe automatiquement |
| Arrêt du cluster entier, puis redémarrage | repris avec `cluster-setup` ; les 3 nœuds avaient des données identiques |

Vérifier l'état du cluster :

```
docker exec -i kanban-mysql1 mysqlsh --js --no-wizard --uri root:Root123!@mysql1:3306 < cluster/status.js
```

## Sauvegardes

Les sauvegardes du nœud mysql3 partent automatiquement dans un bucket MinIO. Détails dans [`backup/README.md`](backup/README.md).

| Type | Fréquence | MySQL s'arrête ? |
|---|---|---|
| Complète à chaud (XtraBackup) | chaque jour | non |
| Incrémentale (XtraBackup) | chaque heure | non |
| À froid (`tar` du dossier de données) | chaque semaine | seulement mysql3, le cluster reste en ligne |

```
docker compose exec backup backup list
docker compose exec backup backup restore-test hot
```

## Données fictives et performances

```
docker compose run --rm seed
```

Remplit le cluster avec 1 000 utilisateurs, 3 000 tableaux, 60 000 cartes et 240 000 lignes d'historique (tous les utilisateurs se connectent avec `password123`), puis mesure la vitesse d'insertion, la réplication et les temps de requête. Résultats dans [`seed/README.md`](seed/README.md).

## Optimisation

Mesurée avec les données Faker, puis améliorée. Détails dans [`seed/README.md`](seed/README.md#après-optimisation).

| Quoi | Avant | Après |
|---|---|---|
| Ouvrir un tableau (requêtes SQL) | 17 (problème N+1) | 3 |
| Ouvrir un tableau (temps de l'API) | 0,14 s | 0,045 s |
| Bouton Verify | 12 à 17 s | 60 à 90 ms (vérification rapide ; la complète reste disponible) |
| Rapport « actions par type » | 96 à 409 ms | 42 ms (nouvel index) |
| Rapport « charge par utilisateur » | 48 à 53 ms | 30 ms (index couvrant) |

## API

Toutes les routes, sauf `/api/auth/**`, demandent l'en-tête `Authorization: Bearer <jeton>`.

| Méthode | Route | Action |
|---|---|---|
| POST | `/api/auth/register` | créer un compte et recevoir un jeton |
| POST | `/api/auth/login` | se connecter et recevoir un jeton |
| GET | `/api/users` | tous les utilisateurs (pour assigner) |
| GET | `/api/boards` | mes tableaux |
| POST | `/api/boards` | créer un tableau (avec 3 colonnes) |
| GET | `/api/boards/{id}` | tableau avec colonnes et cartes |
| DELETE | `/api/boards/{id}` | supprimer un tableau |
| GET | `/api/boards/{id}/history` | historique d'un tableau |
| POST | `/api/boards/{id}/cards` | créer une carte |
| PUT | `/api/cards/{id}` | modifier titre et description |
| PUT | `/api/cards/{id}/move` | déplacer vers une colonne et une position |
| PUT | `/api/cards/{id}/assign` | assigner ou désassigner |
| DELETE | `/api/cards/{id}` | supprimer une carte (son historique reste) |
| GET | `/api/cards/{id}/history` | historique d'une carte |
| GET | `/api/ledger/verify` | vérification rapide : lignes ajoutées depuis la dernière vérification |
| GET | `/api/ledger/verify?full=true` | vérification complète : toutes les lignes |

## Configuration

Le backend lit ces variables d'environnement. Les valeurs par défaut fonctionnent en local.

| Variable | Valeur par défaut |
|---|---|
| `PORT` | `8081` |
| `DB_URL` | `jdbc:mysql://localhost:6446/kanban` (MySQL Router) |
| `DB_USER` / `DB_PASSWORD` | `kanban_app` / `KanbanApp123!` |
| `JWT_SECRET` | valeur de développement (à changer en usage réel, au moins 32 caractères) |
| `CORS_ORIGIN` | `http://localhost:5173` |
| `SHOW_SQL` | `false` (`true` affiche chaque requête SQL) |

Le frontend lit `VITE_API_URL` (par défaut `http://localhost:8081/api`). Voir `frontend/.env.example`.

## Commandes utiles

Se connecter via le router (toujours sur le primaire) :

```
docker exec -it kanban-mysql1 mysql -ukanban_app -pKanbanApp123! -h router -P 6446 kanban
```

```sql
SELECT id, action, actor, LEFT(prev_hash, 10) AS prev, LEFT(row_hash, 10) AS hash FROM card_ledger;
CALL verify_card_ledger(TRUE, @verified, @first_bad);
SELECT @verified, @first_bad;
```

## Dépannage

| Problème | Solution |
|---|---|
| `Port 6446 already in use` | un autre programme utilise ce port. Changer le nombre de gauche dans `docker-compose.yml` (par exemple `"6456:6446"`) et adapter `DB_URL`. |
| Le backend ne se connecte plus après un redémarrage du PC | le cluster est hors ligne après un arrêt complet. Relancer `docker compose up -d` pour que `cluster-setup` le redémarre. |
| `Port 8080/8081 already in use` | trouver le programme avec `netstat -ano \| findstr :8081`, ou changer `PORT`. |
| Les modifications du schéma ne sont pas appliquées | les scripts d'initialisation ne s'exécutent que sur une base vide. Faire `docker compose down -v`, puis relancer. |
| Pas assez de mémoire | le cluster, MinIO et les sauvegardes demandent environ 3 Go de RAM. Fermer les autres programmes lourds. |
| « Cannot reach the server » dans l'application | le backend ne tourne pas, ou il tourne sur un autre port que `VITE_API_URL`. |
