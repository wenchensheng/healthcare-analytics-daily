# Day 030 — Year-in-review executive brief: eight KPIs, one chart pack, three recommended actions

**Date:** 2026-12-22 (America/New_York) · **Skills:** SQL (eight KPI definitions rebuilt from earlier days in one CTE chain, conditional `SUM` year pivots, `UNION ALL` scorecard rows, self-join 30-day readmission window with `julianday`/`date()` censoring, `CASE` shift bands from `strftime`, `CASE` direction rules, joins to clinic and payer dimensions, missed-opportunity join from quality events to completed visits), executive scorecard design, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Eight-KPI scorecard dumbbells, change in percentage points, clinic no-show rates, and late or missed doses by shift, 2024 vs 2025](chart.png)

## Business question

At the end of the year, leaders want one page that says what got better, what got worse, and what to do next. **Across the eight operating and quality KPIs tracked in this series, how did synthetic Amber Ridge Health change from 2024 to 2025, where did the changes come from, and which three actions should leadership take into 2026?**

**Definitions.** Each KPI reuses the definition from its earlier day:

| # | KPI | Definition | Earlier day | Better |
|---:|---|---|---|---|
| 1 | No-show rate | no-shows ÷ (completed + no-show) appointments | Day 001 | lower |
| 2 | Virtual share of completed visits | video + audio completed visits ÷ completed visits | Day 019 | context |
| 3 | Claim denial rate | denied ÷ (paid + denied) claims, by service year | Day 006 | lower |
| 4 | 30-day readmission rate | index stays with any admission within 30 days of discharge ÷ index stays with a full 30-day window | Day 008 | lower |
| 5 | ED left without being seen | LWBS visits ÷ ED visits | Day 010 | lower |
| 6 | Late or missed medication doses | late + missed ÷ scheduled doses | Day 013 | lower |
| 7 | Diabetes A1C monitoring | patients with diabetes with an A1C result in the year ÷ patients with diabetes | Day 023 | higher |
| 8 | Flu immunization by Dec 31 | immunized by Dec 31 of the season's first year ÷ eligible patients | Day 021 | higher |

**Rules.** Change = 2025 value − 2024 value in percentage points, from values rounded to one decimal. A change smaller than 0.5 points is **Flat**. Virtual share is a **Context** measure: more virtual care is not automatically better or worse. The 2025-26 flu season is only recorded through December, so both flu seasons are compared at Dec 31. This is not an official CMS specification.

## Approach

1. Use the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): `fact_appointment`, `fact_claim`, `fact_inpatient_stay`, `fact_ed_visit`, `fact_medication_admin`, `fact_quality_event`, `dim_clinic` and `dim_payer`. The tables are generic inventions, not Epic's schema.
2. In [`query.sql`](query.sql), compute the numerator and denominator of every KPI by year (`kpi_components`), then build the eight-row scorecard with values, change and direction (`kpi_scorecard`).
3. Add four supporting views that explain the moves: clinic no-show rate by year (`clinic_no_show`), late or missed doses by shift and year (`shift_late_missed`), denial rate by payer and year (`denial_by_payer`), and patients with diabetes who had no A1C but did have a completed visit that year (`a1c_missed_opportunities`).
4. In the notebook, rebuild all six results in pandas, confirm **pandas matches SQL** for each one, and draw the four-panel chart pack.

## Results

**Of the eight KPIs, 2 improved, 2 worsened and 3 were flat; 1 is a context measure.** Flu immunization by Dec 31 rose **20.2 points**, from **29.6%** to **49.8%**, the only large move. The no-show rate improved **1.1 points**, from **18.1%** to **17.0%**. Two measures slipped: the 30-day readmission rate rose from **13.5%** to **14.5%** (+1.0 pp) and diabetes A1C monitoring fell from **79.8%** to **78.6%** (−1.2 pp).

| # | KPI | Area | 2024 | 2025 | Change (pp) | Direction |
|---:|---|---|---:|---:|---:|---|
| 1 | No-show rate | Access | 4,068 / 22,524 = 18.1% | 3,830 / 22,566 = 17.0% | -1.1 | Improved |
| 2 | Virtual share of completed visits | Access | 5,153 / 18,456 = 27.9% | 5,949 / 18,736 = 31.8% | +3.9 | Context |
| 3 | Claim denial rate | Revenue cycle | 1,667 / 18,967 = 8.8% | 1,692 / 18,891 = 9.0% | +0.2 | Flat |
| 4 | 30-day readmission rate | Inpatient quality | 180 / 1,333 = 13.5% | 171 / 1,178 = 14.5% | +1.0 | Worsened |
| 5 | ED left without being seen | ED | 369 / 4,036 = 9.1% | 345 / 3,964 = 8.7% | -0.4 | Flat |
| 6 | Late or missed medication doses | Inpatient pharmacy | 1,595 / 10,522 = 15.2% | 1,533 / 9,888 = 15.5% | +0.3 | Flat |
| 7 | Diabetes A1C monitoring | Quality measure | 1,107 / 1,388 = 79.8% | 1,091 / 1,388 = 78.6% | -1.2 | Worsened |
| 8 | Flu immunization by Dec 31 | Quality measure | 2,367 / 8,000 = 29.6% | 3,980 / 8,000 = 49.8% | +20.2 | Improved |

**The no-show improvement reached five of six clinics, but C05 Brookfield is still far above the rest.** C04 Lakeside improved most (−2.2 pp), followed by C05 (−1.5 pp) and C03 Cedar Hollow (−1.3 pp). C06 Pine Ridge was unchanged at 15.9%. Even after its improvement, C05's 2025 no-show rate of **25.0%** is 9.1 points above the next-highest clinic (C06, 15.9%).

| Clinic | Geography | Eligible 2024 | No-show 2024 | Eligible 2025 | No-show 2025 | Change (pp) |
|---|---|---:|---:|---:|---:|---:|
| C05 Brookfield Medical Group | Urban | 3,703 | 26.5% | 3,801 | 25.0% | -1.5 |
| C06 Pine Ridge Clinic | Rural | 3,488 | 15.9% | 3,485 | 15.9% | 0.0 |
| C03 Cedar Hollow Clinic | Rural | 3,625 | 16.9% | 3,604 | 15.5% | -1.3 |
| C01 Maple Street Primary Care | Urban | 3,986 | 16.3% | 4,035 | 15.3% | -1.0 |
| C04 Lakeside Family Practice | Suburban | 3,889 | 17.4% | 3,882 | 15.2% | -2.2 |
| C02 Oakridge Family Medicine | Suburban | 3,833 | 15.5% | 3,759 | 14.9% | -0.7 |

**The flat pharmacy KPI hides a persistent night-shift problem.** Night-shift doses were late or missed **25.5%** of the time in 2025, against **10.3%** on the day shift and **11.0%** on the evening shift, about 2.5 times the day-shift rate. None of the three shifts moved by more than 1 point from 2024.

| Shift | Doses 2024 | Late or missed 2024 | Doses 2025 | Late or missed 2025 |
|---|---:|---:|---:|---:|
| Day | 3,558 | 10.4% | 3,303 | 10.3% |
| Evening | 3,553 | 10.0% | 3,365 | 11.0% |
| Night | 3,411 | 25.4% | 3,220 | 25.5% |

**Denials were flat overall, but two payers moved the wrong way.** Birch HMO has the highest denial rate (**15.5%** across both years) and rose from 15.0% to 16.0%. Self-pay rose from **12.5%** to **15.0%**. Medicare FFS stayed lowest (6.2% to 5.9%).

| Payer | Adjudicated claims | Denied | Denial rate | 2024 | 2025 |
|---|---:|---:|---:|---:|---:|
| Birch HMO | 5,989 | 930 | 15.5% | 15.0% | 16.0% |
| Self-pay | 1,781 | 244 | 13.7% | 12.5% | 15.0% |
| Medicaid | 6,092 | 619 | 10.2% | 10.1% | 10.2% |
| Summit PPO | 12,504 | 868 | 6.9% | 7.1% | 6.8% |
| Medicare FFS | 11,492 | 698 | 6.1% | 6.2% | 5.9% |

**Most missed A1C tests were missed during a visit.** In 2025, **297** of 1,388 patients with diabetes had no A1C result, and **261** of them (**87.9%**) had a completed visit that year. In 2024 the share was 88.6% (249 of 281).

| Year | Patients with diabetes | Not tested | Not tested but had a completed visit | Share |
|---:|---:|---:|---:|---:|
| 2024 | 1,388 | 281 | 249 | 88.6% |
| 2025 | 1,388 | 297 | 261 | 87.9% |

## Three recommended actions for 2026

1. **Close the A1C gap during visits that already happen.** 261 of the 297 patients with diabetes and no A1C in 2025 came to the clinic that year. A visit-level reminder or standing order for an overdue A1C targets patients the clinic already sees; testing 89 more patients would bring monitoring back above the 2024 level and past 85%.
2. **Treat readmissions as a discharge hand-off problem.** The 30-day readmission rate rose 1.0 point to 14.5%. Day 027 found that only 17.8% of discharged stays had a completed primary-care follow-up within 30 days, and 323 of 351 stays readmitted within 30 days had no completed follow-up before coming back. Booking the follow-up before discharge is the first place to look.
3. **Fix night-shift medication timing and keep pressure on C05 no-shows.** Night doses are late or missed about 2.5 times as often as day doses, and the gap did not narrow in two years. C05 Brookfield improved but is still at 25.0%, far above every other clinic. Pair these with a payer review of Birch HMO and self-pay denials, which both rose in 2025.

## Notes

- All data are synthetic (fictional Amber Ridge Health). No real patient, provider, clinic or employer data are used.
- Changes are descriptive year-over-year comparisons, not significance tests. Small moves under 0.5 points are labelled Flat.
- The notebook cross-check confirms **pandas matches SQL** for all six result tables.
