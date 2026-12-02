# Day 008 — 30-day all-cause readmission rate by principal condition

**Date:** 2026-12-02 (America/New_York) · **Skills:** SQL (patient self-join on a date window with `julianday` / `date()`, `ROW_NUMBER` for the first readmission, `LAG` overlap check, `RANK`, running share with `SUM() OVER (ORDER BY ...)`), pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![30-day readmission rate by principal condition with 95% intervals, and days from discharge to first readmission](chart.png)

## Business question

The earlier days looked at clinic access and the revenue cycle. This day moves to the hospital. **Which inpatient conditions send patients back within 30 days, and how far above the hospital's overall rate are they?** Thirty-day readmissions are a standard quality and cost measure, and a care-transitions manager has a limited number of follow-up calls, early clinic slots, and home visits to hand out. The answer says which discharges should get them first.

**Definition:** index stay = an inpatient stay discharged alive and not transferred out, with a discharge date on or before 2025-12-01, so the full 30-day window is inside the data (which ends 2025-12-31). A stay is **readmitted** when the same patient has another admission, for any cause, 0–30 days after the index discharge date. Readmissions are computed from the stay dates; there is no pre-built readmission flag. Rate = readmitted index stays ÷ index stays, grouped by the index stay's principal condition. (This is a simple all-cause definition, not the official CMS measure, which also risk-adjusts and excludes planned readmissions.)

## Approach

1. Use `fact_inpatient_stay` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional).
2. Check the stay table first: unique stay IDs, discharge after admission, length of stay matching the dates, and overlapping stays for the same patient (found with `LAG` over each patient's stays).
3. In [`query.sql`](query.sql), self-join each index stay to the same patient's later admissions inside a 0–30 day window, keep the first one with `ROW_NUMBER`, and summarize by principal condition, discharge disposition, and days to readmission. Compare the date-based result with simply counting the generator's `is_index_stay = 0` rows.
4. Recompute every condition's rate from raw stays with a pandas self-merge in the notebook as a cross-check, add 95% Wilson intervals, and chart the rates and the timing.

## Results

The data check is clean: **2,806** stays for **2,014** patients, admissions from 2024-01-01 to 2025-12-31, no duplicate stay IDs, no discharge before admission, and length of stay matches the dates on every row. **6** stays overlap the same patient's previous stay; they are not counted as readmissions. After removing 72 deaths, 131 transfers out, and 92 discharges after 2025-12-01 (incomplete follow-up), **2,511** index stays remain.

**14.0% of index stays were readmitted within 30 days: 351 of 2,511.** The average first return comes **16.8** days after discharge; **17.4%** of readmissions happen in the first week and **40.7%** within two weeks.

| Principal condition | Index stays | Readmitted | Rate | vs all conditions | Share of all readmissions | Same condition on return |
|---|---:|---:|---:|---:|---:|---:|
| Heart failure | 449 | 95 | 21.2% | +7.2 pp | 27.1% | 68.4% |
| COPD | 325 | 61 | 18.8% | +4.8 pp | 17.4% | 55.7% |
| Sepsis | 199 | 32 | 16.1% | +2.1 pp | 9.1% | 56.3% |
| Pneumonia | 294 | 41 | 13.9% | +0.0 pp | 11.7% | 70.7% |
| Other medical | 663 | 84 | 12.7% | -1.3 pp | 23.9% | 72.6% |
| Other surgical | 360 | 28 | 7.8% | -6.2 pp | 8.0% | 60.7% |
| Joint replacement | 221 | 10 | 4.5% | -9.5 pp | 2.8% | 40.0% |

**Heart failure leads at 21.2%, 7.2 points above the hospital.** Heart failure and COPD are **30.8%** of index stays but **44.4%** of readmissions, and their 95% intervals sit entirely above the all-condition rate (see the notebook). Most returns are for the same problem: 68.4% of heart-failure readmissions come back as heart failure. Sepsis, pneumonia, and other medical stays are close to the average once the uncertainty is shown. Planned surgery is the low end: joint replacement at **4.5%** and other surgical at **7.8%**.

**Where patients go at discharge barely matters here.** Home 14.3%, home with services 13.6%, skilled nursing 12.9%. In this data the condition, not the discharge setting, separates high-risk from low-risk stays.

| Days from discharge to first readmission | Readmitted stays | Share | Cumulative |
|---|---:|---:|---:|
| 0-7 | 61 | 17.4% | 17.4% |
| 8-14 | 82 | 23.4% | 40.7% |
| 15-21 | 92 | 26.2% | 67.0% |
| 22-30 | 116 | 33.0% | 100.0% |

**Why compute from dates instead of a flag.** The generator marks 306 rows with `is_index_stay = 0`. The date logic finds **351** readmission stays: 299 of them carry that marker, **52** do not (separate stays for the same patient that happen to fall within 30 days), and **7** marked rows are excluded because their index stay was discharged after 2025-12-01. Counting the marker alone would have missed about one readmission in seven.

(A caveat of the synthetic data: the generator sets readmission odds by condition and adds no extra risk for discharge setting, so the flat disposition result is partly built in. The method carries over to real data; the specific gaps should not be read as clinical findings.)

## Takeaway for a care-transitions manager

1. **Put heart failure and COPD discharges first.** They are under a third of stays but 44.4% of 30-day returns. A follow-up call within two days and a clinic visit within seven for every heart-failure and COPD discharge targets the highest-yield group.
2. **Don't stop at the first week.** Only 17.4% of returns happen in days 0–7; 33.0% come in days 22–30. A second check-in around day 14–21 (medication refills, weight and symptom review) covers the late returns a single call misses.
3. **Track it monthly from the dates, by condition.** Build the report from admission and discharge dates as done here, with a 30-day lag before a month is final, so unplanned returns are counted and incomplete follow-up does not drag the rate down.
