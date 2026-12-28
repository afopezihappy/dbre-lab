# PostgreSQL and TimescaleDB Telemetry Platform

A highly available database platform for solar telemetry, built with code on AWS, then broken on purpose and repaired.

## Architecture

![Architecture of the lab](./architecture.png)

Any of `pg1`, `pg2` and `pg3` can be the primary. The drawing shows one moment.

## Servers

| Server | Zone | Size | Job |
|---|---|---|---|
| pg1, pg2, pg3 | a, b, c | t3.medium | PostgreSQL 16 and TimescaleDB, run by Patroni. PgBouncer on port 6432 |
| etcd1, etcd2, etcd3 | a, b, c | t3.micro | The record of who is primary |
| ops1 | a | t3.micro | Live feed, canary, drill clients |
| mon1 | b | t3.small | Prometheus, Alertmanager, Grafana |
| RDS | c, standby in a | db.t4g.medium | Business data: sites, devices, device models |

No server has a public address.

## Guides

| Part | Page | Time |
|---|---|---|
| Concepts | Why it is built this way | 15 min |
| Concepts | How late readings break the totals | 10 min |
| Build | 01 Account and network | 30 min |
| Build | 02 Servers and RDS | 40 min |
| Build | 03 The PostgreSQL cluster | 30 min |
| Build | 04 Pooling and backups | 20 min |
| Build | 05 Schema and data | 20 min |
| Build | 06 Replication from RDS | 20 min |
| Build | 07 Monitoring | 20 min |
| Build | 08 Ship a schema change | 15 min |
| Use | Three tickets and a checklist | 60 min |
| Survive | Seven failures | 15 to 30 min each |
| Test results | Raw logs of the real runs | - |

The times are estimates for one careful reader. Machine times inside the pages are measured.

## Three ways to use this lab

1. **Learn the main story:** Concepts, then Use ticket 3.
2. **Learn the core:** Build 03, then Survive 01 and 03.
3. **Rebuild everything:** Build 01 to 08 in order.

## Placeholders

| In the text | Meaning |
|---|---|
| `[PROFILE]` | The name of your AWS CLI profile |
| `[INSTANCE_ID]` | The ID of the server you want, from the AWS console |

The project folder is `~/Projects/dbre-lab`. When a step says "in the project folder", open a terminal there first.
