# Day 032 — ED throughput funnel by acuity

**Date:** 2026-12-25 (America/New_York) · **Skills:** SQL (window-function median and 90th percentile, stage intervals, conditional aggregation, data checks), pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![ED throughput by acuity](chart.png)

## Business question

Where does time go in an emergency visit, and does that differ by how urgent the patient is? Total length of stay (arrival to departure) is split into three stages: arrival to triage, triage to provider, and provider to departure.

## Approach

1. Table: `fact_ed_visit` (8,000 synthetic visits, 2024–2025). Acuity 1 is the most urgent, 5 the least.
2. Stage times use the 7,286 seen visits. The 714 left-without-being-seen (LWBS) visits are kept in the funnel but not in stage times, because 496 of them have no provider timestamp. Seen visits have no missing or out-of-order timestamps.
3. [query.sql](query.sql) computes stage means (which add up to total stay), nearest-rank medians and 90th percentiles, an all-arrivals funnel, and provider wait by time of arrival.
4. The notebook draws the chart and cross-checks the SQL with pandas.

## Results

### Where the time goes (mean minutes, seen visits)

| Acuity | Seen visits | Arrival to triage | Triage to provider | Provider to departure | Total | Share before provider |
|---|---:|---:|---:|---:|---:|---:|
| 1 | 318 | 17.1 | 34.4 | 152.3 | 203.8 | 25.3% |
| 2 | 1,058 | 16.9 | 46.0 | 139.4 | 202.4 | 31.1% |
| 3 | 2,846 | 17.2 | 58.3 | 124.1 | 199.6 | 37.8% |
| 4 | 2,065 | 17.2 | 70.6 | 110.4 | 198.2 | 44.3% |
| 5 | 999 | 17.0 | 82.3 | 93.6 | 192.9 | 51.5% |

Total stay differs by only 10.9 minutes between acuity 1 and 5, but the share spent before seeing a provider doubles. A single total-stay average would hide this.

### Funnel (all arrivals)

| Acuity | Arrivals | Triage-to-provider median / P90, seen visits (min) | Seen within 60 min of arrival | LWBS |
|---|---:|---:|---:|---:|
| 1 | 328 | 35 / 50 | 68.3% | 3.0% |
| 2 | 1,106 | 47 / 64 | 37.3% | 4.3% |
| 3 | 3,058 | 59 / 75 | 15.7% | 6.9% |
| 4 | 2,340 | 71 / 87 | 4.8% | 11.8% |
| 5 | 1,168 | 83 / 100 | 0.9% | 14.5% |

The 60-minute line is an illustrative target chosen for this exercise, not a clinical standard.

### By time of arrival (mean arrival-to-provider minutes)

| Arrival time | Acuity 1–2 | Acuity 3 | Acuity 4–5 |
|---|---:|---:|---:|
| 00:00–06:59 | 38.3 | 50.6 | 67.5 |
| 07:00–14:59 | 64.7 | 79.0 | 95.6 |
| 15:00–23:59 | 62.0 | 77.5 | 93.3 |

## Takeaway for an emergency department manager

1. **Report stages by acuity, not one total.** Totals sit between 193 and 204 minutes while the provider wait ranges widely.
2. **Check the urgent pathway first.** Acuity 1–2 patients arriving 07:00–14:59 wait 64.7 minutes on average for a provider, against 38.3 overnight. A dedicated daytime and evening route for urgent patients is the first thing to test.
3. **Watch LWBS for the lower-acuity queue.** It reaches 14.5% at acuity 5. A fast-track lane is worth piloting, with LWBS as the outcome measure.
4. **Look at triage separately.** Arrival to triage is about 17 minutes at every acuity, so triage time is not being shortened for urgent patients.

## Limits

- The data are synthetic. The generator makes provider wait rise with lower acuity and gives lower-acuity patients shorter post-provider time, so the flat total is built in and says nothing about real emergency departments.
- Waits for acuity 1 are far longer than a real department would accept; real most-urgent patients are normally seen almost immediately.
- LWBS visits are left out of stage times, so lower-acuity waits are likely understated.
- One facility, no bed capacity or staffing data.
