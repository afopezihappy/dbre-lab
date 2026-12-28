# How Late Readings Break the Totals

This is the main story of the project. No commands here.

## The picture

A shop puts its receipts in a box. Every evening the bookkeeper adds up the **last 3 days** and writes the totals in a book.
The owner reads only the book.

One branch is offline for 5 days, then sends all its receipts at once. They all go into the box. The bookkeeper adds up the
last 3 days as usual. **The first 2 days never reach the book.** Nobody made a mistake, and nothing reports one.

| In the shop | In TimescaleDB |
|---|---|
| Box of receipts | `telemetry.readings`, a hypertable |
| Book of totals | `telemetry.readings_5m` and `telemetry.readings_1h`, continuous aggregates |
| The bookkeeper | The refresh policy, a background job |
| "The last 3 days" | `start_offset => INTERVAL '3 days'` |

## The words

- **Hypertable:** one table that TimescaleDB splits into chunks, here one per day.
- **Continuous aggregate:** a stored result, for example energy per hour. It answers a dashboard fast.
- **Refresh policy:** the job that updates it. It looks only at a window between two offsets.
- **Invalidation:** TimescaleDB's note that something changed in a time range. A late reading makes such a note, but a policy
  handles only the notes inside its window.

## Why nobody notices

The job succeeded. It did exactly what it was told. Monitoring that asks "did the job fail?" stays green.

You have to ask another question: **do the totals match the raw readings?** That is what `monitor.aggregate_gap()` does.

## The fix, and the trap

**Fix:** a second policy from 80 days back to 3 days back, once an hour. It recalculates only hours that changed.

**Trap:** raw readings are deleted after 90 days, but their totals are kept. Refreshing an hour that has no raw readings
deletes its total too. So the window must end before day 90, and rebuilding the totals from scratch destroys history.

| Refresh window | Old totals kept, of 4,799 |
|---|---|
| From 80 days back | 4,799 |
| No limit | 0 |

## The numbers

| Offline | Energy missing before | After |
|---|---|---|
| 1 to 3 days | 0% | 0% |
| 5 days | 9.8% | 0% |
| 7 days | 20.0% | 0% |
| 14 days | 54.4% | 0% |

The percentages are the site's energy over 21 days, from 12 simulations.
