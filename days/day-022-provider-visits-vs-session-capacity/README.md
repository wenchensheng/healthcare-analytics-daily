# Day 022 — Provider productivity: completed visits versus weekday session capacity

**Date:** 2026-12-16 (America/New_York) · **Skills:** SQL (a provider × calendar capacity grid from a weekday session template joined to `dim_date`, `LEFT JOIN` of daily appointment counts so empty session days count as zero, `COALESCE`, conditional `SUM(CASE …)` status counts, utilization and fill ratios, `RANK() OVER` on template and on master capacity, a running share with `SUM(COUNT(*)) OVER (ORDER BY …)`, a peer no-show counterfactual with `CROSS JOIN`, data checks with `NOT EXISTS`), pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Where each clinic's session capacity goes, provider utilization against the session template and the provider master, and monthly completed utilization](chart.png)

## Business question

Primary-care capacity is planned as sessions: each provider offers a set number of visit slots on each weekday. Leaders want to know how much of that capacity turns into care. **Of the weekday session slots offered, what share end in a completed visit, where does the rest go (never booked, no-shows, cancellations), and which providers and clinics are really behind their peers?**

**Definitions:** **session capacity** is `fact_provider_session.slot_capacity` for the provider's weekday, summed over every weekday date in `dim_date` (2024-01-01 to 2025-12-31, 523 weekdays). **Completed utilization** = completed visits ÷ session capacity, the productivity measure. **Booked fill** = all appointments (completed, no-show, cancelled) ÷ capacity, and **never booked** = capacity − booked. The provider master's `daily_slot_capacity` is a second capacity source used as a cross-check. **No-show rate** = no-shows ÷ (completed + no-shows), the series' usual definition.

## Approach

1. Use `fact_provider_session`, `fact_appointment`, `dim_provider`, `dim_clinic` and `dim_date` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check that every provider has five weekday rows, every appointment belongs to a provider with sessions, no visit falls on a weekend or outside the calendar, and compare the template with the provider master.
2. In [`query.sql`](query.sql), expand the template into one row per provider per weekday date, then `LEFT JOIN` daily booked, completed, no-show and cancelled counts so session days with no bookings still count.
3. Split capacity into completed, no-show, cancelled and never booked for the network, each clinic, each provider, each weekday and each month; rank providers on template capacity and on master capacity.
4. Count session days by completed visits, and estimate the visits C05 Brookfield would have completed at the peer clinics' no-show rate.
5. In the notebook, rebuild each provider's capacity and visit counts from raw rows in pandas (they match the SQL) and draw the chart.

## Results

The data lines up: **120** session rows for **24** providers (five weekdays each, **0** gaps), **49,538** appointments, **0** for a provider without sessions, **0** on weekends, **0** outside the calendar and **0** at a clinic other than the provider's. That gives **12,552** provider session days. One issue: **every template row says 6 slots**, while the provider master gives the nurse practitioners and pediatricians 5, so **60** of the 120 rows disagree with the master.

**Providers completed 49.4% of their weekday session slots** (**37,192** of **75,312**), or **2.96** completed visits per 6-slot session day. Booked fill was **65.8%**. The rest of the capacity went to:

| Where the session slots went | Slots | Share of capacity |
|---|---:|---:|
| Completed visit | 37,192 | 49.4% |
| Never booked | 25,774 | 34.2% |
| No-show | 7,898 | 10.5% |
| Cancelled | 4,448 | 5.9% |

Only **8.4%** of session days (1,059) reached 6 or more completed visits; **404** had nothing booked at all, and **1,532** were booked beyond the template.

**By clinic, C05 Brookfield completes the least, and not because it is under-booked.**

| Clinic | Geography | Capacity | Booked | Completed | Completed utilization | Booked fill | No-show (of capacity) | Cancelled (of capacity) | Never booked | No-show rate | Rank |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | Urban | 12,552 | 8,775 | 6,756 | **53.8%** | 69.9% | 10.1% | 6.0% | 30.1% | 15.8% | 1 |
| C02 Oakridge Family Medicine | Suburban | 12,552 | 8,309 | 6,438 | **51.3%** | 66.2% | 9.2% | 5.7% | 33.8% | 15.2% | 3 |
| C03 Cedar Hollow Clinic | Rural | 12,552 | 7,941 | 6,057 | **48.3%** | 63.3% | 9.3% | 5.7% | 36.7% | 16.2% | 4 |
| C04 Lakeside Family Practice | Suburban | 12,552 | 8,537 | 6,502 | **51.8%** | 68.0% | 10.1% | 6.1% | 32.0% | 16.3% | 2 |
| C05 Brookfield Medical Group | Urban | 12,552 | 8,352 | 5,574 | **44.4%** | 66.5% | 15.4% | 6.8% | 33.5% | 25.7% | 6 |
| C06 Pine Ridge Clinic | Rural | 12,552 | 7,624 | 5,865 | **46.7%** | 60.7% | 8.8% | 5.2% | 39.3% | 15.9% | 5 |

- **C05 Brookfield** fills 66.5% of its slots, about the same as its peers, but completes only **44.4%**: no-shows take **15.4%** of its capacity (no-show rate **25.7%** against **15.9%** at the other five clinics). At the peer rate the same bookings would have produced about **738** more completed visits over two years, lifting C05 to **50.3%**, in line with the peer average of 50.4%.
- **C06 Pine Ridge** has the opposite problem: the lowest booked fill (**60.7%**) and the most slots never booked (**39.3%**). **C01 Maple Street** leads at **53.8%**.

**The session template makes the wrong providers look slow.** Measured against the 6-slot template, the eight least productive providers are all nurse practitioners or pediatricians. Measured against each provider's master capacity, they are almost level with everyone else, and the bottom four are all at C05.

| Provider group | Providers | Template capacity | Master capacity | Phantom slots | Completed | Utilization vs template | Utilization vs master | Booked fill vs master |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| MD family and internal medicine (master 6/day) | 12 | 37,656 | 37,656 | 0 | 20,498 | 54.4% | 54.4% | 72.2% |
| NP family medicine and pediatrics (master 5/day) | 12 | 37,656 | 31,380 | 6,276 | 16,694 | 44.3% | 53.2% | 71.2% |

The template overstates capacity by **6,276** slots. Against their real 5 slots a day, NPs and pediatricians complete **53.2%**, against **54.4%** for 6-slot physicians. On master capacity the four C05 providers rank last, at **47.6%–49.8%**; the top provider (PR001, C01) reaches **59.6%**.

**Weekday does not matter; the calendar does.** Completed utilization is flat across the week (49.2%–49.7%), and Friday gets the same 6-slot template as other days. By month, July, August and December fall to **38.3%–42.5%**, against **49.9%–54.7%** in the other months, because fewer slots are booked, not because more patients miss.

| Weekday | Capacity | Completed | Completed utilization | Booked fill | No-show rate |
|---|---:|---:|---:|---:|---:|
| Monday | 15,120 | 7,438 | 49.2% | 65.9% | 17.9% |
| Tuesday | 15,120 | 7,471 | 49.4% | 65.3% | 16.9% |
| Wednesday | 15,120 | 7,441 | 49.2% | 66.1% | 18.2% |
| Thursday | 14,976 | 7,445 | 49.7% | 65.8% | 17.0% |
| Friday | 14,976 | 7,397 | 49.4% | 65.9% | 17.5% |

| Completed visits on a session day | Session days | Share | Cumulative |
|---|---:|---:|---:|
| 0 | 847 | 6.7% | 6.7% |
| 1 | 1,867 | 14.9% | 21.6% |
| 2 | 2,568 | 20.5% | 42.1% |
| 3 | 2,757 | 22.0% | 64.0% |
| 4 | 2,086 | 16.6% | 80.7% |
| 5 | 1,368 | 10.9% | 91.6% |
| 6 | 737 | 5.9% | 97.4% |
| 7+ | 322 | 2.6% | 100.0% |

(A caveat of the synthetic data: the generator books each provider's day around the master capacity at a fixed fill rate per clinic, with a few extra visits on busy days, so the patterns here are built in. The session template is a separate table, and its flat 6 slots is a real inconsistency between the two sources in this data. The method carries over; the rates are not real clinic performance.)

## Takeaway for a primary-care operations manager

1. **Fix the capacity source before ranking anyone.** The session template gives every provider 6 slots, but the 12 NPs and pediatricians are scheduled for 5: 6,276 phantom slots that make them look 10.1 points less productive. On real capacity they complete 53.2% against 54.4%.
2. **Start at C05 Brookfield, and treat it as an attendance problem.** Its providers are the bottom four on real capacity. Its bookings are normal; its 25.7% no-show rate is not. Bringing it to the peer 15.9% is worth about 738 completed visits over two years, using reminders, confirmation calls and targeted overbooking.
3. **Plan for the summer and December dip.** Completed utilization falls to about 38.3%–42.5% in July, August and December. Trim sessions or move them to catch-up work in those months, and push recall outreach into the weeks before; at C06 Pine Ridge, where 39.3% of slots are never booked, do this year-round.
