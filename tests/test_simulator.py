"""Which errors the simulator retries. The first three were seen in real power cuts or reproduced."""
import pathlib
import sys

import psycopg2
import pytest

sys.path.insert(0, str(pathlib.Path(__file__).parents[1] / "simulator"))
import simulator  # noqa: E402


class Coded(psycopg2.DatabaseError):
    pgcode = None

    def __init__(self, code):
        super().__init__(code)
        self.pgcode = code


@pytest.mark.parametrize("error, expected", [
    (psycopg2.DatabaseError("SSL SYSCALL error: Connection timed out"), True),
    (psycopg2.InterfaceError("connection already closed"), True),
    (psycopg2.OperationalError("server closed the connection unexpectedly"), True),
    (Coded("25006"), True),   # read-only: the old primary came back as a replica
    (Coded("57P01"), True),   # server is shutting down
    (Coded("08P01"), True),   # PgBouncer lost its server
    (Coded("23502"), False),  # NOT NULL violated: bad data stays bad
    (Coded("42501"), False),  # permission denied
    (psycopg2.ProgrammingError("no results to fetch"), False),
])
def test_worth_retrying(error, expected):
    assert simulator.worth_retrying(error) is expected


def test_readings_are_repeatable():
    profile = simulator.load_profile()
    assert len(profile) == 21
    assert simulator.reading(profile, 7, 1766620800) == simulator.reading(profile, 7, 1766620800)
