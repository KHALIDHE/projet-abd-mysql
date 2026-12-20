// =============================================================
// Creates (or repairs) the 3-node MySQL InnoDB Cluster.
// Run by the "cluster-setup" service with MySQL Shell:
//   mysqlsh --js --file=/cluster/setup-cluster.js
//
// It handles 3 situations:
//   1. First start       -> create the cluster on mysql1, add mysql2 and mysql3
//   2. Full restart      -> all nodes were stopped: reboot the cluster from complete outage
//   3. Cluster running   -> make sure every node is back in the group
// =============================================================

const PASSWORD = os.getenv('MYSQL_ROOT_PASSWORD');
const CLUSTER = 'kanbanCluster';
const NODES = ['mysql1', 'mysql2', 'mysql3'];
const uri = (host) => `root:${PASSWORD}@${host}:3306`;

// Wait until a node accepts connections
function waitFor(host) {
  for (let i = 0; i < 60; i++) {
    try {
      shell.connect(uri(host));
      session.close();
      return;
    } catch (e) {
      os.sleep(2);
    }
  }
  throw new Error(`${host} is not reachable`);
}

// Does this node already belong to a cluster? (InnoDB Cluster keeps its metadata in a schema)
function hasClusterMetadata(host) {
  shell.connect(uri(host));
  const found = session.runSql(
    "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name = 'mysql_innodb_cluster_metadata'"
  ).fetchOne()[0] > 0;
  session.close();
  return found;
}

// Is Group Replication currently running on this node?
function groupReplicationOnline(host) {
  shell.connect(uri(host));
  const row = session.runSql(
    "SELECT MEMBER_STATE FROM performance_schema.replication_group_members WHERE MEMBER_ID = @@server_uuid"
  ).fetchOne();
  session.close();
  return row !== null && row[0] === 'ONLINE';
}

// Adds a node by cloning: it receives a full copy of the primary's data, then follows it.
// (A new node has its own small setup history, so replaying the primary's logs is not possible.
//  After cloning, the node restarts; Docker's restart policy brings it back automatically.)
function addNode(cluster, host) {
  cluster.addInstance(uri(host), { recoveryMethod: 'clone' });
}

print('Waiting for the 3 nodes...\n');
NODES.forEach(waitFor);

print('Preparing each node for Group Replication...\n');
NODES.forEach((host) => dba.configureInstance(uri(host), { restart: false }));

let cluster;
const seed = NODES.find(hasClusterMetadata);

if (!seed) {
  // ---- 1. First start ----
  print(`Creating cluster "${CLUSTER}" on mysql1...\n`);
  shell.connect(uri('mysql1'));
  cluster = dba.createCluster(CLUSTER);
  addNode(cluster, 'mysql2');
  addNode(cluster, 'mysql3');
} else if (!NODES.some(groupReplicationOnline)) {
  // ---- 2. Full restart: no node is running Group Replication ----
  print('All nodes were stopped: rebooting the cluster from complete outage...\n');
  shell.connect(uri(seed));
  cluster = dba.rebootClusterFromCompleteOutage(CLUSTER);
} else {
  // ---- 3. Cluster running: rejoin any node that is not ONLINE ----
  const online = NODES.find(groupReplicationOnline);
  shell.connect(uri(online));
  cluster = dba.getCluster(CLUSTER);
}

// Bring back any node that is missing from the group
const topology = cluster.status().defaultReplicaSet.topology;
NODES.forEach((host) => {
  const member = topology[`${host}:3306`];
  if (!member) {
    print(`${host} is not in the cluster: adding it...\n`);
    addNode(cluster, host);
  } else if (member.status !== 'ONLINE') {
    print(`${host} is ${member.status}: rejoining it...\n`);
    cluster.rejoinInstance(uri(host));
  }
});

print('\nCluster status:\n');
print(cluster.status());
print('\n');
