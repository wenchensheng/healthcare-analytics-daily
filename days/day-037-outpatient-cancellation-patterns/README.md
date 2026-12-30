# Day 037 — Outpatient appointment cancellation patterns

**Date:** 2026-12-30 (America/New_York) · **Skills:** SQL (joins, CTEs, conditional aggregation, window shares, lead-time adjusted expected counts, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Cancellation and no-show shares of scheduled outpatient appointments by lead time, weekday, and visit type](chart.png)

## Business question

A cancelled appointment may free a slot for another patient, while a no-show usually leaves the slot empty. **Which outpatient appointments are cancelled most often, and are those the same ones that have the most no-shows?** This day compares cancellation and no-show patterns by **booking lead time**, **weekday**, and **visit type**.

[Day 003](../day-003-no-show-by-lead-time-and-payer/) looked at no-shows by lead time and payer and excluded cancellations. This day brings the cancelled appointments back in.

**Definitions.** One row of `fact_appointment` is one scheduled outpatient appointment.

- **Cancellation rate** = cancelled ÷ all scheduled appointments.
- **No-show share** = no-shows ÷ all scheduled appointments. This uses the same denominator as the cancellation rate, so the two can be compared and added directly.
- **Standard no-show rate** = no-shows ÷ (completed + no-shows), the definition used elsewhere in this series.
- **Cancelled or no-show** = (cancelled + no-shows) ÷ all scheduled appointments, that is, appointments that were not completed.
- Lead time = days from `booked_date` to `visit_date`, in the same bands as Days 002 and 003. Weekday comes from `dim_date` for the visit date.

## Approach

1. Tables: `fact_appointment` (49,538 scheduled appointments) and `dim_date`, both synthetic, 2024–2025.
2. Data check first: every appointment ID is unique, every appointment joins to one visit date, statuses and visit types are valid, and stored lead times match the dates. No appointments fall on a weekend. Nothing was excluded.
3. Calculate the same measures by lead-time band, weekday, and visit type, and for appointments booked 0–14 days ahead versus 15 or more days ahead.
4. Cross visit type with lead-time band. Compare each visit type with the cancellations and no-shows expected from the network rates for its lead-time mix. Check the lead-time pattern separately in 2024 and 2025.
5. In the notebook, recompute the SQL results in pandas, add 95% Wilson intervals, and run separate permutation tests (2,000 repetitions) for cancellations and no-shows along each dimension.

## Results

Of **49,538** scheduled appointments, **4,448** were cancelled (**9.0%**) and **7,898** were no-shows (**15.9%** of all appointments; standard no-show rate **17.5%**). Together, **12,346** appointments (**24.9%**) were not completed. Of those, 36.0% were cancellations and 64.0% were no-shows.

### Lead time

| Lead time | Appointments | Cancelled | Cancellation rate (95% CI) | No-shows | No-show share | Standard no-show rate | Cancelled or no-show | Share of cancellations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 0-3 days | 11,739 | 1,013 | 8.6% (8.1–9.2) | 1,132 | 9.6% | 10.6% | 18.3% | 22.8% |
| 4-7 days | 10,406 | 918 | 8.8% (8.3–9.4) | 1,231 | 11.8% | 13.0% | 20.7% | 20.6% |
| 8-14 days | 12,484 | 1,070 | 8.6% (8.1–9.1) | 2,095 | 16.8% | 18.4% | 25.4% | 24.1% |
| 15-28 days | 13,341 | 1,259 | 9.4% (9.0–9.9) | 2,963 | 22.2% | 24.5% | 31.6% | 28.3% |
| 29+ days | 1,568 | 188 | 12.0% (10.5–13.7) | 477 | 30.4% | 34.6% | 42.4% | 4.2% |

From 0–3 days to 29+ days, the cancellation rate rises from **8.6%** to **12.0%**. Over the same bands, the no-show share rises from **9.6%** to **30.4%**, and the standard no-show rate from 10.6% to 34.6%. Up to 14 days, cancellations stay between 8.6% and 8.8% while no-shows already climb.

Appointments booked 29+ days ahead are only 3.2% of all appointments, but **42.4%** of them were not completed. Appointments booked **15+ days** ahead (14,909) are **30.1%** of appointments, **32.5%** of cancellations, and **43.6%** of no-shows. Their cancellation rate is 9.7%, against 8.7% for 0–14 days; their no-show share is 23.1%, against 12.9%.

### Weekday

| Weekday | Appointments | Cancelled | Cancellation rate (95% CI) | No-shows | No-show share | Standard no-show rate | Cancelled or no-show | Share of cancellations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Monday | 9,959 | 894 | 9.0% (8.4–9.6) | 1,627 | 16.3% | 17.9% | 25.3% | 20.1% |
| Tuesday | 9,871 | 879 | 8.9% (8.4–9.5) | 1,521 | 15.4% | 16.9% | 24.3% | 19.8% |
| Wednesday | 9,989 | 892 | 8.9% (8.4–9.5) | 1,656 | 16.6% | 18.2% | 25.5% | 20.1% |
| Thursday | 9,856 | 886 | 9.0% (8.4–9.6) | 1,525 | 15.5% | 17.0% | 24.5% | 19.9% |
| Friday | 9,863 | 897 | 9.1% (8.5–9.7) | 1,569 | 15.9% | 17.5% | 25.0% | 20.2% |

Weekday makes almost no difference. Cancellation rates range only from **8.9%** to **9.1%**, and no-show shares from 15.4% (Tuesday) to 16.6% (Wednesday). The weekday permutation tests found no clear difference for cancellations (p = 0.996) or no-shows (p = 0.092). Both outcomes differed across lead-time bands and across visit types (p < 0.001 in each test). With six tests, using a Bonferroni threshold of 0.05 / 6 ≈ 0.008 does not change these conclusions.

### Visit type

| Visit type | Appointments | Cancelled | Cancellation rate (95% CI) | No-shows | No-show share | Standard no-show rate | Cancelled or no-show | Share of cancellations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Preventive | 9,956 | 1,033 | 10.4% (9.8–11.0) | 1,853 | 18.6% | 20.8% | 29.0% | 23.2% |
| New patient | 5,014 | 493 | 9.8% (9.0–10.7) | 1,088 | 21.7% | 24.1% | 31.5% | 11.1% |
| Acute | 12,228 | 1,040 | 8.5% (8.0–9.0) | 1,399 | 11.4% | 12.5% | 19.9% | 23.4% |
| Chronic follow-up | 22,340 | 1,882 | 8.4% (8.1–8.8) | 3,558 | 15.9% | 17.4% | 24.4% | 42.3% |

**Preventive** visits have the highest cancellation rate, **10.4%**, followed by new-patient visits at **9.8%**. Chronic follow-ups have the lowest rate, **8.4%**, but the most cancellations, **1,882** (**42.3%**), because they are 45.1% of all appointments. New-patient visits have the highest no-show share, 21.7%, and the highest combined share not completed, **31.5%**.

Cancellation rates within each visit type and lead-time band:

| Visit type | 0-3 days | 4-7 days | 8-14 days | 15-28 days | 29+ days |
|---|---:|---:|---:|---:|---:|
| Preventive | 9.0% | 10.4% | 9.7% | 11.0% | 13.4% |
| New patient | 10.6% | 10.0% | 8.2% | 10.3% | 11.6% |
| Acute | 8.6% | 8.1% | 9.0% | 7.9% | — |
| Chronic follow-up | 8.3% | 8.3% | 8.1% | 8.6% | 11.4% |

No-show shares within each visit type and lead-time band:

| Visit type | 0-3 days | 4-7 days | 8-14 days | 15-28 days | 29+ days |
|---|---:|---:|---:|---:|---:|
| Preventive | 11.6% | 13.8% | 17.8% | 23.2% | 29.7% |
| New patient | 10.9% | 14.5% | 18.8% | 24.5% | 36.4% |
| Acute | 10.1% | 10.0% | 15.7% | 22.7% | — |
| Chronic follow-up | 7.1% | 11.4% | 16.1% | 20.9% | 28.2% |

No acute visits were booked 29+ days ahead (shown as —). Across the 19 combinations, cancellation rates range from 7.9% to 13.4%. The highest cancellation rate is for **preventive visits booked 29+ days ahead**: 56 of 418, or **13.4%**. The highest combined loss is for **new-patient visits booked 29+ days ahead**: 41 cancelled and 128 no-shows out of 352, or **48.0%**. No-shows outnumber cancellations in every combination except chronic follow-ups booked 0–3 days ahead (195 cancellations and 168 no-shows).

Expected counts below apply the network rate of each lead-time band to the visit type's appointments in that band:

| Visit type | Cancelled | Expected cancellations | Cancelled observed / expected | No-shows | Expected no-shows | No-show observed / expected |
|---|---:|---:|---:|---:|---:|---:|
| Preventive | 1,033 | 901.7 | 1.15 | 1,853 | 1,730.2 | 1.07 |
| New patient | 493 | 464.2 | 1.06 | 1,088 | 965.1 | 1.13 |
| Acute | 1,040 | 1,065.5 | 0.98 | 1,399 | 1,406.4 | 0.99 |
| Chronic follow-up | 1,882 | 2,016.6 | 0.93 | 3,558 | 3,796.4 | 0.94 |

After accounting for lead time, preventive visits still had more cancellations than expected (1,033 vs 901.7, ratio **1.15**), and chronic follow-ups had fewer (ratio **0.93**). New-patient visits were closer to expected for cancellations (ratio 1.06) but still had more no-shows than expected (ratio 1.13).

### Two years compared

| Lead time | 2024 cancelled | 2024 no-show share | 2025 cancelled | 2025 no-show share |
|---|---:|---:|---:|---:|
| 0-3 days | 8.5% | 10.3% | 8.7% | 9.1% |
| 4-7 days | 8.5% | 12.2% | 9.1% | 11.4% |
| 8-14 days | 8.7% | 16.9% | 8.4% | 16.7% |
| 15-28 days | 9.3% | 22.9% | 9.6% | 21.5% |
| 29+ days | 11.6% | 29.2% | 12.4% | 31.7% |

In both years, the 29+ day band had the highest cancellation rate and the highest no-show share, and no-show shares rose steadily with lead time.

## Takeaway for a clinic or health-system manager

1. **Target outreach by lead time, not by weekday.** The five weekdays have nearly the same cancellation and no-show levels. Appointments booked 15+ days ahead are 30.1% of the schedule but 43.6% of no-shows. Pilot an earlier confirmation plus a second reminder for these appointments, with an easy way to cancel or reschedule.
2. **Watch preventive and new-patient visits for different reasons.** Preventive visits have the highest cancellation rate even after allowing for lead time, so make sure cancelled preventive slots are promptly offered to a waitlist. New-patient visits booked 29+ days ahead lose nearly half of their slots (48.0%); try to shorten the wait or confirm those first visits personally.
3. **Track cancellations and no-shows together and separately.** A cancellation is a chance to refill the slot, whereas most of the increase in appointments not completed at long lead times comes from no-shows. Measure how many cancelled slots are rebooked before deciding whether overbooking is needed.

## Limits

- The data are synthetic. The database does not record when a cancellation happened, who cancelled, the reason, or whether the slot was refilled, so cancellations cannot be counted as recovered capacity.
- The 29+ day band is the smallest (1,568 appointments), and its visit-type combinations are smaller still.
- The statistical tests treat appointments as independent, although the same patient can have several appointments.
- Associations only: nothing here shows that shortening lead time would by itself reduce cancellations or no-shows.
