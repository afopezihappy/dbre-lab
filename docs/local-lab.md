# The local lab in Docker

The first phase: the same kind of cluster in Docker on one computer. It costs nothing. The AWS platform is in the [README](../README.md).

## Local Phase 1: high availability

| Piece | What it is |
|---|---|
| `pg1`, `pg2`, `pg3` | PostgreSQL 16 with TimescaleDB, each managed by Patroni |
| `etcd1`, `etcd2`, `etcd3` | The consensus store Patroni uses to elect one leader |
| `haproxy` | One endpoint. Inside Docker, port 5000 always reaches the primary and 5001 the replicas. On the Mac they are 127.0.0.1:15000 and 15001, because macOS uses 5000 and 7000 |
| Synchronous replication | A commit is acknowledged only after a second node has it |
| `drills/failover_drill.py` | Kills the primary under load and measures RTO and RPO |

### Prerequisites

- Docker Desktop (or Docker Engine with the compose plugin), with at least 4 GB of memory
- Python 3.10 or newer
- `make`

### Run it

```bash
cp .env.example .env          # then edit .env and set three passwords
make up                       # build the image and start seven containers
make status                   # wait until one Leader and two replicas are "running" / "streaming"
make init                     # create the telemetry database, extensions and the drill role
make test                     # unit tests for the drill's measurement logic
make drill-failover           # the drill (about two minutes)
```

### What you should see

`make status` shows one `Leader`, one `Sync Standby` and one `Replica`.

`make drill-failover` writes a row every 50 ms, kills the primary after 15
seconds, keeps writing for 90 seconds, then prints a report and saves it in
`reports/`. The report gives:

- **RTO**: seconds from the kill until writes succeed again.
- **RPO**: acknowledged writes that are missing afterward. With synchronous
  replication this must be 0.
- How long the old primary took to rejoin as a replica.

The drill exits with an error if any acknowledged write is lost or if writes do
not resume within the target (60 seconds by default). It also fails if it cannot prove that a
different node took over and that the old primary came back.

### Useful commands

```bash
make psql          # psql on the current primary, through the endpoint
make switchover    # planned handover of the primary role
make logs          # follow the database logs
make down          # stop, keep data
make destroy       # stop and delete all data
```

HAProxy's status page is at http://127.0.0.1:17000.

### Tuning the failover time

Failover time is mostly Patroni's `ttl` (30 s here): the cluster waits for the leader's
lease to run out before electing a new one. The lease is renewed every `loop_wait` (10 s),
so 20 to 30 s of it is left when the primary dies. Lower values shorten RTO but make the
cluster more likely to fail over on a brief network blip.

These settings live in etcd. `docker/patroni/patroni.yml` supplies them only when the
cluster is first created, so editing that file later changes nothing. To change a running
cluster:

```bash
docker exec -it pg1 patronictl -c /etc/patroni/patroni.yml edit-config
```

Run the drill again afterward and record both results.

### Troubleshooting

- **Image build fails on an Apple Silicon Mac:** add `platform: linux/amd64` under the `x-pg` block in `docker-compose.yml` and run `make up` again.
- **`make init` cannot connect:** the cluster is still electing a leader. Run `make status` and retry once a Leader is shown.
- **Port already in use:** change the left side of the port mappings for `haproxy` in `docker-compose.yml`, and run the drill directly with `.venv/bin/python drills/failover_drill.py --port <port>` after exporting `DRILL_PASSWORD`.
- **Start over cleanly:** `make destroy && make up`.

### Status of this code

Run end to end on Docker Desktop (Apple Silicon) on 2026-12-25. Found and fixed on the first run:

- macOS already listens on ports 5000 and 7000, so the host ports are now 15000, 15001 and 17000.
- Package and image versions were not pinned.
- The drill could report PASS without a real failover. It now needs proof of one.

`failsafe_mode` is in the AWS spec but not in this local configuration, so it is untested.
