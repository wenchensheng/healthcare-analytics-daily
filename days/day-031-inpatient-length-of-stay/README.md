# Day 031 — Inpatient length of stay by principal condition and discharge disposition, with long-stay outliers

**Date:** 2026-12-24 (America/New_York) · **Skills:** SQL (window functions `ROW_NUMBER()` and `COUNT() OVER` for median and nearest-rank 90th percentile, chained CTEs, condition-mix expected values, conditional `SUM` year splits, data checks), length-of-stay outlier rules, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Length of stay distribution by condition, share of stays flagged by two long-stay rules, and actual versus expected length of stay by discharge disposition](chart.png)

## Business question

Utilization review teams cannot look at every admission. **How long do stays run for each principal condition and discharge disposition, and which stays are unusually long for their condition?**

## Approach

1. Use `fact_inpatient_stay` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional).
2. Check the data: missing values, and whether `los_days` equals discharge date minus admission date.
3. In [`query.sql`](query.sql), compute mean, median and 90th percentile (P90) length of stay (LOS) for each principal condition.
4. Flag a **long stay** when LOS is strictly above the P90 of its own condition, and compare that with a one-size rule of 7 days or more.
5. Compare each discharge disposition with the LOS expected from its mix of conditions, then check 2024 against 2025.
6. In the notebook, rebuild the main figures in pandas, confirm **pandas matches SQL**, and draw the chart.

## Results

The data check is clean: **2,806** stays for 2,014 patients, 0 missing values, 0 LOS/date mismatches, **10,976** bed days, mean LOS **3.91** days (range 1–9).

| Principal condition | Stays | Bed days | Share of bed days | Mean LOS | Median | P90 | Max |
|---|---:|---:|---:|---:|---:|---:|---:|
| Sepsis | 225 | 1,266 | 11.5% | 5.63 | 6 | 7 | 9 |
| Heart failure | 500 | 2,197 | 20.0% | 4.39 | 4 | 6 | 8 |
| Other surgical | 417 | 1,684 | 15.3% | 4.04 | 4 | 6 | 8 |
| COPD | 359 | 1,365 | 12.4% | 3.80 | 4 | 6 | 9 |
| Pneumonia | 329 | 1,238 | 11.3% | 3.76 | 4 | 6 | 8 |
| Other medical | 729 | 2,421 | 22.1% | 3.32 | 3 | 5 | 7 |
| Joint replacement | 247 | 805 | 7.3% | 3.26 | 3 | 5 | 8 |

Sepsis has the longest stays (mean 5.63 days), and sepsis plus heart failure hold **31.6%** of bed days.

### Long stays

The condition rule flags **143** stays (5.1%). They use 992 bed days (9.0% of the total), but only **172** of those days are beyond the P90 line.

| Principal condition | P90 | Long stays | Long-stay rate | Days above P90 | Stays of 7+ days | Flat-rule rate |
|---|---:|---:|---:|---:|---:|---:|
| Sepsis | 7 | 20 | 8.9% | 26 | 65 | 28.9% |
| Heart failure | 6 | 30 | 6.0% | 35 | 30 | 6.0% |
| Other surgical | 6 | 18 | 4.3% | 19 | 18 | 4.3% |
| COPD | 6 | 10 | 2.8% | 13 | 10 | 2.8% |
| Pneumonia | 6 | 7 | 2.1% | 8 | 7 | 2.1% |
| Other medical | 5 | 46 | 6.3% | 55 | 9 | 1.2% |
| Joint replacement | 5 | 12 | 4.9% | 16 | 2 | 0.8% |

A flat 7-day rule flags almost as many stays (**141**), but **65** of them are sepsis, compared with 20 under the condition rule. The two rules agree on 96 stays. 47 are caught only by the condition rule, and 45 only by the flat rule. For joint replacement the count goes from 2 to 12, and for other medical from 9 to 46.

Rates are below 10% because LOS is counted in whole days: many stays tie at the P90 value and are not flagged.

### Discharge disposition

| Disposition | Stays | Mean LOS | Expected for condition mix | Difference (days) | Long stays | Long-stay rate |
|---|---:|---:|---:|---:|---:|---:|
| Home | 1,744 | 3.94 | 3.92 | +0.02 | 94 | 5.4% |
| Home with services | 506 | 3.89 | 3.89 | +0.00 | 26 | 5.1% |
| Skilled nursing facility | 353 | 3.79 | 3.90 | -0.11 | 13 | 3.7% |
| Transfer | 131 | 3.92 | 3.87 | +0.05 | 10 | 7.6% |
| Died in hospital | 72 | 3.90 | 3.98 | -0.07 | 0 | 0.0% |

After allowing for condition mix, every disposition is within 0.11 days of expected. The transfer and died-in-hospital groups are small.

### Year check

| Principal condition | 2024 stays | 2024 mean LOS | 2025 stays | 2025 mean LOS |
|---|---:|---:|---:|---:|
| COPD | 205 | 3.79 | 154 | 3.82 |
| Heart failure | 244 | 4.32 | 256 | 4.46 |
| Joint replacement | 130 | 3.24 | 117 | 3.28 |
| Other medical | 375 | 3.24 | 354 | 3.40 |
| Other surgical | 207 | 4.00 | 210 | 4.07 |
| Pneumonia | 181 | 3.80 | 148 | 3.72 |
| Sepsis | 106 | 5.82 | 119 | 5.45 |

The full list of flagged stays is in [results/long_stay_worklist.csv](results/long_stay_worklist.csv).

## Takeaway for a hospital or health-system manager

1. **Judge long stays against the same condition.** A single 7-day cut-off points reviewers mostly at sepsis and misses unusual joint-replacement and general medical stays.
2. **Use the flagged list for case review, not as a savings target.** Only 172 bed days in two years sit above the P90 lines, so trimming outliers alone would free very little capacity.
3. **Look at typical stays for capacity.** Sepsis and heart failure hold 31.6% of bed days, so their usual care pathway is the better place to start a review.
4. **Do not expect a discharge-destination fix here.** In this data, disposition makes almost no difference to LOS.

## Limits

- The data are synthetic. The generator sets LOS by condition and assigns disposition independently of LOS, so the flat disposition result is expected and says nothing about real hospitals.
- LOS is in whole days with a narrow range (1–9); real LOS usually has a much longer tail.
- The P90 lines come from the same two years being reviewed, and there is no severity or age adjustment.
