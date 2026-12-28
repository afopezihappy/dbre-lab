import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "drills"))
from failover_drill import baseline_ok, changed_since, compare_writes, compute_metrics, verdict


def test_outage_is_measured_from_kill_to_first_success():
    events = [(1.0, True, 1), (2.0, True, 2), (10.5, False, 3), (12.0, False, 3), (31.0, True, 3), (31.1, True, 4)]
    m = compute_metrics(events, t_kill=10.0)
    assert m["outage_observed"] and m["recovered"]
    assert m["rto_from_kill_s"] == 21.0
    assert m["write_outage_s"] == 29.0          # last success at 2.0, next at 31.0
    assert m["failed_attempts"] == 2


def test_no_failures_means_no_outage():
    m = compute_metrics([(1.0, True, 1), (11.0, True, 2)], t_kill=10.0, stall_s=30)
    assert m == {"outage_observed": False, "recovered": True, "rto_from_kill_s": 0.0,
                 "first_recovery_s": 0.0, "write_outage_s": 0.0, "failed_attempts": 0}


def test_never_recovering_is_reported():
    m = compute_metrics([(1.0, True, 1), (10.5, False, 2), (20.0, False, 2)], t_kill=10.0)
    assert m["recovered"] is False and m["rto_from_kill_s"] is None


def test_lost_and_in_doubt_writes_are_separated():
    w = compare_writes(acked=[1, 2, 3, 4], stored=[1, 2, 4, 5])
    assert w["lost"] == [3]
    assert w["stored_not_acknowledged"] == [5]


GOOD_CHECKS = {"leader_changed": True, "timeline_advanced": True, "endpoint_is_primary": True, "old_primary_rejoined": True}
GOOD = {"outage_observed": True, "recovered": True, "rto_from_kill_s": 25.0}


def test_verdict_needs_both_targets():
    assert verdict(GOOD, {"lost": []}, 60, 0, GOOD_CHECKS)["pass"] is True
    assert verdict(GOOD, {"lost": [7]}, 60, 0, GOOD_CHECKS)["pass"] is False
    assert verdict({**GOOD, "rto_from_kill_s": 90.0}, {"lost": []}, 60, 0, GOOD_CHECKS)["pass"] is False
    assert verdict({**GOOD, "recovered": False, "rto_from_kill_s": None}, {"lost": []}, 60, 0, GOOD_CHECKS)["pass"] is False


def test_no_outage_is_not_a_pass():
    m = compute_metrics([(1.0, True, 1), (11.0, True, 2)], t_kill=10.0, stall_s=30)
    assert verdict(m, {"lost": []}, 60, 0, GOOD_CHECKS)["pass"] is False


def test_a_write_that_hangs_is_an_outage():
    m = compute_metrics([(9.9, True, 1), (90.0, True, 2), (90.1, True, 3)], t_kill=10.0)
    assert m["outage_observed"] and m["rto_from_kill_s"] == 80.0


def test_brief_recovery_then_permanent_outage_is_not_recovered():
    m = compute_metrics([(9.9, True, 1), (10.1, False, 2), (10.2, True, 2), (10.3, False, 3), (12.0, False, 3)], t_kill=10.0)
    assert m["recovered"] is False


def test_rto_counts_until_writes_stay_up():
    m = compute_metrics([(9.9, True, 1), (10.1, False, 2), (10.2, True, 2), (10.3, False, 3), (12.0, True, 3)], t_kill=10.0)
    assert m["rto_from_kill_s"] == 2.0


@pytest.mark.parametrize("name", sorted(GOOD_CHECKS))
def test_each_failed_check_fails_the_drill(name):
    assert verdict(GOOD, {"lost": []}, 60, 0, {**GOOD_CHECKS, name: False})["pass"] is False


def test_baseline_needs_unbroken_writes_before_the_kill():
    good = [(i * 0.05, True, i) for i in range(1, 31)]
    assert baseline_ok(good) is True
    assert baseline_ok([(t, False, 1) for t, _, _ in good]) is False
    assert baseline_ok(good + [(1.6, False, 31)]) is False
    assert baseline_ok(good[:5]) is False


def test_cluster_must_not_change_during_warmup():
    before = {"leader": "pg1", "sync": "pg2", "timeline": 4}
    assert changed_since(before, dict(before)) == []
    assert changed_since(before, {"leader": "pg2", "sync": "pg3", "timeline": 5}) == ["leader", "sync", "timeline"]


def test_first_recovery_is_reported_separately():
    m = compute_metrics([(9.9, True, 1), (10.1, False, 2), (40.0, True, 2), (95.0, False, 3), (95.1, True, 3)], t_kill=10.0)
    assert m["first_recovery_s"] == 30.0 and m["rto_from_kill_s"] == 85.1
