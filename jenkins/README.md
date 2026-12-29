# Jenkins in AWS

Builds and checks the labs, and proves once a month that the backups can be restored. Nothing runs on your own computer.

```
GitHub (code) --> Jenkins server --> worker, a new server for one job --> the lab
                  private network    deleted when the job ends
```

| Who starts it | What happens |
|---|---|
| A push to GitHub | GitHub Actions checks the code. It has no access to AWS and creates nothing |
| You, job `database-lab`, ACTION `check` | All checks on a running lab. Changes nothing |
| You, job `database-lab`, ACTION `build` | Builds a lab, or goes on where a build stopped |
| You, job `failure-drill` | Breaks a lab on purpose, measures, repairs and checks it. Eight scenarios, or all of them |
| You, job `show-logs` | The logs of all servers in one place. Changes nothing |
| The calendar, job `monthly-restore` | Restores the backup and compares it with the live database |

## Who may do what

- **Jenkins server:** starts and deletes workers. Nothing else.
- **Worker:** works on the labs named in `labs` in `infra/jenkins/terraform.tfvars`, through the deploy role of each lab. It can read
  the backups and cannot change them. It cannot create or change AWS roles.
- **You, as admin:** create Jenkins, and the account base of each lab. That step makes access rules, so it stays with a person.

No key is stored anywhere: servers get their rights from their AWS role. No port is open to the internet. The settings and keys of
the labs wait in an encrypted bucket, not in git.

## Create it

About 2.50 USD a day (estimate): one t3.medium and a NAT gateway. A worker adds a few cents for each job.

1. Copy `infra/jenkins/terraform.tfvars.example` to `terraform.tfvars` and fill it in.
2. Copy `infra/bootstrap/backend.hcl` to `infra/jenkins/backend.hcl`.
3. `jenkins/create.sh [PROFILE] plan` shows what would be created. Without `plan` it creates it.
4. In `infra/bootstrap/terraform.tfvars` of each lab, set `automation_role_arns` to the output `worker_role_arn`, and apply `bootstrap`.
5. In each lab folder: `FILES_BUCKET=[BUCKET] AWS_PROFILE=[PROFILE] jenkins/lab-files.sh push [LAB]`. The bucket is the output `files_bucket`.
6. `jenkins/open.sh [PROFILE]`, then http://localhost:8090. User `admin`. The password is in AWS Secrets Manager, `dbre-jenkins/admin-password`.

| Later | Command |
|---|---|
| New code for the pipelines | nothing, Jenkins reads them from GitHub at every run |
| New settings, plugins or worker tools | `jenkins/update.sh [PROFILE]` |
| A new lab | add its name to `labs`, `jenkins/create.sh`, then `scripts/new-lab.sh [PROFILE] [NAME] base` and step 5 |
| Delete Jenkins | `jenkins/delete.sh [PROFILE]`. The labs stay |

## The failure drills

`scripts/drill.sh [PROFILE] [SCENARIO]` does the same without Jenkins.

| Scenario | What breaks | Passes when |
|---|---|---|
| `primary-failover` | The primary loses its power | Writes work again within 60 s, no confirmed write is lost |
| `zone-loss` | The primary and the etcd server of its zone | The same |
| `etcd-majority-lost` | Two of three etcd servers stop | Clients notice nothing |
| `dropped-table` | A table is dropped | It is back from S3 with every row |
| `broken-replication` | A column is added on RDS only | Replication stops with a clear error, and catches up after the repair |
| `slot-fills-disk` | The subscriber stops while RDS writes 1.5 GB | The slot survives and the subscriber catches up |
| `too-many-connections` | 200 clients for 100 connections | PgBouncer refuses nobody |
| `rds-failover` | RDS moves to its standby | Every row reaches the cluster |

- A drill starts only on a healthy lab. A lock keeps two jobs from working on the same lab.
- It repairs in every case, also after an error. If you stop a drill in the middle, Jenkins starts the scenario `repair` as the next job.
  If a worker disappears, start `repair` yourself.
- Loss of all three servers is left out on purpose: it erases the data of the cluster. It stays a drill by hand.

## The restore test

1. One replica stops applying changes for a few seconds. The test notes the exact WAL position, and the rows and a checksum of every table.
2. The worker restores the newest backup from S3 and replays the WAL up to that position.
3. It compares every table and looks for damaged tables and indexes with `pg_amcheck`.

The live database keeps working and nothing is written to it. Any difference turns the job red and sends a mail through the alert topic
of the lab. `PROVE_RED` changes one row in the copy on purpose: that run must fail.
