# Day 017 — Patient retention: return primary-care visit within 12 months of an index visit

**Date:** 2026-12-11 (America/New_York) · **Skills:** SQL (`ROW_NUMBER` to pick each patient's index visit, `julianday` / `date(…, '+365 days')` follow-up windows, `LEFT JOIN` so patients with no follow-up still count, `CASE` outcome classes, conditional aggregation, median and quartiles from `ROW_NUMBER`, a `VALUES` day grid with `CROSS JOIN` for a cumulative return curve, `UNION ALL` segment table, window shares with `SUM OVER`, `RANK`, cross-table data checks with `NOT EXISTS`), pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Share of index patients not back within 12 months by clinic, split into booked-but-not-kept and never rebooked, and the cumulative return curve for all clinics](chart.png)

## Business question

A primary-care practice only manages a patient's chronic conditions and prevention if the patient comes back. Retention is usually reported as one network number, which does not tell a clinic manager what to fix. **Of the patients seen in a year, what share come back for another primary-care visit within 12 months, which clinics lose the most, and are those patients lost because nobody booked them back or because they did not keep the visit that was booked?**

**Definitions:** the **index visit** is each patient's first completed primary-care visit in calendar 2024 (ties broken by appointment ID). Limiting index visits to 2024 gives every patient a full 365-day follow-up window inside the data, which ends 2025-12-31. **Returned** = at least one completed primary-care visit 1 to 365 days after the index date, at any of the network's clinics; a second visit on the index day does not count. **12-month return rate** = returned ÷ index patients. Patients who did not return are split into **booked, not kept** (at least one follow-up appointment in the window, but every one was a no-show or cancellation) and **not rebooked** (no appointment of any status in the window). The **follow-up no-show rate** is no-shows ÷ (completed + no-shows) among appointments in the 12-month windows, the series' usual no-show definition.

## Approach

1. Use `fact_appointment` with `dim_clinic`, `dim_patient` and `dim_payer` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): six primary-care clinics, visits 2024–2025. Check for duplicate IDs, orphan patients, visits dated before booking and out-of-window dates, and confirm the last follow-up window ends inside the data.
2. In [`query.sql`](query.sql), pick each patient's index visit with `ROW_NUMBER`, join every later appointment within 365 days, and classify each patient as returned, booked-not-kept or not rebooked.
3. Compute the network rate, days to return (median and quartiles), a cumulative return curve, and how many non-returners came back later in 2025.
4. Break the rate down by index clinic (with the two non-return routes and the follow-up no-show rate), then by visit type, modality, age band, payer type, rurality and index quarter.
5. In the notebook, rebuild the cohort, outcome classes, median and curve from raw rows in pandas (they match the SQL), add Wilson 95% intervals for each clinic, and draw the chart.

## Results

The extract is clean: **49,538** appointments, all at the **6** primary-care clinics (**0** elsewhere), **0** duplicate IDs, **0** orphan patients, **0** visits dated before booking and **0** outside 2024–2025. **7,046** patients had a completed visit in 2024 and form the index cohort (of **7,888** patients with any completed visit). The last follow-up window ends on **2025-12-31**, so nobody is cut short. **39** patients had a second completed visit on their index day; those do not count as returns.

**88.9% of patients came back within 12 months** (**6,264** of 7,046; 95% CI 88.1%–89.6%). Returns are spread across the year rather than bunched at a follow-up interval: the median return came at day **93.5** (quartiles day **39** and day **177**).

| Days after index visit | 30 | 60 | 90 | 120 | 180 | 270 | 365 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Back for a completed visit | 17.8% | 31.8% | 43.1% | 53.4% | 67.2% | 80.9% | 88.9% |

**782 patients (11.1%) were not back, and more than half of them had been booked.** **428** (**54.7%** of the non-returners) had a follow-up appointment in the window but no-showed or cancelled every one; **354** were never rebooked. **570** of the 782 did come back after month 12, so only **212** had no completed visit by the end of 2025. Returning patients made **2.65** completed visits in their 12 months, and **81.2%** came back first to the clinic of their index visit.

**The two urban clinics lose the most patients, for different reasons.** C01 Maple Street and C05 Brookfield hold 38.5% of index patients but **28.0%** and **25.3%** of the lost ones, **53.3%** together. Both 95% intervals sit wholly below the network rate, while C03 and C06 sit wholly above it.

| Index clinic | Geography | Index patients | Returned | 12-month return rate (95% CI) | Booked, not kept | Not rebooked | Follow-up no-show rate | Follow-up appts per patient | Share of network's lost patients |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | Urban | 1,478 | 1,259 | 85.2% (83.3%–86.9%) | 6.4% | 8.5% | 15.9% | 2.59 | 28.0% |
| C02 Oakridge Family Medicine | Suburban | 1,277 | 1,138 | 89.1% (87.3%–90.7%) | 5.9% | 5.0% | 16.6% | 2.95 | 17.8% |
| C03 Cedar Hollow Clinic | Rural | 968 | 902 | 93.2% (91.4%–94.6%) | 4.9% | 2.0% | 16.8% | 3.78 | 8.4% |
| C04 Lakeside Family Practice | Suburban | 1,264 | 1,137 | 90.0% (88.2%–91.5%) | 6.1% | 4.0% | 16.9% | 3.02 | 16.2% |
| C05 Brookfield Medical Group | Urban | 1,234 | 1,036 | 84.0% (81.8%–85.9%) | 9.4% | 6.6% | 23.6% | 2.68 | 25.3% |
| C06 Pine Ridge Clinic | Rural | 825 | 792 | 96.0% (94.4%–97.1%) | 2.3% | 1.7% | 15.7% | 4.47 | 4.2% |

- **C05 Brookfield has an attendance problem.** It has the highest booked-not-kept share (**9.4%**) and a follow-up no-show rate of **23.6%**, against 15.7%–16.9% at the other five clinics. Patients are being rebooked; they are not showing up. This is the same clinic that stood out for no-shows on Day 004.
- **C01 Maple Street has a rebooking problem.** Its follow-up no-show rate (**15.9%**) is normal, but **8.5%** of its patients were never rebooked at all, the highest in the network, and it books the fewest follow-up appointments per patient (**2.59**).

**Most patient traits barely move the rate.** By index visit type the rate runs from **87.8%** (new patient) to **89.8%** (acute); by modality from **88.6%** (in person) to **90.1%** (audio); by payer from **87.6%** (Medicaid) to **90.8%** (Medicare); by age band from **87.5%** (18–34) to **91.2%** (0–17); and by index quarter from **87.7%** to **89.6%**. New-patient visits, the group a practice most wants to convert into established patients, retain at about the network rate.

**Rurality is the exception.** Rural patients return at **94.3%** against **86.8%** for everyone else, and by clinic geography the rate is **94.5%** rural, **89.5%** suburban and **84.6%** urban. The rural advantage sits with rural patients at the rural clinics (**96.0%**, with **4.29** follow-up appointments per patient); the **224** non-rural patients seen at rural clinics return at only **83.9%**. The rural advantage belongs to the rural clinics' own patients, who are simply booked and seen more often; patients from elsewhere who visit a rural clinic return no better than at an urban one.

(A caveat of the synthetic data: the generator fills each clinic's appointment slots by drawing patients at random, mostly from that clinic's own panel, and gives C05 a higher no-show probability. Clinics with more slots per panel patient, the two rural ones, therefore see each patient more often, and no visit is scheduled as the follow-up of an earlier one the way real recall schedules work. The method carries over; the rates are not real clinic performance.)

## Takeaway for a primary-care operations manager

1. **Report retention as returned / booked-not-kept / not rebooked, by clinic.** The network's 88.9% hides two different failures: 428 patients who were booked but did not come, and 354 who were never booked. They need different owners.
2. **At C05 Brookfield, fix attendance on follow-up visits.** With a 23.6% follow-up no-show rate and 9.4% of patients booked but not kept, the lever is reminders, same-week rescue calls after a no-show, and a video option for the follow-up, not more scheduling.
3. **At C01 Maple Street, rebook before the patient leaves.** 8.5% of its patients had no follow-up appointment at all in 12 months. Book the next visit at checkout and run a monthly recall list of patients past day 180 with nothing scheduled; by then about a quarter of the patients who will return within the year have still not come back (67.2% back by day 180 vs 88.9% by day 365).
