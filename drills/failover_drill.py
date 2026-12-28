#!/usr/bin/env python3
"""Failover drill: kill the primary under load and measure RTO and RPO.

What it does
  1. Writes a numbered row through the HAProxy read-write endpoint every few
     milliseconds and records every write the database acknowledged.
  2. After a warm-up, finds the Patroni leader and kills its container.
  3. Keeps writing, timing how long writes are unavailable.
  4. After the observation window, compares the acknowledged writes with what
     is stored. Any acknowledged write that is missing counts as data loss.
  5. Restarts the killed node and times how long it takes to rejoin as a replica.
  6. Writes a Markdown and a JSON report into reports/.

RTO here = seconds from the kill until writes succeed again.
RPO here = number of acknowledged writes that are missing afterward (target 0).
"""
import argparse
import json
import os
import subprocess
import sys
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path

NODES = ["pg1", "pg2", "pg3"]
PATRONICTL = ["patronictl", "-c", "/etc/patroni/patroni.yml", "list", "-f", "json"]


# ---------- pure logic (unit tested in tests/test_metrics.py) ----------

def compute_metrics(events, t_kill, stall_s=3.0):
    """events: list of (timestamp, ok, seq) in time order. t_kill: kill time.

    Returns the write outage as seen by the client. A failed write counts as
    trouble, and so does a write that hung for longer than stall_s. The outage
    ends at the first success after the last trouble, so a brief recovery
    followed by another failure does not count as recovered.
    """
    first_bad = last_bad = None
    failed = 0
    for i, (t, ok, _) in enumerate(events):
        if t < t_kill:
            continue
        hung = i > 0 and t - events[i - 1][0] > stall_s
        if ok and not hung:
            continue
        failed += not ok
        first_bad = i if first_bad is None else first_bad
        last_bad = i
    if first_bad is None:
        return {"outage_observed": False, "recovered": True, "rto_from_kill_s": 0.0,
                "first_recovery_s": 0.0, "write_outage_s": 0.0, "failed_attempts": 0}
    ok_after = [t for t, ok, _ in events[last_bad:] if ok]
    if not ok_after:
        return {"outage_observed": True, "recovered": False, "rto_from_kill_s": None,
                "first_recovery_s": None, "write_outage_s": None, "failed_attempts": failed}
    ok_before = [t for t, ok, _ in events[:first_bad] if ok]
    last_ok_before = ok_before[-1] if ok_before else t_kill
    first_recovery = next(t for t, ok, _ in events[first_bad:] if ok)
    return {"outage_observed": True, "recovered": True,
            "rto_from_kill_s": round(ok_after[0] - t_kill, 3),
            "first_recovery_s": round(first_recovery - t_kill, 3),
            "write_outage_s": round(ok_after[0] - last_ok_before, 3),
            "failed_attempts": failed}


def baseline_ok(events, needed=20):
    """True if the last `needed` writes before the kill all succeeded."""
    recent = events[-needed:]
    return len(recent) == needed and all(ok for _, ok, _ in recent)


def changed_since(before, now):
    """Names of the cluster facts that differ between two snapshots."""
    return [key for key in before if before[key] != now[key]]


def compare_writes(acked, stored):
    """acked: seqs the client saw acknowledged. stored: seqs found in the table."""
    acked, stored = set(acked), set(stored)
    return {"acknowledged": len(acked), "stored": len(stored),
            "lost": sorted(acked - stored),
            # Committed on the server but the acknowledgment never reached the
            # client (connection died first). Not data loss.
            "stored_not_acknowledged": sorted(stored - acked)}


def verdict(metrics, writes, rto_target_s, rpo_target_rows, checks):
    """checks: named True/False facts proving that a real failover happened."""
    rpo_ok = len(writes["lost"]) <= rpo_target_rows
    rto_ok = (metrics["outage_observed"] and metrics["recovered"]
              and metrics["rto_from_kill_s"] <= rto_target_s)
    failover_ok = metrics["outage_observed"] and all(checks.values())
    return {"rpo_pass": rpo_ok, "rto_pass": rto_ok, "failover_pass": failover_ok,
            "pass": rpo_ok and rto_ok and failover_ok}


# ---------- cluster helpers ----------

def cluster_members():
    """Ask any reachable node for the Patroni member list."""
    for node in NODES:
        try:
            out = subprocess.run(["docker", "exec", node] + PATRONICTL, capture_output=True,
                                 text=True, timeout=15)
            if out.returncode == 0 and out.stdout.strip():
                return json.loads(out.stdout)
        except (subprocess.SubprocessError, json.JSONDecodeError):
            continue
    return []


def find_leader():
    for m in cluster_members():
        if m.get("Role") == "Leader":
            return m.get("Member")
    return None


def member_state(name):
    for m in cluster_members():
        if m.get("Member") == name:
            return m.get("Role"), m.get("State")
    return None, None


def wait_for_sync_standby(timeout_s=60):
    """Return the synchronous standby's name, or None if none appears in time."""
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        for m in cluster_members():
            if m.get("Role") == "Sync Standby" and m.get("State") == "streaming":
                return m.get("Member")
        time.sleep(2)
    return None


def snapshot():
    """Leader, streaming synchronous standby and timeline, from one member list."""
    now = {"leader": None, "sync": None, "timeline": None}
    for m in cluster_members():
        if m.get("Role") == "Leader":
            now["leader"], now["timeline"] = m.get("Member"), m.get("TL")
        elif m.get("Role") == "Sync Standby" and m.get("State") == "streaming":
            now["sync"] = m.get("Member")
    return now


def leader_timeline():
    for m in cluster_members():
        if m.get("Role") == "Leader":
            return m.get("TL")
    return None


def docker(*args):
    return subprocess.run(["docker", *args], capture_output=True, text=True, timeout=60)


# ---------- database ----------

def dsn(args):
    password = os.environ.get("DRILL_PASSWORD")
    if not password:
        sys.exit("DRILL_PASSWORD is not set. Run through 'make drill-failover' or export it from .env.")
    return (f"host={args.host} port={args.port} dbname=telemetry user=drill password={password} "
            "connect_timeout=3 keepalives=1 keepalives_idle=1 keepalives_interval=1 keepalives_count=3 "
            "tcp_user_timeout=3000 application_name=failover_drill")


def connect(conninfo):
    import psycopg
    return psycopg.connect(conninfo, autocommit=True)


def fetch_stored(conninfo, run_id, wait_s=120):
    """Read back every stored seq for this run, waiting for a primary if needed.

    Also returns whether the server that answered is a primary.
    """
    deadline = time.time() + wait_s
    last = None
    while time.time() < deadline:
        try:
            with connect(conninfo) as conn:
                rows = conn.execute("SELECT seq FROM drill.writes WHERE run_id = %s", (run_id,)).fetchall()
                in_recovery = conn.execute("SELECT pg_is_in_recovery()").fetchone()[0]
                return [r[0] for r in rows], not in_recovery
        except Exception as exc:  # primary still electing
            last = exc
            time.sleep(1)
    sys.exit(f"Could not read back the drill table within {wait_s}s: {last}")


# ---------- the drill ----------

def run(args):
    conninfo = dsn(args)
    run_id = str(uuid.uuid4())
    leader_before = find_leader()
    if not leader_before:
        sys.exit("No Patroni leader found. Is the cluster up? Try 'make status'.")
    sync_before = wait_for_sync_standby()
    if not sync_before:
        sys.exit("No synchronous standby is streaming, so RPO 0 cannot be tested. Check 'make status'.")
    timeline_before = leader_timeline()
    print(f"run_id={run_id}  leader before drill: {leader_before}  sync standby: {sync_before}")

    events, acked = [], set()
    conn, seq, last_error, in_doubt = None, 0, "", 0
    t_start, t_kill, killed = time.time(), None, False

    while True:
        now = time.time()
        if not killed and now - t_start >= args.warmup:
            if not baseline_ok(events):
                sys.exit("Not killing anything: writes were not succeeding before the kill, so there is no baseline.")
            before = {"leader": leader_before, "sync": sync_before, "timeline": timeline_before}
            changed = changed_since(before, snapshot())
            if changed:
                sys.exit(f"Not killing anything: {', '.join(changed)} changed during warm-up. Run the drill again.")
            print(f"killing {leader_before} ...")
            t_kill = time.time()    # before the command, so RTO is never understated
            result = docker("kill", leader_before)
            if result.returncode != 0:
                sys.exit(f"docker kill failed: {result.stderr.strip()}")
            killed = True
        if killed and time.time() - t_kill >= args.observe:
            break

        attempt = seq + 1
        try:
            if conn is None or conn.closed:
                conn = connect(conninfo)
            # ON CONFLICT covers the case where a write committed but its
            # acknowledgment was lost and the same seq is retried.
            cur = conn.execute("INSERT INTO drill.writes (run_id, seq) VALUES (%s, %s) ON CONFLICT DO NOTHING",
                               (run_id, attempt))
            in_doubt += cur.rowcount == 0    # already stored by an attempt that got no reply
            acked.add(attempt)
            seq = attempt
            events.append((time.time(), True, attempt))
        except Exception as exc:
            last_error = str(exc).strip().splitlines()[0] if str(exc).strip() else type(exc).__name__
            events.append((time.time(), False, attempt))
            try:
                if conn is not None:
                    conn.close()
            except Exception:
                pass
            conn = None
        time.sleep(args.interval)

    try:
        if conn is not None:
            conn.close()
    except Exception:
        pass

    metrics = compute_metrics(events, t_kill)
    stored, endpoint_is_primary = fetch_stored(conninfo, run_id)
    writes = compare_writes(acked, stored)
    leader_after, timeline_after = find_leader(), leader_timeline()

    # Bring the old primary back and time how long it takes to rejoin.
    print(f"restarting {leader_before} ...")
    t_restart = time.time()
    docker("start", leader_before)
    rejoin_s, role, state = None, None, None
    while time.time() - t_restart < args.rejoin_timeout:
        role, state = member_state(leader_before)
        if role in ("Replica", "Sync Standby") and state == "streaming":
            rejoin_s = round(time.time() - t_restart, 1)
            break
        time.sleep(2)

    checks = {
        "leader_changed": bool(leader_after) and leader_after != leader_before,
        "timeline_advanced": bool(timeline_before and timeline_after) and timeline_after > timeline_before,
        "endpoint_is_primary": endpoint_is_primary,
        "old_primary_rejoined": rejoin_s is not None,
    }
    result = verdict(metrics, writes, args.rto_target, args.rpo_target, checks)
    report = {
        "drill": "failover",
        "run_id": run_id,
        "started_utc": datetime.fromtimestamp(t_start, timezone.utc).isoformat(timespec="seconds"),
        "killed_node": leader_before,
        "new_leader": leader_after,
        "sync_standby_before": sync_before,
        "timeline": [timeline_before, timeline_after],
        "checks": checks,
        "in_doubt_writes_confirmed_on_retry": in_doubt,
        "write_interval_s": args.interval,
        "metrics": metrics,
        "writes": {**writes, "lost_count": len(writes["lost"]),
                   "stored_not_acknowledged_count": len(writes["stored_not_acknowledged"])},
        "old_primary_rejoin_s": rejoin_s,
        "old_primary_final_role": role,
        "last_error_seen": last_error,
        "targets": {"rto_s": args.rto_target, "rpo_rows": args.rpo_target},
        "result": result,
    }
    write_report(report)
    return 0 if result["pass"] else 1


def write_report(r):
    out = Path(__file__).resolve().parent.parent / "reports"
    out.mkdir(exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    (out / f"failover-{stamp}.json").write_text(json.dumps(r, indent=2))
    m, w, res = r["metrics"], r["writes"], r["result"]
    fmt = lambda v, unit="": "n/a" if v is None else f"{v}{unit}"
    md = f"""# Failover drill report

- Run: `{r['run_id']}`
- Started (UTC): {r['started_utc']}
- Node killed: **{r['killed_node']}** (the primary)
- New primary: **{r['new_leader']}**

## Result: {'PASS' if res['pass'] else 'FAIL'}

| Measure | Result | Target | Status |
|---|---|---|---|
| RTO: seconds from kill until writes succeed again | {fmt(m['rto_from_kill_s'], ' s')} | {r['targets']['rto_s']} s | {'pass' if res['rto_pass'] else 'FAIL'} |
| RPO: acknowledged writes missing afterward | {w['lost_count']} | {r['targets']['rpo_rows']} | {'pass' if res['rpo_pass'] else 'FAIL'} |

## Proof that a failover happened: {'pass' if res['failover_pass'] else 'FAIL'}

| Check | Result |
|---|---|
| Writes were interrupted | {m['outage_observed']} |
| A different node is leader | {r['checks']['leader_changed']} |
| Timeline advanced ({r['timeline'][0]} to {r['timeline'][1]}) | {r['checks']['timeline_advanced']} |
| Read-back came from a primary | {r['checks']['endpoint_is_primary']} |
| Old primary is streaming again | {r['checks']['old_primary_rejoined']} |

## Detail

| Item | Value |
|---|---|
| Writes acknowledged to the client | {w['acknowledged']} |
| Rows found in the table | {w['stored']} |
| Acknowledged but missing (data loss) | {w['lost_count']} |
| Stored but never acknowledged (commit landed, reply lost) | {w['stored_not_acknowledged_count']} |
| Committed, reply lost, confirmed on retry | {r['in_doubt_writes_confirmed_on_retry']} |
| Write outage seen by the client | {fmt(m['write_outage_s'], ' s')} |
| First successful write after the kill | {fmt(m['first_recovery_s'], ' s')} |
| Failed write attempts during the outage | {m['failed_attempts']} |
| Old primary rejoined as a replica after | {fmt(r['old_primary_rejoin_s'], ' s')} (final role: {r['old_primary_final_role']}) |
| Last client error | {r['last_error_seen'] or 'none'} |

Method: one row every {r['write_interval_s']} s through the HAProxy read-write endpoint. The primary's
container was killed with `docker kill` (no clean shutdown). Synchronous standby before the kill: {r['sync_standby_before']}.
"""
    path = out / f"failover-{stamp}.md"
    path.write_text(md)
    print(md)
    print(f"report written to reports/{path.name}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=15000, help="HAProxy read-write port")
    p.add_argument("--interval", type=float, default=0.05, help="seconds between writes")
    p.add_argument("--warmup", type=float, default=15, help="seconds of load before the kill")
    p.add_argument("--observe", type=float, default=90, help="seconds to keep writing after the kill")
    p.add_argument("--rejoin-timeout", type=float, default=180)
    p.add_argument("--rto-target", type=float, default=60, help="pass if writes resume within this many seconds")
    p.add_argument("--rpo-target", type=int, default=0, help="pass if at most this many acknowledged writes are lost")
    sys.exit(run(p.parse_args()))


if __name__ == "__main__":
    main()
