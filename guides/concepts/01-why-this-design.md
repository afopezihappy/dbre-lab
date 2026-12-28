# Why It Is Built This Way

No commands here. Read it once before you build.

## Two databases, two jobs

RDS holds the **business data**: sites, devices, device models. It is small, it changes rarely, and AWS runs it.

The cluster holds the **telemetry**: one reading per device and minute. It needs TimescaleDB, which RDS does not offer, so
we run it ourselves on EC2.

Logical replication copies the three business tables from RDS into the cluster. A dashboard can then join a reading with
its site inside one database.

## Who is the primary?

Think of three shop managers and one key. Only the one who holds the key may change the prices.

- **PostgreSQL** has one primary that accepts writes, and replicas that copy it.
- **etcd** keeps the key, called the leader lock. It has three members, and two must agree on every change.
- **Patroni** runs on each database server. It renews the lock while its PostgreSQL is healthy.

If the primary dies, nobody renews the lock. After 30 seconds it expires, and the best replica takes it.
That is why the measured failovers take about 30 seconds: the waiting is on purpose, so a short network hiccup
does not cause a failover.

**What if etcd has no majority?** The primary asks both replicas directly. While they all answer, it goes on. This is
Patroni's failsafe mode. We stopped two of three members during a run of writes: 405 of 405 succeeded.

## Can a confirmed write be lost?

| Failure | Protection | Measured |
|---|---|---|
| One server or one zone | One replica is synchronous. It has the write before the client hears "done" | 0 lost |
| All three servers | Backups and WAL in S3. WAL is sent at least once a minute | 36.4 s lost |

Right after a failover there can be a few seconds without a synchronous replica. A second failure in that moment could lose
writes. PostgreSQL would rather wait in "strict" mode, but then writes stop when no replica is left. We chose to go on.

Synchronous replication protects against losing a server. Only the archive protects against losing all of them.

## How clients find the primary

| Path | Planned switchover |
|---|---|
| Load balancer, port 5000 | 15.3 s without writes |
| List of all three servers, `target_session_attrs=read-write` | 1.6 s without writes |

The database moved in 1.7 seconds. The load balancer needed 13.6 more to notice. So our own clients use the list, and the
load balancer is for tools that accept only one address.

## Why PgBouncer?

Each PostgreSQL connection is a process that uses memory. PgBouncer lets many clients share a few connections. With 200
clients and 100 allowed connections, 105 were refused without it and 0 with it.

## Why everything is code

| Tool | Job |
|---|---|
| Terraform | Creates the network, servers, RDS, buckets and alarms |
| Ansible | Installs and configures the software |
| Flyway | Applies the schema files in order |

A second Ansible run reports `changed=0`. So Ansible found nothing to change in what it manages. For the
schema we need a separate drift check.

## Limits to say out loud

- The devices and the outages are invented. The power curves are real.
- The databases are small. Restore times will be much longer with more data.
- The alarm email was not received yet, because the AWS mail subscription is not confirmed.
