# Day 035 — Chronic-condition multimorbidity burden and care use

**Date:** 2026-12-28 (America/New_York) · **Skills:** SQL (grouped joins in CTEs, conditional `SUM`, window shares with `SUM() OVER`, `CASE` labels, data checks), age standardization, Wilson confidence intervals, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Outpatient visits and inpatient admission rate by chronic-condition count](chart.png)

## Business question

Do patients with more chronic conditions use more outpatient care, and are they more likely to be admitted to hospital? If multimorbid patients show up mostly as hospital stays rather than clinic visits, a panel built around visit volume will understate their burden.

**Definitions.** Chronic-condition count = how many of four flags on `dim_patient` equal 1: diabetes, hypertension, heart failure, COPD (range 0–3). Outpatient utilization = completed visits per patient over 2024–2025. Inpatient admission rate = share of patients with at least one inpatient stay in 2024–2025. Multimorbidity here means 2 or more of the four conditions.

## Approach

1. Tables: `dim_patient` (8,000 synthetic patients), `fact_appointment` (49,538 scheduled visits), `fact_inpatient_stay` (2,806 stays).
2. Data check first: every appointment and stay matches a patient, all four condition flags are 0/1, and the highest count is 3. 29 patients have no appointment at all; they stay in the denominator with zero visits.
3. Build one row per patient (condition count, completed visits, no-shows, cancellations, stays, bed days) with grouped joins, then summarize by condition count.
4. Because condition counts rise with age, check the admission gradient within age bands and with rates directly standardized to the age mix of all patients (notebook).
5. Split each count into its condition combinations, since a count treats every condition alike.
6. Add 95% Wilson intervals to the admission rates, and recompute the main table in pandas from the raw rows.

## Results

### By chronic-condition count

| Conditions | Patients | Share of patients | Completed visits per patient | No-show rate | Patients admitted | Admission rate (95% CI) | Stays per 100 patients | Share of stays | Bed days per 100 patients | 2+ stays |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 0 | 4,563 | 57.0% | 4.64 | 17.2% | 919 | 20.1% (19.0–21.3) | 25.9 | 42.2% | 100.6 | 4.7% |
| 1 | 2,715 | 33.9% | 4.66 | 17.9% | 782 | 28.8% (27.1–30.5) | 41.1 | 39.8% | 161.5 | 8.7% |
| 2 | 671 | 8.4% | 4.68 | 17.7% | 278 | 41.4% (37.8–45.2) | 64.1 | 15.3% | 254.1 | 15.2% |
| 3 | 51 | 0.6% | 4.51 | 17.6% | 35 | 68.6% (55.0–79.7) | 149.0 | 2.7% | 576.5 | 41.2% |

Outpatient use barely moves: completed visits per patient stay between 4.51 and 4.68, and the no-show rate between 17.2% and 17.9%. Hospital use rises at every step. The admission rate goes from **20.1%** with no counted condition to **68.6%** with three, and stays per 100 patients go from 25.9 to 149.0.

Patients with **2 or more** conditions are **722** people, **9.0%** of patients. They account for 9.1% of completed visits but **18.0%** of inpatient stays (506 of 2,806) and 18.2% of bed days. Their admission rate is **43.4%**, against **23.4%** for patients with 0–1 conditions.

### Age

Within each age band from 18–34 upward, the admission rate still rises with the condition count. For example, among patients aged 65–74 it goes from 34.5% (0 conditions) to 39.7%, 46.6%, and 63.6% (3 conditions); among patients aged 75+ it goes from 38.1% to 78.3%. After standardizing to the overall age mix, the admission rates are 22.8%, 27.3%, 42.5%, and 61.3% for 0, 1, 2, and 3 conditions, while completed visits per patient stay between 4.57 and 4.72. Age explains part of the crude gap but not the gradient.

### Which conditions

| Conditions | Patients | Completed visits per patient | Admission rate |
|---|---:|---:|---:|
| None | 4,563 | 4.64 | 20.1% |
| Hypertension only | 1,711 | 4.63 | 24.1% |
| Diabetes only | 810 | 4.68 | 32.1% |
| COPD only | 139 | 4.65 | 50.4% |
| Heart failure only | 55 | 5.09 | 70.9% |
| Diabetes + hypertension | 467 | 4.69 | 33.6% |
| Hypertension + COPD | 82 | 4.77 | 52.4% |
| Hypertension + heart failure | 52 | 4.56 | 69.2% |

Among patients with one condition, admission ranges from 24.1% (hypertension only) to 70.9% (heart failure only). A patient with heart failure alone is admitted more often than the average patient with two conditions (41.4%). The count is a useful summary, but which conditions are present matters at least as much.

## Takeaway for a clinic or health-system manager

1. **Do not size chronic-care workload from visit counts.** Patients with 2+ conditions complete about the same number of visits per patient (4.67) as everyone else (4.65), yet 43.4% of them had a hospital stay. Use the condition list, not visit volume, to find patients who need care management.
2. **Target the 722 patients with 2+ conditions, and within them the heart failure and COPD patients.** They are 9.0% of the panel but 18.0% of stays. Heart failure alone carries a 70.9% admission rate, so a condition-specific flag beats a plain count for outreach.
3. **Watch repeat stays.** The share of patients with 2+ stays rises from 4.7% (0 conditions) to 41.2% (3 conditions), which makes this group a natural focus for discharge follow-up.

## Limits

- The data are synthetic. Only four conditions are flagged, so the count is not a full comorbidity index, and no patient has all four.
- The 3-condition group has only 51 patients, so its 68.6% admission rate has a wide interval (55.0–79.7%).
- "Admitted" means at least one stay recorded in this synthetic hospital table during 2024–2025; stays elsewhere are not visible.
- The condition flags are a snapshot, so a condition diagnosed during the window is not timed against the stay.
- Associations only: nothing here shows that the conditions caused the admissions.
