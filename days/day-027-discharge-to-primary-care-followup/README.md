# Day 027 — Days from inpatient discharge to first primary-care follow-up, by condition and disposition

**Date:** 2026-12-16 (America/New_York) · **Skills:** SQL (patient-level join from stays to later appointments, `MIN(CASE ...)` first-event dates, `julianday` day differences, right-censoring with full-window denominators, `ROW_NUMBER` first scheduled appointment, Kaplan-Meier curve built in SQL with a running product, medians, `CROSS JOIN` window list, conditional `SUM` pivots), pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Kaplan-Meier follow-up curve by disposition, 30-day follow-up by condition, condition x disposition dot plot, and 30-day follow-up by home clinic](chart.png)

## Business question

A discharge is only the start of the hand-off back to primary care. **How long after an inpatient discharge does the patient get a completed primary-care follow-up, how many stays get one within 7, 14 or 30 days, and does the answer depend more on the condition, the discharge disposition, or the patient's home clinic?** Care-transition teams use this to decide who gets a follow-up appointment booked before discharge and which clinics need outreach capacity.

**Definitions:**
- **Eligible stays** = inpatient stays discharged alive and not transferred out (disposition not `expired` or `transfer`): **2,603** of 2,806 stays (72 expired, 131 transferred).
- **Follow-up** = a **completed** appointment for the same patient on a date **after** the discharge date. All appointments in this database are at the six primary-care clinics. No-shows and cancellations are scheduled contacts, not follow-ups. The 23 eligible stays with a completed visit on the discharge date itself are not counted, because there are no visit times to show the visit came after discharge.
- **Days to follow-up** = visit date − discharge date (1 = the day after discharge).
- **Window rate** (7/14/30/60/90 days) = stays with a completed follow-up within the window ÷ eligible stays whose full window falls on or before 2025-12-31, the end of the data. Stays discharged too late to be observed for the whole window are left out instead of counted as misses.
- **Kaplan-Meier median** = first day on which the censoring-adjusted share with a completed follow-up reaches 50%, using every eligible stay.

## Approach

1. Use `fact_inpatient_stay`, `fact_appointment`, `dim_patient` and `dim_clinic` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). The tables are generic inventions, not Epic's schema.
2. In [`query.sql`](query.sql), build a cohort flow, then one row per stay with days to the first completed follow-up and to the first scheduled appointment of any status.
3. Compute window rates with and without the censoring correction, then split the 30-day rate by discharge disposition, principal condition, condition × disposition, and the patient's home clinic, plus a quarterly trend.
4. Bucket days to follow-up, classify the outcome of the first scheduled appointment after discharge, build Kaplan-Meier curves and medians in SQL, and check how often a follow-up happened before a 30-day readmission.
5. In the notebook, rebuild the stay-level table, window rates, splits and Kaplan-Meier curves in pandas, confirm **pandas matches SQL**, and draw the chart.

## Results

**Only 17.8% of discharged stays get a completed primary-care follow-up within 30 days: 447 of 2,511 eligible stays with a full 30-day window.** Within 7 days it is **4.4%** (115 of 2,600) and within 14 days **9.1%** (235 of 2,577). By 90 days the share is still only **43.1%** (982 of 2,280). The **Kaplan-Meier median is 112 days**, almost four months.

| Window | Stays with full window | Completed follow-up | Rate | Any appointment scheduled | Scheduled rate |
|---:|---:|---:|---:|---:|---:|
| 7 days | 2,600 | 115 | 4.4% | 148 | 5.7% |
| 14 days | 2,577 | 235 | 9.1% | 300 | 11.6% |
| 30 days | 2,511 | 447 | 17.8% | 571 | 22.7% |
| 60 days | 2,394 | 756 | 31.6% | 929 | 38.8% |
| 90 days | 2,280 | 982 | 43.1% | 1,182 | 51.8% |

**Scheduling is not the whole gap, but it is part of it.** 571 stays had some appointment within 30 days, but **124** of those had no completed visit in the window because the appointment was a no-show or a cancellation. Across all 2,603 eligible stays, the first appointment scheduled after discharge was completed for **62.9%** (1,638), was a no-show for **12.5%** (326) and was cancelled for **7.4%** (192); **17.2%** (447) had no appointment at all after discharge.

**Among the 2,280 stays with a full 90-day window**, 4.2% were seen within 7 days, 17.5% within 30 days, **42.4%** only after 90 days, and **14.5%** had no completed follow-up observed at all.

**Condition makes a modest difference.** Heart failure stays are followed up within 30 days most often (**21.2%**, 95 of 449) and sepsis stays least often (**14.6%**, 29 of 199); pneumonia is 18.4%, COPD 18.2%, joint replacement 17.2%, other medical 17.0% and other surgical 16.4%.

**Disposition matters less than the home clinic.** By disposition, 30-day follow-up is **16.6%** for home (280 of 1,684), **20.7%** for home with services (101 of 487) and **19.4%** for SNF (66 of 340), a spread of 4.1 points. Within conditions the disposition pattern is uneven: COPD patients discharged home with services reach **31.9%** (23 of 72), against 14.1% of COPD patients sent home.

**The patient's home clinic is the biggest split.** 30-day follow-up ranges from **30.6%** at C06 Pine Ridge Clinic (74 of 242) to **12.9%** at C01 Maple Street Primary Care (70 of 543), a 17.7-point spread, more than four times the spread by disposition. C03 Cedar Hollow is 19.9%, C02 Oakridge 18.7%, C04 Lakeside 17.4% and C05 Brookfield 15.1%.

**Readmitted patients rarely see primary care first.** Of 351 stays readmitted within 30 days, only **28** had a completed follow-up before the readmission; 323 did not.

The quarterly 30-day rate moves between **14.1%** (2025 Q3) and **20.6%** (2025 Q4) with no clear trend.

## Takeaway for a clinic or health-system manager

1. **Book the follow-up before discharge, with a 7-to-14-day target.** Fewer than 1 in 10 stays is seen within 14 days, and 447 eligible stays never had an appointment scheduled after discharge. A discharge checklist that books the primary-care visit before the patient leaves addresses the largest single gap.
2. **Protect the booked visit.** 124 stays had an appointment within 30 days that ended as a no-show or cancellation. Reminder calls in the first week after discharge, and a quick rebooking when a visit is cancelled, would recover part of that.
3. **Start outreach with C01 Maple Street and C05 Brookfield.** Their 30-day rates (12.9% and 15.1%) are well below C06 Pine Ridge (30.6%). Compare how C06 hands off discharges before copying its process.
4. **Flag readmissions without a follow-up.** 323 of 351 readmitted stays had no completed primary-care visit before coming back, a natural list for the care-transition team to review.
