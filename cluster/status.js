// =============================================================
// Shows the state of the cluster: which node is PRIMARY, which are SECONDARY,
// and whether each one is ONLINE.
//
//   docker exec -i kanban-mysql1 mysqlsh --js --no-wizard --uri root:Root123!@mysql1:3306 < cluster/status.js
//
// (any running node works: replace mysql1 by mysql2 or mysql3 in both places)
// =============================================================

const cluster = dba.getCluster();
const status = cluster.status();
const topology = status.defaultReplicaSet.topology;

print(`\nCluster: ${status.clusterName}   status: ${status.defaultReplicaSet.status}\n`);
print(`${status.defaultReplicaSet.statusText}\n\n`);
print('NODE            ROLE        STATE\n');
Object.keys(topology).sort().forEach((address) => {
  const node = topology[address];
  const role = node.memberRole || '-';
  print(`${address.padEnd(16)}${role.padEnd(12)}${node.status}\n`);
});
print('\n');
