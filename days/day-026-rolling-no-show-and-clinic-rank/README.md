# Day 026 — Window-function drill: 3-month running no-show average and monthly clinic rank

**Date:** 2026-12-20 (America/New_York) · **Skills:** SQL window functions (`SUM(...) OVER (PARTITION BY ... ORDER BY ... ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)`, `AVG(...) OVER (...)`, `RANK()`, `ROW_NUMBER()`, `LAG()`), volatility & rank-churn diagnostics, pandas cross-check, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![3-month weighted running no-show rate, monthly clinic rank bump chart, volatility reduction dumbbell, and outlier-gap vs peer-spread comparison](chart.png)

## Business question

Clinic operations teams often publish a monthly no-show leaderboard ranking every site from #1 (worst) to #6 (best). When a peer clinic jumps from #5 to #2 in a single month, managers spend huddle time chasing a swing that may just be small-sample noise. **How does a 3-month weighted running average change the picture compared with raw monthly rates, which clinic truly stays at the top of the leaderboard, and how much of the remaining rank movement is just monthly noise?**

**Definitions:**
- **Eligible visits** = completed + no-show appointments (`n = 45,090` across 24 months, Jan 2024–Dec 2025; 4,448 cancellations excluded).
- **Monthly no-show rate** = `no_shows ÷ eligible_visits` (overall network rate = **17.52%**, 7,898 no-shows).
- **3-month weighted running average** = `SUM(no_shows) OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) ÷ SUM(eligible_visits) OVER (...)` within each clinic (months 1 and 2 use 1- and 2-month partial windows; months 3–24 use full 3-month windows).
- **Monthly clinic rank** = `RANK() OVER (PARTITION BY year_month ORDER BY no_show_rate DESC)`, where **#1 = worst (highest) no-show rate** and **#6 = best (lowest)**.

## Approach

1. Query `fact_appointment` and `dim_clinic` in [`shared/clinic.db`](../../shared/clinic.db) (synthetic Amber Ridge Health — fictional, not Epic's schema).
2. In [`query.sql`](query.sql), compute five outputs using SQL window functions:
   - `clinic_monthly_rolling` (144 rows): monthly rate, weighted and unweighted 3-month running averages, month-over-month delta (`LAG`), monthly and 3-month ranks (`RANK`), rank-change flags (`LAG`), and gap vs the network 3-month rolling rate.
   - `clinic_summary` (6 rows): overall rate, 2024 vs 2025 change, monthly and 3-month min/max and sample SD, SD reduction %, months at #1/#2/#6, average rank, and rank changes.
   - `monthly_spread` (24 rows): monthly network rate and 3-month rolling rate, plus the #1–#2 outlier gap and #2–#6 peer spread on both raw and 3-month rolling views.
   - `rank_frequency` (36 rows): full 6×6 clinic-by-rank frequency matrix for monthly and 3-month rolling ranks.
   - `smoothing_comparison` (2 rows): side-by-side summary of raw monthly vs 3-month weighted rolling stability.
3. Re-derive all five tables in pure pandas inside [`analysis.ipynb`](analysis.ipynb), confirm `pandas matches SQL` across every row and column, and generate `chart.png`.

## Results

**C05 Brookfield Medical Group ranks #1 worst in all 24 of 24 months — on both raw monthly rates and 3-month running averages.** Across the two-year window, C05's overall no-show rate is **25.72%** (1,930 of 7,504 eligible visits), never dipping below **20.93%** in any single month or **23.05%** on a 3-month running basis, with **0 rank changes**.

**The other five clinics (C01, C02, C03, C04, C06) are statistically indistinguishable in monthly rankings.** Their 24-month overall rates sit in a narrow **1.13 percentage-point band** (from **15.20%** at C02 to **16.33%** at C04), yet on raw monthly rates they swap ranks **105 times in 115 month-to-month transitions (91.3%)**. Every single peer finishes both #2 and #6 at least twice.

| Metric view | C05 months at #1 | Peer rank changes | Peer transitions | Peer rank-change % | Avg #1–#2 gap | Min #1–#2 gap | Avg #2–#6 peer spread | Avg clinic SD |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Monthly raw | 24 / 24 | 105 | 115 | 91.3% | 7.45 pp | 1.88 pp | 4.86 pp | 2.26 pp |
| 3-month weighted rolling | 24 / 24 | 84 | 115 | 73.0% | 8.60 pp | 6.22 pp | 2.67 pp | 1.44 pp |

**3-month weighted smoothing cuts clinic volatility by 29.2%–43.1% and sharpens the signal-to-noise gap.** Average clinic-level month-to-month SD drops **36.3%** (from **2.26 pp** raw to **1.44 pp** smoothed). The average separation between #1 (C05) and the worst peer (#2) widens from **7.45 pp** (tightest month **1.88 pp** in Mar 2025) to **8.60 pp** (tightest month **6.22 pp** in Jul 2024), while the average spread across all five peers (#2 to #6) shrinks by **45.1%** (from **4.86 pp** to **2.67 pp**). Even after smoothing, peer rank churn remains **73.0%** (84 of 115 transitions) — confirming that ranking #2 through #6 is mostly noise.

| Clinic | Geography | Eligible visits | No-shows | Overall rate | 2024 rate | 2025 rate | YoY delta | Monthly min–max | Monthly SD | 3M rolling min–max | 3M rolling SD | SD cut | Months #1 (mo / 3M) | Avg rank (mo / 3M) | Rank changes (mo / 3M) |
|---|---|---:|---:|---:|---:|---:|---:|---|---:|---|---:|---:|---:|---:|---:|
| C05 Brookfield Medical Group | Urban | 7,504 | 1,930 | 25.72% | 26.47% | 24.99% | -1.48 pp | 20.93%–30.19% | 2.41 pp | 23.05%–29.07% | 1.64 pp | 31.9% | 24 / 24 | 1.00 / 1.00 | 0 / 0 |
| C04 Lakeside Family Practice | Suburban | 7,771 | 1,269 | 16.33% | 17.43% | 15.22% | -2.21 pp | 11.49%–20.24% | 2.45 pp | 13.84%–18.98% | 1.39 pp | 43.1% | 0 / 0 | 3.71 / 3.83 | 20 / 20 |
| C03 Cedar Hollow Clinic | Rural | 7,229 | 1,172 | 16.21% | 16.88% | 15.54% | -1.34 pp | 12.25%–19.88% | 2.17 pp | 13.38%–18.50% | 1.27 pp | 41.3% | 0 / 0 | 3.83 / 3.33 | 22 / 14 |
| C06 Pine Ridge Clinic | Rural | 6,973 | 1,108 | 15.89% | 15.88% | 15.90% | +0.02 pp | 11.25%–18.88% | 1.78 pp | 14.07%–17.65% | 1.02 pp | 42.7% | 0 / 0 | 3.92 / 4.08 | 22 / 18 |
| C01 Maple Street Primary Care | Urban | 8,021 | 1,265 | 15.77% | 16.28% | 15.27% | -1.01 pp | 10.45%–21.78% | 2.55 pp | 12.60%–18.89% | 1.75 pp | 31.5% | 0 / 0 | 3.96 / 4.08 | 22 / 15 |
| C02 Oakridge Family Medicine | Suburban | 7,592 | 1,154 | 15.20% | 15.52% | 14.87% | -0.65 pp | 11.27%–19.03% | 2.20 pp | 12.05%–18.16% | 1.56 pp | 29.2% | 0 / 0 | 4.58 / 4.67 | 19 / 17 |

**Monthly rank distribution (all 24 months, #1 = worst):**

| Clinic | #1 (worst) | #2 | #3 | #4 | #5 | #6 (best) |
|---|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | 0 | 5 | 4 | 7 | 3 | 5 |
| C02 Oakridge Family Medicine | 0 | 2 | 4 | 5 | 4 | 9 |
| C03 Cedar Hollow Clinic | 0 | 6 | 4 | 4 | 8 | 2 |
| C04 Lakeside Family Practice | 0 | 8 | 4 | 3 | 5 | 4 |
| C05 Brookfield Medical Group | 24 | 0 | 0 | 0 | 0 | 0 |
| C06 Pine Ridge Clinic | 0 | 3 | 8 | 5 | 4 | 4 |

**Method check (weighted vs unweighted 3-month average) and year-over-year trend:**
- Comparing the volume-weighted 3-month rolling rate (`SUM(no_shows) / SUM(eligible_visits)`) against the unweighted mean of the three monthly rates (`AVG(no_show_pct)`) shows a maximum absolute difference of just **0.32 pp** across all 144 clinic-months, because monthly volumes stay fairly even (~240–380 visits/clinic-month). Weighted ratios remain the right default for rate KPIs whenever volume can dip in holiday or summer months.
- Network-wide no-shows improved **1.09 pp** year-over-year, from **18.06%** (4,068 / 22,524) in 2024 to **16.97%** (3,830 / 22,566) in 2025. Five of six clinics improved (led by C04 at **-2.21 pp** and C05 at **-1.48 pp**); only C06 was flat (**+0.02 pp**).

## Takeaway for a clinic or health-system manager

1. **Retire the 1-to-6 monthly clinic leaderboard.** Ranking the five peer clinics #2–#6 produces a rank change in 9 out of 10 months despite a 1.13 pp overall spread. Replace rank tables with a **3-month weighted running average** against a network control band so managers stop reacting to single-month swings.
2. **Focus operational intervention on C05 Brookfield.** C05 is not a noisy spike — it sits at least **6.22 pp** above every other site on a 3-month rolling basis in every single month of the two-year series. Even after improving -1.48 pp from 2024 to 2025, closing half of C05's ~9.5 pp gap to its peers would prevent roughly **170–180 no-shows per year** at that clinic alone.
