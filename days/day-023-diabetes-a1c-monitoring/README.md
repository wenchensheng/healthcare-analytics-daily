# Day 023 — Diabetes A1C monitoring: share of patients with diabetes who have a result in the calendar year

**Date:** 2026-12-17 (America/New_York) · **Skills:** SQL (HEDIS/CMS-style denominator and numerator logic on `fact_quality_event`, patient self-join across years, `LEFT JOIN` to a per-patient-year visit rollup to find missed opportunities, conditional `SUM(CASE …)` pivots by year, long-format segment table with `UNION ALL` and sort keys, A1C result bands with `SUM(COUNT(*)) OVER (PARTITION BY …)`, a `VALUES`-style month list with `CROSS JOIN` and a running `SUM() OVER` cumulative curve, `RANK() OVER` by clinic, gap-to-goal counts with `CAST` rounding up, `NOT EXISTS` data checks), Wilson 95% intervals, pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![A1C result bands for 2025, clinic monitoring rates 2024 to 2025, cumulative monitoring by month, and 2025 rates by segment with Wilson intervals](chart.png)

## Business question

An A1C test at least once a year is the basic monitoring step for patients with diabetes, and it feeds every diabetes control measure. **What share of patients with diabetes had an A1C result in 2024 and in 2025, which clinics and patient groups are behind, and were the untested patients out of reach, or were they seen and missed?**

**Definitions (HEDIS/CMS-style logic, not an official HEDIS or CMS specification):** **Denominator** = patients evaluated for `diabetes_a1c_tested` in the calendar year (`is_denominator` = 1); here that is every patient with `has_diabetes` = 1. **Numerator** = those with `is_numerator` = 1 (at least one A1C result in the year). **Monitoring rate** = numerator ÷ denominator. **Poor control** = A1C above 9.0% or no result in the year; **controlled** = below 8.0%. **Missed opportunity** = an untested patient who had at least one completed visit (any clinic) in the same year. The **85% goal** is an illustrative internal target, not a published benchmark.

## Approach

1. Use `fact_quality_event` with `dim_patient`, `dim_payer`, `dim_clinic` and `fact_appointment` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check that the denominator matches the diabetes flag, that there are no duplicate patient-years, and that every result has a value and a date inside its year.
2. Compute the monitoring rate by year, then pair each patient's two years.
3. Join untested patients to their completed visits in the same year to separate missed opportunities from patients who never came in.
4. Break 2025 down by home clinic, age band, payer, residence and sex, and add A1C result bands with a HEDIS-style poor-control count.
5. Build a cumulative monthly curve, and count the tests needed to reach 85% by clinic. In the notebook, add Wilson 95% intervals, rebuild the rates and the missed-opportunity count in pandas (they match the SQL) and draw the chart.

## Results

The data is clean: **2,776** A1C rows, **1,388** per year, one for each of the **1,388** patients with diabetes (of 8,000). **0** duplicate patient-years, **0** patients missing a year, **0** tested rows without a value and **0** results dated outside their year. A1C values range from 5.0% to 11.5%. The table holds one evaluation per patient-year, so it cannot show how many patients had two or more tests.

**Monitoring slipped from 79.8% in 2024 to 78.6% in 2025.**

| Year | Patients with diabetes | Tested | Not tested | Monitoring rate |
|---|---:|---:|---:|---:|
| 2024 | 1,388 | 1,107 | 281 | 79.8% |
| 2025 | 1,388 | 1,091 | 297 | 78.6% |

**The untested patients were not out of reach.** In 2025, **261 of the 297** untested patients (**87.9%**) had a completed visit that year, and **194** had a chronic-condition follow-up visit. Only **36** were not seen at all. Untested patients were about as likely to be seen as tested patients (90.0%).

| Year | Not tested | With a completed visit | With a chronic follow-up visit | No completed visit | Visits by untested patients | Untested with a visit | Tested with a visit |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2024 | 281 | 249 | 177 | 32 | 657 | 88.6% | 87.0% |
| 2025 | 297 | 261 | 194 | 36 | 686 | 87.9% | 90.0% |

**Gaps move around from year to year.** 866 patients (62.4%) were tested in both years, but **522** (37.6%) missed at least one year. Only 56 missed both.

| Pattern across years | Patients | Share |
|---|---:|---:|
| Tested both years | 866 | 62.4% |
| Tested 2024 only | 241 | 17.4% |
| Tested 2025 only | 225 | 16.2% |
| Tested neither year | 56 | 4.0% |

**C03 Cedar Hollow is the lagging clinic.** It fell **6.0 points** to **75.1%**, the lowest in 2025, and 40 of its 42 untested patients were seen during the year. C05 Brookfield is next at 76.7%. With 151–331 patients per clinic the Wilson intervals are wide (C03: about ±6.5 points), so a one-year drop is a flag to review, not proof.

| Home clinic | Geography | Patients (2025) | 2024 rate | 2025 rate | Change (pts) | Not tested 2025 | Not tested but seen | Rank (2025) |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | Urban | 331 | 74.6% | 78.5% | +3.9 | 71 | 61 | 3 |
| C02 Oakridge Family Medicine | Suburban | 218 | 85.3% | 82.6% | -2.7 | 38 | 32 | 1 |
| C03 Cedar Hollow Clinic | Rural | 169 | 81.1% | 75.1% | -6.0 | 42 | 40 | 6 |
| C04 Lakeside Family Practice | Suburban | 240 | 80.8% | 78.3% | -2.5 | 52 | 46 | 4 |
| C05 Brookfield Medical Group | Urban | 279 | 80.6% | 76.7% | -3.9 | 65 | 56 | 5 |
| C06 Pine Ridge Clinic | Rural | 151 | 78.1% | 80.8% | +2.7 | 29 | 26 | 2 |

**Patient groups are close together.** Among the larger groups, ages 65–74 are lowest at **76.6%** (down from 80.2%) and are the biggest single source of untested patients (98). Summit PPO (76.7%) and Medicare FFS (77.5%) sit just below the network; rural and urban/suburban patients are level.

| Dimension | Segment | Patients (2025) | 2024 rate | 2025 rate | Not tested 2025 |
|---|---|---:|---:|---:|---:|
| Age band | 0–17 | 19 | 73.7% | 84.2% | 3 |
| Age band | 18–34 | 79 | 81.0% | 81.0% | 15 |
| Age band | 35–49 | 227 | 77.5% | 80.2% | 45 |
| Age band | 50–64 | 347 | 81.0% | 79.0% | 73 |
| Age band | 65–74 | 419 | 80.2% | 76.6% | 98 |
| Age band | 75+ | 297 | 79.5% | 78.8% | 63 |
| Payer | Medicare FFS | 408 | 79.4% | 77.5% | 92 |
| Payer | Medicaid | 257 | 80.2% | 81.7% | 47 |
| Payer | Summit PPO | 408 | 80.1% | 76.7% | 95 |
| Payer | Birch HMO | 249 | 77.5% | 77.9% | 55 |
| Payer | Self–pay | 66 | 86.4% | 87.9% | 8 |
| Residence | Urban / suburban | 1,001 | 80.1% | 78.5% | 215 |
| Residence | Rural | 387 | 78.8% | 78.8% | 82 |
| Sex | Female | 751 | 80.2% | 79.8% | 152 |
| Sex | Male | 637 | 79.3% | 77.2% | 145 |

**Most of the poor-control group is a testing gap.** In 2025, **382** patients (27.5%) count as poorly controlled under the HEDIS-style rule, but only 85 of them had a result above 9.0%. The other **297** (**77.7%**) simply had no result. Among tested patients, 7.8% were above 9.0%.

| Year | A1C band | Patients | Share of patients with diabetes |
|---|---|---:|---:|
| 2024 | Below 7.0% | 374 | 26.9% |
| 2024 | 7.0%–7.9% | 401 | 28.9% |
| 2024 | 8.0%–9.0% | 248 | 17.9% |
| 2024 | Above 9.0% | 84 | 6.1% |
| 2024 | No result | 281 | 20.2% |
| 2025 | Below 7.0% | 375 | 27.0% |
| 2025 | 7.0%–7.9% | 353 | 25.4% |
| 2025 | 8.0%–9.0% | 278 | 20.0% |
| 2025 | Above 9.0% | 85 | 6.1% |
| 2025 | No result | 297 | 21.4% |

| Year | Patients | Controlled (below 8.0%) | Above 9.0% | No result | Poor control or missing | Controlled | Poor control | Missing share of poor control |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 2024 | 1,388 | 775 | 84 | 281 | 365 | 55.8% | 26.3% | 77.0% |
| 2025 | 1,388 | 728 | 85 | 297 | 382 | 52.4% | 27.5% | 77.7% |

**Results arrive at a steady pace, so the year-end push comes too late.** By June 30, 2025 only **39.8%** of patients had a result; December added 66 results, the fewest of any month.

| Month | 2024 cumulative | 2025 cumulative |
|---|---:|---:|
| Jan | 7.4% | 6.6% |
| Feb | 13.3% | 13.3% |
| Mar | 20.3% | 20.3% |
| Apr | 27.3% | 26.7% |
| May | 34.4% | 33.0% |
| Jun | 41.6% | 39.8% |
| Jul | 47.8% | 45.9% |
| Aug | 55.3% | 53.1% |
| Sep | 62.0% | 59.7% |
| Oct | 68.2% | 66.9% |
| Nov | 74.3% | 73.8% |
| Dec | 79.8% | 78.6% |

**Gap to an illustrative 85% goal (2025):** **89** more tested patients would bring the network from 78.6% to 85%, fewer than the **261** untested patients who were already seen. Testing all of them would have reached **97.4%**.

| Clinic | Patients | Tested | Rate | Extra tests for 85% | Untested but seen | Rate if all seen were tested |
|---|---:|---:|---:|---:|---:|---:|
| All clinics | 1,388 | 1,091 | 78.6% | 89 | 261 | 97.4% |
| C01 | 331 | 260 | 78.5% | 22 | 61 | 97.0% |
| C02 | 218 | 180 | 82.6% | 6 | 32 | 97.2% |
| C03 | 169 | 127 | 75.1% | 17 | 40 | 98.8% |
| C04 | 240 | 188 | 78.3% | 16 | 46 | 97.5% |
| C05 | 279 | 214 | 76.7% | 24 | 56 | 96.8% |
| C06 | 151 | 122 | 80.8% | 7 | 26 | 98.0% |

(Caveats: the data is synthetic. The generator gives every patient with diabetes the same 78% chance of a test each year, independent of clinic, age, payer or visits, and spreads test dates evenly over the year. So the clinic and segment differences here are mostly noise, and the overlap of untested patients with visits reflects how often everyone is seen. The method carries over: link the measure gap to visits before planning outreach, and check intervals before naming a lagging clinic.)

## Takeaway for a quality or population-health manager

1. **Close the gap at the visit, not by outreach alone.** 261 of the 297 untested patients in 2025 (87.9%) were seen that year, 194 of them at a chronic follow-up. A pre-visit care-gap flag and a standing lab order for A1C would have caught them; 89 of them would have been enough to reach 85%.
2. **Start with C03 Cedar Hollow and the 65–74 group.** C03 dropped 6.0 points to 75.1%, and 65–74 year-olds are the largest untested group (98 patients). Review C03's 2025 workflow for the 40 patients it saw but did not test.
3. **Report a testing gap as a testing gap.** 77.7% of the HEDIS-style poor-control group has no result at all, so a missing test moves that measure more than any change in treatment. Track the monitoring rate monthly (only 39.8% by June 30) and work the list from mid-year, not in December.
