# dbre-lab: PostgreSQL and TimescaleDB for device telemetry

![PostgreSQL 16](https://img.shields.io/badge/PostgreSQL-16-336791) ![TimescaleDB 2.32](https://img.shields.io/badge/TimescaleDB-2.32-FDB515) ![Terraform](https://img.shields.io/badge/Terraform-AWS-7B42BC) ![Ansible](https://img.shields.io/badge/Ansible-playbooks-EE0000)

A highly available database platform for solar telemetry on AWS. It is built from code, and a build that stops
continues from the same step. It is watched by 29 tested alerts, and was broken on purpose many times to measure how it recovers.

![Architecture](guides/architecture.png)

Any of `pg1`, `pg2` and `pg3` can be the primary. The drawing shows one moment.

**Contents:** [The problem](#the-problem-this-project-solves) | [Results](#measured-results) | [What is in it](#what-is-in-it) |
[Build it](#build-it-on-aws) | [Break it](#break-it) | [Schema changes](#schema-changes) | [Folders](#folders) | [Limits](#limits)

## The problem this project solves

A solar site loses its connection for days and then sends all its readings at once. TimescaleDB stores every reading, but
the refresh policy of the dashboard totals looks back only 3 days. **Energy is missing from the dashboard, no job fails and
no alert fires.**

I researched this problem, built a system that reproduces it, and tested the fix in 12 simulated outages:

![Energy missing by days offline](docs/images/missing-energy.svg)

Up to 3 days offline nothing is lost, because the normal policy still covers it. After that, every further day costs about 5% more.

- **The fix:** a second refresh policy that covers 80 days back to 3 days back ([V14](sql/migrations/V14__late_readings.sql)).
- **Why not simply rebuild the totals?** Raw readings are deleted after 90 days. A rebuild lost 4,799 of 4,799 old totals.
- **How it stays fixed:** a check compares the totals with the raw readings and raises an alert, and a pipeline refuses
  migrations that lose data or block writes.

Try it on your own computer, without AWS: `python3 simulation/late_site.py --days 5`

## Measured results

Real runs, with the logs in [`reports/`](reports). These databases are small. Restore times grow with the data.

| What was tested | Result |
|---|---|
| Power cut on the primary while a client writes | 28.2 s without a confirmed write, **0 confirmed writes lost** |
| Primary and one etcd server lose power together | 26.8 s, 0 lost |
| Two of three etcd servers stopped | 340 of 340 writes confirmed |
| Planned switchover, client with a server list | 1.6 s (15.3 s through the load balancer) |
| Table dropped, restored from S3 to the second before | 200,000 rows back in 26 s |
| All three servers lose their data | rebuilt from S3 in 51 s, the last 36.4 s of writes lost |
| 200 clients on 100 allowed connections | 105 refused without PgBouncer, 0 with it |
| 21 days of telemetry, 3 million readings | 381 MB to 141 MB. Compressed days are 18 times smaller |
| Slow dashboard query | 613.9 ms to 14.4 ms with an hourly total |

## What is in it

| Server | Size | Job |
|---|---|---|
| `pg1`, `pg2`, `pg3`, one per zone | t3.medium | PostgreSQL 16 and TimescaleDB, run by Patroni, with PgBouncer |
| `etcd1`, `etcd2`, `etcd3`, one per zone | t3.micro | Keeps the record of who is primary |
| `ops1` | t3.micro | Live device feed, canary, test clients |
| `mon1` | t3.small | Prometheus, Alertmanager, Grafana |
| RDS PostgreSQL, Multi-AZ, with RDS Proxy | db.t4g.medium | Business data: sites, devices, models |

- **Two databases, two jobs.** RDS holds the business data. The cluster holds the telemetry, because RDS does not offer
  TimescaleDB. Logical replication copies three business tables into the cluster, so one query can join both.
- **High availability.** Patroni keeps one primary. One replica is synchronous, so it has a write before the client hears "done".
- **Backups.** pgBackRest sends backups and WAL to S3, with a copy in a second region.
- **Access.** No server has a public address. Administration goes over SSH inside AWS Session Manager, database connections use
  TLS, and passwords live in Secrets Manager or only in memory.
- **Alerts.** Every alert has a runbook in [`docs/runbooks`](docs/runbooks) and was fired once on purpose.

## Build it on AWS

> **This costs money:** about 13 USD a day while it runs (my estimate). Delete it when you are done.

### 1. Once per AWS account

You need Terraform 1.17 or newer, Ansible, AWS CLI 2 with the Session Manager plugin, `jq`, `openssl`, Docker (running), and
Python 3 with `boto3`. In AWS you need an admin CLI profile and one free Elastic IP in `us-east-1`.

The account base holds the Terraform state, encryption keys, roles, budget alarm and backup buckets. It is made by hand
once, because it creates access rules: follow parts 0 and 1 of [the build runbook](docs/build-runbook.md). Then copy the example
files in `infra/foundations` and `infra/cluster` and fill them in. Git ignores the filled-in files.

### 2. Build everything else

```bash
scripts/build-all.sh [PROFILE]
```

| Phase | What happens |
|---|---|
| Check | Tools, sign-in, settings, free public IP, server image, all pinned package versions |
| Infrastructure | Network, access rules, secrets, 8 servers, load balancer. RDS is made in the background meanwhile |
| Software | Certificates, etcd, PostgreSQL with Patroni, PgBouncer, pgBackRest |
| Data | Schema with Flyway, replication from RDS, 21 days of telemetry, first full backup |
| Monitoring | Exporters, Prometheus, Alertmanager, Grafana, live feed |
| Proof | 10 checks: cluster, permissions on both databases, pooler, replication, schema drift, monitoring, Terraform |

It stops at the first error and names the log file. Start the same command again and it goes on from that step. It never deletes:
if a Terraform plan wants to delete or replace something, the build stops.

One step stays yours: click the link in the mail from AWS, or no alert reaches you.

**Or build a second lab from zero**, with its own name, access roles and folder, next to one that runs. It makes the account base too:

```bash
scripts/new-lab.sh [PROFILE] [NAME]
```

#### Measured build time

**In a single run: 33 min 22 s**, on 2026-12-30 UTC, from an empty folder to the last check, account base included. All checks passed.
RDS took 15 min 22 s of it, in the background.

The build before that, on 2026-12-28, needed two runs:

| Run | Time | Result |
|---|---|---|
| 1 | 23 min 41 s | Network, servers, RDS and etcd done. Stopped at PostgreSQL |
| 2 | 11 min 5 s | Went on from there to the end. All checks passed |

The times of these two runs leave out the break between the runs and the creation of the account base. RDS alone took 16 min 56 s, in the background.

The first run found a race: the playbook asked Patroni for its settings one second before the new cluster had written them. On a cluster that already runs, that never shows. The playbook now waits for the settings.

### 3. Use it

| Command | What it does |
|---|---|
| `scripts/build-all.sh [PROFILE] check` | Runs all checks on the running lab. Changes no infrastructure |
| `scripts/open-grafana.sh [PROFILE]` | Opens the way to Grafana on http://localhost:3000 |
| `scripts/switchover.sh` | Moves the primary role on purpose |
| `scripts/release.sh [FILE]` | Tests a migration under load, applies it, checks for drift |
| `scripts/park.sh [PROFILE]` and `scripts/resume.sh [PROFILE]` | Stops and starts the lab. Lowers the cost, but not to zero |

### 4. Delete it

```bash
scripts/teardown.sh [PROFILE] list
```

shows what would go and changes nothing.

```bash
scripts/teardown.sh [PROFILE]
```

shows the same list, asks you to type a sentence, makes a last backup, deletes, and then looks for anything that still costs
money. The account base and the backups stay.

## Break it

Each failure has a script that causes it, a runbook to solve it, and a script that judges the result.
**Only for a lab.** They cut the power and delete data.

| # | Failure |
|---|---|
| 1 | [The primary loses power](guides/survive/01-primary-failover/runbook.md) |
| 2 | [A whole zone fails](guides/survive/02-zone-loss/runbook.md) |
| 3 | [etcd loses its majority](guides/survive/03-etcd-majority-lost/runbook.md) |
| 4 | [Somebody drops a table](guides/survive/04-dropped-table/runbook.md) |
| 5 | [All servers lose their data](guides/survive/05-all-servers-lose-data/runbook.md) |
| 6 | [A schema change breaks replication](guides/survive/06-broken-replication/runbook.md) |
| 7 | [A replication slot fills the disk](guides/survive/07-slot-fills-the-disk/runbook.md) |

## Schema changes

Every migration is tested in a throwaway database before it may go out: a lint, plus a run under load with device writes, a
dashboard and a long report. In the test set it refused 3 of 3 bad migrations and accepted 3 of 3 good ones.
A drift check compares the live schema with the files and finds changes that somebody made by hand.

## Folders

| Folder | Content |
|---|---|
| `infra/` | Terraform: `bootstrap` (account base), `foundations` (network), `cluster` (servers, RDS) |
| `ansible/` | One playbook per part of the software |
| `sql/` | Migrations for the cluster and for RDS |
| `simulator/`, `simulation/` | Device data, and the outages with late readings |
| `pipeline/` | Checks for migrations and drift |
| `monitoring/` | Alert rules, dashboards, tests that fire each alert |
| `scripts/` | Build, teardown, drills, demo |
| `jenkins/`, `infra/jenkins/` | Jenkins in AWS: builds, checks, failure drills, logs, monthly restore test. [How it works](jenkins/README.md) |
| `docs/`, `guides/` | Build runbook, alert runbooks, step-by-step guides |
| `reports/` | Raw output of the test runs |

The same idea in Docker on one computer, for free: [docs/local-lab.md](docs/local-lab.md).

## Limits

- The sites, devices and outages are invented. The power curves are real, from the public NREL PVDAQ data set.
- Readings that arrive more than 80 days late are not repaired automatically.
- Right after a failover there can be a few seconds without a synchronous replica. A second failure in that moment could lose writes.
- The build from zero has gone through in a single run once. See [Measured build time](#measured-build-time).
- The GitHub workflow for migrations has not run yet. The same checks were run from the command line.
