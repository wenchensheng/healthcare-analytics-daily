# Day 021 — Influenza immunization rate among eligible patients, two seasons

**Date:** 2026-12-15 (America/New_York) · **Skills:** SQL (measure numerator and denominator logic on `fact_quality_event`, same-point season comparison with date cut-offs built from the season label, a `VALUES` month list with `CROSS JOIN` for a cumulative curve by month of season, patient self-join across seasons for transition patterns, `CASE` age ordering, `RANK() OVER` by clinic, gap-to-target counts with `CAST` rounding up, data checks for duplicate patient-seasons), Wilson 95% intervals, pandas cross-check with `pivot`, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Cumulative flu immunization by month of season, rates by age band, and season-to-season immunization patterns](chart.png)

## Business question

Flu vaccination is a core preventive-care quality measure. **What share of eligible patients were immunized in each of the last two flu seasons, which groups are behind, and how many patients get the shot season after season?**

**Definitions (CMS-style logic, not an official CMS specification):** **Denominator** = patients evaluated for `influenza_immunization` in the season (`is_denominator` = 1); here that is every patient. **Numerator** = those with `is_numerator` = 1. **Rate** = numerator ÷ denominator. For immunized patients, `as_of_date` is the immunization date; for patients not immunized it is the season's evaluation end date (2025-03-31 and 2025-12-31).

## Approach

1. Use `fact_quality_event` with `dim_patient`, `dim_clinic` and `dim_payer` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check for duplicate patient-seasons, denominator flags and patient links, and look at the date range of each season.
2. Compute the rate by season, then by age band, home clinic, payer and rurality.
3. Notice that the seasons are not the same length, and compare them at the same point (September 1 to December 31) with a cumulative curve by month of season.
4. Pair each patient across the two seasons to see who was immunized both seasons, one season, or neither.
5. Count the extra immunizations needed to reach 60%. In the notebook, add Wilson 95% intervals, rebuild the rates and transitions in pandas (they match the SQL) and draw the chart.

## Results

The data is clean: **16,000** flu rows, **8,000** per season, **0** duplicate patient-seasons, **0** rows outside the denominator and **0** rows without a patient. One catch: 2024-25 immunizations run from 2024-09-01 to 2025-03-30, but 2025-26 stops at 2025-12-30. **The 2025-26 season is only recorded through December.**

**On the full record, the rate barely moved: 49.5% in 2024-25 and 49.8% in 2025-26.**

| Season | Denominator | Immunized | Not immunized | Rate |
|---|---:|---:|---:|---:|
| 2024-25 | 8,000 | 3,961 | 4,039 | 49.5% |
| 2025-26 (through Dec) | 8,000 | 3,980 | 4,020 | 49.8% |

**At the same point in the season, 2025-26 is far ahead.** By December 31, 2024-25 had reached only **29.6%**, while 2025-26 had already reached **49.8%**.

| Season | Denominator | Immunized by Dec 31 | Immunized, full record | Rate by Dec 31 | Rate, full record |
|---|---:|---:|---:|---:|---:|
| 2024-25 | 8,000 | 2,367 | 3,961 | 29.6% | 49.5% |
| 2025-26 | 8,000 | 3,980 | 3,980 | 49.8% | 49.8% |

| Month of season | 2024-25 in month | 2024-25 cumulative | 2025-26 in month | 2025-26 cumulative |
|---|---:|---:|---:|---:|
| Sep | 555 | 6.9% | 1,020 | 12.8% |
| Oct | 622 | 14.7% | 1,037 | 25.7% |
| Nov | 583 | 22.0% | 936 | 37.4% |
| Dec | 607 | 29.6% | 987 | 49.8% |
| Jan | 563 | 36.6% | — | — |
| Feb | 509 | 43.0% | — | — |
| Mar | 522 | 49.5% | — | — |

**Age is the big divide.** Patients 65 and older are above 68% in both seasons; adults aged 18–34 are around 30%.

| Age band | Denominator | 2024-25 immunized | 2024-25 rate | Wilson 95% | 2025-26 immunized | 2025-26 rate | Wilson 95% |
|---|---:|---:|---:|---|---:|---:|---|
| 0–17 | 974 | 462 | 47.4% | 44.3%–50.6% | 472 | 48.5% | 45.3%–51.6% |
| 18–34 | 1,230 | 351 | 28.5% | 26.1%–31.1% | 372 | 30.2% | 27.7%–32.9% |
| 35–49 | 1,562 | 561 | 35.9% | 33.6%–38.3% | 543 | 34.8% | 32.4%–37.2% |
| 50–64 | 1,763 | 861 | 48.8% | 46.5%–51.2% | 850 | 48.2% | 45.9%–50.5% |
| 65–74 | 1,507 | 1,035 | 68.7% | 66.3%–71.0% | 1,039 | 68.9% | 66.6%–71.2% |
| 75+ | 964 | 691 | 71.7% | 68.8%–74.4% | 704 | 73.0% | 70.1%–75.7% |

**Clinics, payers and rurality are close together.** In 2025-26, home clinics ranged from 47.4% (C05 Brookfield) to 51.4% (C04 Lakeside); payers from 46.7% (Self-pay) to 51.7% (Medicare FFS); rural patients 50.0% vs 49.7% for urban and suburban patients.

| Home clinic | Geography | Patients | 2024-25 rate | 2025-26 rate | Rank (2025-26) |
|---|---|---:|---:|---:|---:|
| C04 Lakeside Family Practice | Suburban | 1,431 | 49.5% | 51.4% | 1 |
| C01 Maple Street Primary Care | Urban | 1,798 | 50.1% | 51.3% | 2 |
| C06 Pine Ridge Clinic | Rural | 780 | 49.4% | 50.9% | 3 |
| C02 Oakridge Family Medicine | Suburban | 1,445 | 50.3% | 49.1% | 4 |
| C03 Cedar Hollow Clinic | Rural | 974 | 47.3% | 48.4% | 5 |
| C05 Brookfield Medical Group | Urban | 1,572 | 49.5% | 47.4% | 6 |

**Only about half of immunized patients come back for the shot the next season.** Of the 3,961 patients immunized in 2024-25, **2,140** (**54.0%**) were immunized again in 2025-26. **2,199** patients (27.5%) were immunized in neither season.

| Pattern across seasons | Patients | Share |
|---|---:|---:|
| Both seasons | 2,140 | 26.8% |
| Only 2024-25 | 1,821 | 22.8% |
| Only 2025-26 | 1,840 | 23.0% |
| Neither season | 2,199 | 27.5% |

Repeat immunization follows age: **72.6%** of immunized patients aged 75+ got the shot again, against **28.8%** of those aged 18–34. **49.4%** of 18–34 year-olds were immunized in neither season.

| Age band | Patients | Immunized 2024-25 | Immunized both | Repeat rate | Neither season | Neither share |
|---|---:|---:|---:|---:|---:|---:|
| 0–17 | 974 | 462 | 238 | 51.5% | 278 | 28.5% |
| 18–34 | 1,230 | 351 | 101 | 28.8% | 608 | 49.4% |
| 35–49 | 1,562 | 561 | 180 | 32.1% | 638 | 40.8% |
| 50–64 | 1,763 | 861 | 417 | 48.4% | 469 | 26.6% |
| 65–74 | 1,507 | 1,035 | 702 | 67.8% | 135 | 9.0% |
| 75+ | 964 | 691 | 502 | 72.6% | 71 | 7.4% |

**Gap to 60% in 2025-26:** **820** more immunizations would bring the network to 60%. Adults 18–49 account for most of it: 366 in the 18–34 band and 395 in the 35–49 band.

(Caveats: the data is synthetic. The generator draws each season independently with age-based probabilities, which is why repeat rates track age, and it spreads the 2025-26 immunizations over September–December only. So the early lead of 2025-26 at December 31 comes from the shorter recording window, not from a real change in outreach. The lesson that carries over: compare seasons at the same point, and check the recording window before calling a trend.)

## Takeaway for a quality or population-health manager

1. **Check the season window before reporting a trend.** The headline rates (49.5% and 49.8%) look flat, but 2025-26 covers only September to December. Report the as-of date with every in-season rate.
2. **Focus outreach on adults 18–49.** They are at 30.2% and 34.8%, and they make up 761 of the 820 immunizations needed to reach 60%. About half of 18–34 year-olds missed both seasons.
3. **Plan for drop-off, not just uptake.** Only 54.0% of patients immunized in 2024-25 were immunized again in 2025-26, so last season's list is not a safe list for this season. Recall both last season's immunized patients and the 2,199 who missed both seasons.
