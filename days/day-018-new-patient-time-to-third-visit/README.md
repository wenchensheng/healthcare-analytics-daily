# Day 018 — New-to-established: time from first completed visit to the third visit

**Date:** 2026-12-12 (America/New_York) · **Skills:** SQL (`LEAD(visit_date, 1)` / `LEAD(visit_date, 2)` for each patient's second and third visit, `LAG` gaps between consecutive visits, a named `WINDOW` clause, `ROW_NUMBER` to collapse same-day visits and pick the first visit, a six-month look-back with `MIN` to prove a patient is new, `julianday` / `date(…, '+365 days')` windows, `CASE` stage classes, medians and quartiles from `ROW_NUMBER`, a `VALUES` day grid with `CROSS JOIN` for cumulative curves, `UNION ALL` segment table, window shares with `SUM OVER`, `RANK`, data checks with `NOT EXISTS`), pandas cross-check with `groupby().shift()`, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Cumulative share of new patients with a second and third visit, established rate by timing of the second visit, and established rate by clinic of the first visit](chart.png)

## Business question

A new primary-care patient only becomes part of a clinic's panel once they keep coming back. A common working definition is three completed visits: by then the patient has a care plan, a regular provider and a habit of booking. **Of the new patients a network sees, what share reach a third visit within a year, how long does it take, and where do the others stall: after the first visit or after the second?**

**Definitions:** a **visit** is a day with at least one completed appointment at a primary-care clinic (two completed appointments on the same day count once). A **new patient** had their first completed visit between 2024-07-01 and 2024-12-31 and **no appointment of any status before it**; January–June 2024 is the six-month look-back that shows the patient is new. Ending intake on 2024-12-31 gives every new patient a full 365-day window inside the data, which ends 2025-12-31. `LEAD(visit_date, 1)` and `LEAD(visit_date, 2)` give each patient's second and third visit dates, and `LAG(visit_date)` the gap from the previous visit. **Established** = third visit within 365 days of the first. The **window no-show rate** is no-shows ÷ (completed + no-shows) among appointments after the first visit and inside the 365-day window, the series' usual no-show definition.

## Approach

1. Use `fact_appointment` with `dim_clinic`, `dim_patient` and `dim_payer` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): six primary-care clinics, visits 2024–2025. Check for duplicate IDs, orphan patients, visits dated before booking and out-of-window dates, and confirm the last follow-up window ends inside the data.
2. In [`query.sql`](query.sql), collapse completed appointments to one row per patient-day, number each patient's visits, and use `LEAD` to put the second and third visit dates on the first-visit row. Keep patients whose first visit falls in the intake window with nothing earlier.
3. Classify each new patient as established, two visits only, or one visit only within 365 days; compute medians, cumulative curves for the second and third visit, and the `LAG` gap for each step from visit 1→2 to 4→5.
4. Break the established rate down by how soon the second visit came, by the clinic of the first visit, and by first visit type, modality, rurality, age band, payer type and whether the first visit was at the patient's home clinic.
5. In the notebook, rebuild the cohort, visit dates and established flags from raw rows in pandas (they match the SQL), add Wilson 95% intervals for each clinic, and draw the chart.

## Results

The extract is clean: **49,538** appointments, all at the **6** primary-care clinics (**0** elsewhere), **0** duplicate IDs, **0** orphan patients, **0** visits dated before booking and **0** outside 2024–2025. **37,192** completed appointments collapse to **37,023** visit days for **7,888** patients. **1,607** patients had their first completed visit in July–December 2024, but **555** of them had a no-show or cancellation earlier in the year, so they were already known to the network. That leaves **1,052 new patients**. The last 365-day window ends on **2025-12-31**, so nobody is cut short. Only **96** of the 1,052 first visits were booked with the `new_patient` visit type, so the visit-type label would have missed most new patients.

**64.6% of new patients were established within a year** (**680** of 1,052 had a third visit within 365 days; 95% CI 61.7%–67.5%). **88.2%** (**928**) came back at least once. Among the established, the third visit came at a median of day **187** (quartiles day **116** and day **259**).

| Days after first visit | 30 | 60 | 90 | 120 | 180 | 270 | 365 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Had a 2nd visit | 14.7% | 28.5% | 41.1% | 50.3% | 65.0% | 80.5% | 88.2% |
| Had a 3rd visit (established) | 1.0% | 4.8% | 10.4% | 17.6% | 30.4% | 50.9% | 64.6% |

**The slow step is the wait for the second visit.** The `LAG` gaps between consecutive visits inside the first year shrink as the relationship builds:

| Step | Patients making the step | Median gap (days) | Within 30 days |
|---|---:|---:|---:|
| Visit 1 → 2 | 928 | 98 | 16.7% |
| Visit 2 → 3 | 680 | 71 | 23.2% |
| Visit 3 → 4 | 398 | 69 | 25.6% |
| Visit 4 → 5 | 201 | 55 | 33.3% |

**Most patients who are not established did come back once.** Of the **372** not established, **248** (**66.7%**) had a second visit but no third within the year, and **124** never came back in 12 months. **115** of the 372 reached a third visit after day 365, so **257** had no third visit by the end of 2025. **184** (**49.5%**) of the 372 had at least one no-show or cancellation in their window; the window no-show rate for the cohort was **17.4%**.

**When the second visit happens decides most of the outcome.** Patients seen again within 30 days were established **90.3%** of the time; those whose second visit came after day 180 only **45.9%** of the time.

| Days from 1st to 2nd visit | New patients | Share | Established | Median days, 2nd → 3rd visit |
|---|---:|---:|---:|---:|
| 1-30 days | 155 | 14.7% | 90.3% | 86.5 |
| 31-60 days | 145 | 13.8% | 84.8% | 76.0 |
| 61-90 days | 132 | 12.5% | 84.8% | 88.0 |
| 91-180 days | 252 | 24.0% | 76.6% | 70.0 |
| 181-365 days | 244 | 23.2% | 45.9% | 38.0 |
| no 2nd visit in 12 months | 124 | 11.8% | 0.0% | – |

After the second visit, the next one follows after a similar median gap whatever the timing of visit 2 (about 70–88 days in the first four groups). So a late second visit does not make patients slower afterwards; it just leaves too little of the year for a third. Pulling the second visit forward is the lever.

**The urban clinics convert the fewest new patients.**

| First-visit clinic | Geography | New patients | Established | Established rate (95% CI) | 2nd visit within 12 months | 2nd visit within 60 days | Median days to 2nd visit | Median days to 3rd visit | Window no-show rate | Share of network's not-established |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | Urban | 289 | 170 | 58.8% (53.1%–64.3%) | 85.5% | 27.3% | 95 | 196 | 15.4% | 32.0% |
| C02 Oakridge Family Medicine | Suburban | 213 | 144 | 67.6% (61.1%–73.5%) | 87.8% | 26.3% | 103 | 189.5 | 16.9% | 18.5% |
| C03 Cedar Hollow Clinic | Rural | 97 | 76 | 78.4% (69.2%–85.4%) | 93.8% | 33.0% | 98 | 201 | 19.1% | 5.6% |
| C04 Lakeside Family Practice | Suburban | 187 | 124 | 66.3% (59.3%–72.7%) | 91.4% | 26.2% | 103 | 182.5 | 17.0% | 16.9% |
| C05 Brookfield Medical Group | Urban | 201 | 109 | 54.2% (47.3%–61.0%) | 84.1% | 28.9% | 108 | 188 | 21.0% | 24.7% |
| C06 Pine Ridge Clinic | Rural | 65 | 57 | 87.7% (77.5%–93.6%) | 96.9% | 40.0% | 81 | 162 | 15.0% | 2.2% |

- **C05 Brookfield** establishes the fewest new patients (**54.2%**), has the slowest second visit (median **108** days) and the highest window no-show rate (**21.0%**). **C01 Maple Street** (**58.8%**) has the most new patients and the largest share of those not established (**32.0%**). Both clinics' 95% intervals sit wholly below the network rate; together they hold **56.7%** of the new patients who were not established.
- **C06 Pine Ridge** gets **40.0%** of new patients back within 60 days and establishes **87.7%**.

**Patient traits matter less than place.** By clinic geography the rate is **82.1%** rural, **67.0%** suburban and **56.9%** urban, and rural patients are established at **76.8%** against **61.7%** for everyone else. Other traits move it less: by first visit type from **58.3%** (new patient) to **65.5%** (chronic follow-up), by first modality from **62.9%** (in person) to **71.3%** (audio), by payer from **58.0%** (self-pay) to **69.1%** (Medicare), and by age band from **59.8%** (18–34) to **68.7%** (75+). Patients whose first visit was at their home clinic were established at **64.8%**, against **62.7%** for those first seen elsewhere.

(A caveat of the synthetic data: the generator fills appointment slots by drawing patients at random, so a "new" patient here is someone the random draw first picked mid-2024, and no visit is booked as the follow-up of an earlier one. Clinics with more slots per panel patient, the two rural ones, see each patient more often. The six-month look-back is also short: a real patient seen once a year could look new. The method carries over; the rates are not real clinic performance.)

## Takeaway for a primary-care operations manager

1. **Track new-patient conversion as its own KPI: new patients with a third visit within 12 months, by first-visit clinic.** The network converts 64.6%; the number to watch monthly is the share back within 60 days, only 28.5% today.
2. **Book the second visit before the new patient leaves the first one, inside 30–60 days.** New patients seen again within 30 days are established 90.3% of the time, against 45.9% when the second visit slips past day 180, and visit 1→2 is the longest gap in the sequence (median 98 days vs 71 for visit 2→3).
3. **Start at C05 Brookfield and C01 Maple Street.** They hold 56.7% of the new patients who were not established. At C05, pair the early second-visit booking with reminders for its 21.0% window no-show rate; at C01, run a monthly list of new patients with one or two visits and nothing booked.
