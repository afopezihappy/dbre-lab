# Build runbook: the whole lab from an empty account

Every command in the order it has to run. The order comes from the record of the real build on 2026-12-25 and 26,
with the detours left out.

**One command for Parts 2 to 7:** `scripts/build-all.sh <profile>`. It runs the steps below, writes a log per step to
`.lab/build-logs` and goes on after an error where it stopped. Part 1 stays by hand. `scripts/teardown.sh <profile>` deletes Parts 2 and 3.

**Status:** `scripts/new-lab.sh` built a second lab from zero on 2026-12-28, in two runs (23 min 41 s and 11 min 5 s), and all
checks passed. The first run stopped at PostgreSQL; that fault is fixed. On 2026-12-30 UTC a build
went through in a single run, in 33 min 22 s with the account base, and all checks passed.

`<profile>` is your admin CLI profile. Unless a step says otherwise, run it on your **Mac** in the project folder.

## Part 0. By hand, once

These cannot or should not be automated.

| # | What | Why by hand |
|---|---|---|
| 0.1 | Install `terraform` 1.17 or newer, `ansible`, `aws` CLI 2, `session-manager-plugin`, `jq`, `openssl`, `python3` with `boto3`, Docker (running) | Your computer |
| 0.2 | Sign in to AWS and create the CLI profile | Needs your credentials |
| 0.3 | Have one free Elastic IP in us-east-1. Check the quota | An increase can take hours |
| 0.4 | After the first apply, activate the cost tag `Project` in the billing console | Account-wide setting. Until then the budget reads zero |
| 0.5 | Click the link in the "AWS Notification" mail | AWS sends no alert before that |

## Part 1. Account base (stack `bootstrap`)

Runs as admin. Creates the state bucket, keys, roles, backup buckets and budget.

1. Copy `infra/bootstrap/terraform.tfvars.example` to `terraform.tfvars` and fill it in.
2. First run only: move `infra/bootstrap/backend.tf` out of the folder. The bucket it names does not exist yet.
3. `terraform -chdir=infra/bootstrap init -input=false`
4. `scripts/tf.sh plan bootstrap base`
5. Read the plan. Then `scripts/tf.sh apply bootstrap base`
6. Put `backend.tf` back. Copy `backend.hcl.example` to `backend.hcl` and fill it in from
   `terraform -chdir=infra/bootstrap output`
7. `terraform -chdir=infra/bootstrap init -migrate-state -force-copy -backend-config=backend.hcl`

Check: `terraform -chdir=infra/bootstrap state list` shows the resources.

## Part 2. Network (stack `foundations`)

1. Copy both example files in `infra/foundations` and fill them in. **Keep `nat_enabled = true`.** In the first
   build these two values were given on the command line only. A plain apply would then remove the NAT gateway.
2. `terraform -chdir=infra/foundations init -input=false -backend-config=backend.hcl`
3. `scripts/tf.sh plan foundations network`
4. `scripts/tf.sh apply foundations network`
5. Run Part 1 steps 4 and 5 again. The roles look up the lab network by its tag, and it exists only now.
6. `python3 scripts/set-secrets.py <profile>` stores a random value in each empty secret and prints no value.

Check: step 5 plans changes the first time and `No changes` the second time.

## Part 3. Servers, load balancer, RDS (stack `cluster`)

1. `mkdir -p .lab && chmod 700 .lab`
2. `ssh-keygen -q -t ed25519 -N '' -C dbre-lab -f .lab/id_ed25519`
3. `bash scripts/check-packages.sh` confirms that every pinned version still exists.
4. Copy both example files in `infra/cluster` and fill them in.
5. `terraform -chdir=infra/cluster init -input=false -backend-config=backend.hcl`
6. `scripts/tf.sh plan cluster all`
7. `scripts/tf.sh apply cluster all`. RDS alone took 16 min 33 s.
8. `scripts/make-pki.sh` creates one certificate per server.
9. `scripts/make-inventory.sh <profile>` writes the server list for Ansible.

Check: `cd ansible`, then `ansible all -m ping`. Every server answers `pong`. A new server can need a few minutes.

## Part 4. Software, in this order

`scripts/play.sh` can be started from any folder.

| # | Command | Needs |
|---|---|---|
| 1 | `scripts/play.sh etcd.yml` | Part 3. Also sets server names on all servers |
| 2 | `scripts/play.sh db.yml` | 1 |
| 3 | `scripts/play.sh pgbouncer.yml` | 2 |
| 4 | `scripts/play.sh backup.yml` | 2 |
| 5 | `scripts/play.sh schema.yml` | 2, Docker running |
| 6 | `scripts/play.sh rds.yml` | 5. The cluster gets a new column before RDS does |

First full backup, from the `ansible` folder:

`ansible db -b -m command -a "sudo -u postgres /usr/local/bin/pg-backup full"`

Only the primary makes it. The two others say "not the primary, nothing to do".

## Part 5. Data

1. `scripts/play.sh simulator.yml -e "run='backfill --days 21'"`
2. `scripts/play.sh simulator.yml -e run=verify`

Check: `RESULT: PASS`, missing 0, duplicate 0.

## Part 6. Is the build good?

| Check | Expected |
|---|---|
| Part 4, run a second time | `changed=0` on every server |
| `scripts/tf.sh plan <stack> check` for all three stacks | `No changes` |
| `scripts/play.sh run-sql.yml -e file=tests/permissions.sql` | 15 PASS |
| `scripts/play.sh ops-run.yml -e script=tests/rds-permissions.sh` | 10 PASS |
| `scripts/play.sh pooler-primary-test.yml` | 3 PASS |
| `scripts/play.sh replication-status.yml` | slot active, subscription running |
| `scripts/play.sh rds.yml --tags compare` | the same three lines on RDS and on the primary |

## Part 7. Monitoring

1. `scripts/play.sh monitoring.yml` needs every step of Part 4, because it uses their roles and certificates.
2. Wait a minute, then `scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/status.py`
3. `scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/check-panels.py`
4. `scripts/open-grafana.sh <profile>`, then open http://localhost:3000. Leave it running.
5. Fire every alert: `scripts/fire-alerts.sh sessions`, then `scripts/fire-alerts.sh rest <profile>`. About 30 minutes.
   It cuts the power of the primary and drops the replication slot. **Only for a lab.**

Check: step 2 says `24 of 24 up`, step 3 says `RESULT: PASS`, and step 2 after step 5 lists every alert as fired.

After a restart of `ops1` run `monitoring.yml` again. Its two one-time passwords exist only in memory.
To change a dashboard edit `monitoring/make-dashboards.py`, run it, then `monitoring.yml --tags rules`.

## Part 8. Migrations after the first build

1. Write the file `sql/migrations/V<next>__<name>.sql`. Never edit one that is released.
2. `scripts/release.sh sql/migrations/V<next>__<name>.sql` checks it, applies it and compares the server with the files.
3. `scripts/play.sh drift.yml` at any time: finds changes that somebody made by hand.
4. `pipeline/test.sh` after a change to the pipeline: six migrations, three must be refused.

Needs Docker with the image `dbre-lab/patroni-timescaledb:16`. A new build runs `schema.yml` without the checks.

## For the automation

- **Stop for a person** at the plans of Parts 1 to 3. They create access rules and cost money.
- **Runs unattended:** Parts 4 to 6, and Part 7 up to step 3.
- **Do not repeat blindly:** Part 1 step 7 (moves the state) and Part 3 step 2 (a new key locks you out of
  running servers).
- **Wait on a check, not on a timer:** `ansible all -m ping` before Part 4.
- **Never keep in Git:** `.lab/`, `*.tfvars`, `backend.hcl`. A pipeline needs them from its own secret store.
