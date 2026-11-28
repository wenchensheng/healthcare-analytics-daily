# Day 004 — Clinic outlier: which site's no-show rate stays above the network, month after month

**Date:** 2026-11-28 (America/New_York) · **Skills:** SQL window functions (`SUM() OVER` by month, leave-one-out peer rates, `RANK`, `ROW_NUMBER` gaps-and-islands, rolling 3-month rate), two-proportion z-scores, indirect standardization, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![C05 Brookfield monthly no-show rate and z-score against peer clinics](chart.png)

## Business question

[Day 001](../day-001-monthly-no-show-by-visit-type/) and [Day 002](../day-002-long-lead-bookings-by-clinic-modality/) showed that C05 Brookfield has the highest two-year no-show rate. A two-year average can hide a few bad months, though. **Does any clinic's no-show rate stay above the network month after month, by a margin that is bigger than noise, and how much of that gap is explained by the clinic's visit mix?** A health-system operations lead uses the answer to decide whether a site needs a standing improvement plan or just a watch.

**Definition:** no-show rate = no-shows ÷ (completed + no-shows); cancellations are excluded. The network is all six outpatient clinics combined. Each clinic-month is compared with its **peers** (the other five clinics that month) with a two-proportion z-score, pooled on the network rate for the month. |z| ≥ 2 is treated as a real signal.

## Approach

1. Use `fact_appointment` and `dim_clinic` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (January 2024–December 2025, Amber Ridge Health — fictional).
2. Check coverage first: **6** clinics × **24** months = **144** clinic-months, all populated (209–396 eligible visits each), with 0 visits missing a clinic or failing to match `dim_clinic`.
3. Run the named queries in [`query.sql`](query.sql): two-year rate by clinic; one row per clinic-month with network rate, peer rate, gap, z-score, monthly rank, and rolling 3-month rate (all window functions); a persistence scorecard per clinic, including the longest run of months above the network (gaps-and-islands); rate by year; and observed versus expected no-shows, where expected scores each visit at the network rate for its lead-time band, modality, and visit type.
4. Recompute the z-scores in pandas in the notebook as a cross-check, then plot C05 against the network and the other clinics.

## Results

Of **45,090** completed or no-show visits, **7,898** were no-shows: **17.5%** network-wide.

**One clinic stands apart over two years:**

| Rank | Clinic | Eligible visits | No-shows | No-show rate | Gap vs network | Gap vs peers |
|---:|---|---:|---:|---:|---:|---:|
| 1 | C05 Brookfield Medical Group | 7,504 | 1,930 | **25.7%** | +8.2 pts | +9.8 pts |
| 2 | C04 Lakeside Family Practice | 7,771 | 1,269 | **16.3%** | -1.2 pts | -1.4 pts |
| 3 | C03 Cedar Hollow Clinic | 7,229 | 1,172 | **16.2%** | -1.3 pts | -1.6 pts |
| 4 | C06 Pine Ridge Clinic | 6,973 | 1,108 | **15.9%** | -1.6 pts | -1.9 pts |
| 5 | C01 Maple Street Primary Care | 8,021 | 1,265 | **15.8%** | -1.7 pts | -2.1 pts |
| 6 | C02 Oakridge Family Medicine | 7,592 | 1,154 | **15.2%** | -2.3 pts | -2.8 pts |

**And it is every month, not an average of a few bad ones:**

| Clinic | Months above network | Months z ≥ 2 | Months z ≤ −2 | Months ranked worst | Longest run above (months) | Gap range vs network | Mean z |
|---|---:|---:|---:|---:|---:|---|---:|
| C05 Brookfield | **24 of 24** | **24** | 0 | 24 | 24 | +3.8 to +11.7 pts | **4.19** |
| C04 Lakeside | 10 of 24 | 0 | 3 | 0 | 3 | -5.1 to +2.4 pts | -0.61 |
| C03 Cedar Hollow | 6 of 24 | 0 | 1 | 0 | 1 | -5.3 to +1.2 pts | -0.67 |
| C01 Maple Street | 5 of 24 | 0 | 3 | 0 | 2 | -5.5 to +2.7 pts | -0.92 |
| C06 Pine Ridge | 4 of 24 | 0 | 1 | 0 | 2 | -4.3 to +1.2 pts | -0.78 |
| C02 Oakridge | 1 of 24 | 0 | 5 | 0 | 1 | -5.9 to +0.9 pts | -1.20 |

C05's monthly z-score never fell below **2.03** (April 2025, its best month at **20.9%**) and peaked at **6.01** (July 2025, 27.4% against a 15.7% network). Its best month was still higher than 119 of the 120 clinic-months at the other five sites. No other clinic reached z ≥ 2 in any month; their highest was **1.51**.

**It is barely improving:** C05 ran **26.5%** in 2024 and **25.0%** in 2025, still **9.6** points above its peers in 2025 (from **10.1** in 2024).

**Visit mix explains part of the gap, not all of it.** Scored at network rates for its own lead-time, modality, and visit-type mix, C05 would expect **1,693.2** no-shows (**22.6%**); it had **1,930**, an observed-to-expected ratio of **1.14**. Every other clinic sits between **0.92** and **0.98**. So about 5.1 of C05's 8.2-point gap to the network comes from how its visits are booked (longer lead times and more in-person visits, per Days 002–003), and the rest is a site-level gap.

## Takeaway for a clinic manager

1. **Put C05 Brookfield on a standing improvement plan, not a watch list.** Twenty-four straight months above the network, each one statistically clear of its peers, is a structural problem; waiting for it to regress to the mean will not work.
2. **Start with the part that is explained: booking mix.** Shortening in-person booking windows and offering video when the next in-person slot is more than two weeks out (Days 002–003) targets the 22.6% that Brookfield's mix alone predicts.
3. **Then investigate the site-level residual (1.14×).** Compare Brookfield's reminder workflow, confirm-or-release process, and access barriers with the five peer sites, and track the monthly z-score from this query as the scorecard: success is the bar dropping below 2.
