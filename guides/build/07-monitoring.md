# Monitoring

**Estimated time:** 20 minutes

**What you will learn:**
- What Prometheus, Alertmanager and Grafana do
- Who watches the monitoring

**Prerequisites:**
- Build 06 is done

---

## The idea

**Prometheus** asks every server for numbers. **Alertmanager** sends a message when a rule is broken. **Grafana** draws.

If Prometheus itself dies, it cannot warn you. So it sends a heartbeat to CloudWatch every minute, and CloudWatch raises an
alarm when the heartbeat stops.

---

## Step 1: Install it

It installs the metric programs on all servers, and the three tools on `mon1`.

On your **Mac**, in the project folder:

```bash
scripts/play.sh monitoring.yml
```

---

## Step 2: Check the sources

Wait one minute first, so that Prometheus has asked everyone once.

On your **Mac**, in the project folder:

```bash
scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/status.py
```

Expected output (yours will differ):

```text
ok: [mon1] => {
    "msg": [
        "TARGETS 24 of 24 up",
        "RULE ERRORS none",
        "FIRED 29 of 29",
        "notifications_total 36.0",
        "notifications_failed_total 0.0",
        "exit code 0"
    ]
}
```

---

## Step 3: Check every panel

It runs the query behind every dashboard panel and looks for empty ones.

On your **Mac**, in the project folder:

```bash
scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/check-panels.py
```

The last line says `RESULT: PASS`.

---

## Step 4: Open Grafana

It makes a private connection from your Mac to `mon1`. Leave it running.

On your **Mac**, in the project folder:

```bash
scripts/open-grafana.sh [PROFILE]
```

Open `http://localhost:3000` in your browser. Press Ctrl-C in the terminal when you are done.

---

## Check

- [ ] All sources are up
- [ ] No panel is empty
