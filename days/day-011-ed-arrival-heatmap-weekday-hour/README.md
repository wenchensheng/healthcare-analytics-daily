# Day 011 — ED arrival heatmap (weekday × hour) and a staffing implication for the peak cells

**Date:** 2026-12-05 (America/New_York) · **Skills:** SQL (recursive calendar CTE for per-weekday denominators, `strftime` weekday × hour bucketing, zero-filled `CROSS JOIN` grid, `RANK` and medians from window functions, `VALUES` scenario tables, integer-safe thresholds), pandas cross-check, Poisson (Byar) intervals, Python, Matplotlib heatmap

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![ED average arrivals per hour by weekday and hour, with peak cells boxed](chart.png)

## Business question

ED schedules are usually built from a daily average, but patients arrive by the hour. **Which hours of the week are busiest, and what would it take to staff them?** Specifically: where does arrival volume push a single provider past a safe workload, how many second-provider hours would cover those cells, and do the busy hours also show more walk-outs and longer waits?

**Definition:** a cell is one weekday × arrival hour (168 per week). Arrivals per hour = visits in the cell ÷ the number of calendar days with that weekday in the date range, so this is an average per calendar day, not a raw count. **Staffing assumption (illustrative, not a benchmark):** one provider sustains about **1.0** new patient per hour and should stay below **80%** utilization. A cell averaging **0.80+** arrivals per hour is a **peak cell**: one provider would be at 80% or more, so it needs a second provider.

## Approach

1. Use `fact_ed_visit` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one facility, 2024–2025. Build a calendar with a recursive CTE so every weekday's denominator is its true day count, and check for missing arrival times and zero-arrival days.
2. In [`query.sql`](query.sql), build the zero-filled 7 × 24 grid of average arrivals per hour (with 2024 and 2025 split out), a weekday summary, and the list of peak cells with their LWBS rate and median door-to-provider time.
3. Group all cells into four intensity bands to see whether busier hours are worse for patients.
4. Turn the peak cells into provider-hours: a sensitivity table over the capacity assumption, and four ways to schedule a second provider.
5. In the notebook, recompute all 168 cells from raw rows with pandas, test year-to-year stability, put Poisson 95% intervals on the peak cells, and draw the heatmap.

## Results

The data are complete for this question: **8,000** visits across **731** calendar days, **0** days without an arrival and no missing arrival times. The ED averages **10.94** arrivals a day (range 2 to 28), or **0.456** an hour. It is a small ED, so every cell below is a fraction of one patient per hour. Monday, Tuesday and Wednesday occur **105** times in the range and the other weekdays **104**, which is why the averages divide by calendar days instead of comparing raw counts.

**Monday is the busy day, and the hour matters more than the day.** Monday averages **14.91** arrivals, **1.36×** an average day; Sunday averages **8.77** (**0.80×**). Within the week, the busiest cell is **Monday 10:00 at 1.17 arrivals an hour** (**2.57×** the average hour), and the quietest is **Sunday 03:00 at 0.04**.

| Weekday | Days in range | Arrivals | Arrivals per day | vs average day | LWBS rate | Median door-to-provider (min) |
|---|---:|---:|---:|---:|---:|---:|
| Mon | 105 | 1,566 | 14.91 | 1.36 | 8.4% | 81.0 |
| Tue | 105 | 1,155 | 11.00 | 1.01 | 9.6% | 81.0 |
| Wed | 105 | 1,139 | 10.85 | 0.99 | 9.0% | 80.0 |
| Thu | 104 | 1,183 | 11.38 | 1.04 | 9.2% | 80.0 |
| Fri | 104 | 1,097 | 10.55 | 0.96 | 8.8% | 82.0 |
| Sat | 104 | 948 | 9.12 | 0.83 | 8.4% | 79.0 |
| Sun | 104 | 912 | 8.77 | 0.80 | 9.1% | 80.0 |

**15 of the 168 weekly hours are peak cells, and 8 of them fall on Monday** (09:00–11:00, 14:00, and 16:00–19:00). The rest are weekday mornings and evenings: Tuesday 08:00 and 19:00, Wednesday 10:00, 17:00 and 18:00, and Friday 10:00 and 18:00. None fall on a weekend. The top four, all on Monday, would put a single provider above 100%:

| Rank | Cell | Arrivals per hour | vs average hour | One-provider utilization | LWBS rate | Median door-to-provider (min) |
|---:|---|---:|---:|---:|---:|---:|
| 1 | Mon 10:00 | 1.171 | 2.57 | 117% | 9.8% | 93.0 |
| 2 | Mon 17:00 | 1.162 | 2.55 | 116% | 7.4% | 89.0 |
| 3 | Mon 18:00 | 1.019 | 2.23 | 102% | 11.2% | 96.0 |
| 4 | Mon 09:00 | 1.010 | 2.21 | 101% | 14.2% | 84.0 |

**Busier hours are worse for patients, though most of the rise comes before the peak band.** The peak cells hold **18.1%** of arrivals in **8.9%** of the week. Their LWBS rate is **10.0%**, twice the **5.0%** in the quietest hours, and their median wait is **89.0** minutes against **54.0**. The "busy" band (0.50–0.79 an hour) is almost as bad, at **9.6%** LWBS and an **84.0**-minute median wait.

| Intensity band | Hours per week | Share of week | Arrivals | Share of arrivals | Mean arrivals per hour | LWBS rate | Median door-to-provider (min) | Seen within 60 min |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Quiet (<0.25/h) | 49 | 29.2% | 747 | 9.3% | 0.15 | 5.0% | 54.0 | 64.5% |
| Low (0.25-0.49/h) | 39 | 23.2% | 1,508 | 18.9% | 0.37 | 7.8% | 70.0 | 29.3% |
| Busy (0.50-0.79/h) | 65 | 38.7% | 4,299 | 53.7% | 0.63 | 9.6% | 84.0 | 8.1% |
| Peak (0.80+/h) | 15 | 8.9% | 1,446 | 18.1% | 0.92 | 10.0% | 89.0 | 4.5% |

**Staffing implication.** Starting from one provider around the clock (168 provider-hours a week), the 1.0-patient assumption calls for **15** extra provider-hours a week, one in each peak cell, and never more than two providers at once. Nobody schedules 15 scattered single hours, so the query compares shifts that could actually be staffed:

| Second-provider option | Added provider-hours per week | Peak cells covered | Share of weekly arrivals in those hours | Arrivals per added provider-hour | LWBS rate in those hours |
|---|---:|---:|---:|---:|---:|
| Peak hours only (reference) | 15 | 15 of 15 | 18.0% | 0.92 | 10.0% |
| Mon 09-20 + Tue-Fri 17-20 | 23 | 12 of 15 | 25.5% | 0.85 | 10.7% |
| Every day 16-20 | 28 | 8 of 15 | 26.7% | 0.73 | 11.0% |
| Every day 09-21 | 84 | 14 of 15 | 72.2% | 0.66 | 9.8% |

The targeted block, **Monday 09:00–20:00 plus Tuesday–Friday 17:00–20:00**, adds **23** provider-hours and covers **12** of the 15 peak cells. The three it misses (Tuesday 08:00, Wednesday 10:00, Friday 10:00) sit just above the line, at 0.81 to 0.82 an hour. A flat daily 09:00–21:00 shift covers **14** but costs **84** hours, at **0.66** arrivals per added hour against **0.85** for the targeted block. (The "share of weekly arrivals" column uses average arrivals per hour, so it reads 18.0% for the peak cells where the visit-count table reads 18.1%.)

**The answer depends on the capacity assumption, so the query shows how much it moves.**

| Capacity per provider-hour (assumption) | Second-provider threshold (arrivals/h) | Cells needing a second provider | Share of arrivals in those cells | Added provider-hours per week |
|---:|---:|---:|---:|---:|
| 0.75 | 0.6 | 56 | 55.0% | 56 |
| 1.00 | 0.8 | 15 | 18.1% | 15 |
| 1.25 | 1.0 | 4 | 5.7% | 4 |
| 1.50 | 1.2 | 0 | 0.0% | 0 |

If a provider can actually sustain 1.25 new patients an hour, only the four Monday cells qualify. At 0.75, more than half of all arrivals fall in hours that need a second provider. Measuring real throughput (patients per provider-hour, from the ED's own timestamps) is worth doing before a schedule changes.

**How sure is the heatmap?** The overall shape holds up: the 2024 and 2025 heatmaps have a cell-by-cell correlation of **0.88**. The exact list of peak cells does not, because many cells sit near 0.80. There were **19** peak cells in 2024 and **18** in 2025, but only **9** appear in both years. With a Poisson 95% interval on each two-year count, only **4** of the 15 peak cells are clearly above 0.80: Monday 09:00, 10:00, 17:00 and 18:00. Plan around the blocks (Monday daytime, weekday early evening), not single cells.

(A caveat of the synthetic data: Monday's extra volume does not raise its LWBS rate (**8.4%**, tied for the lowest of the week) or its median wait, because the generator ties waits to the hour of day rather than to how many patients are in the department. In a real ED, a Monday surge usually shows up in waits and walk-outs too. The method carries over; the specific numbers are not clinical or staffing findings.)

## Takeaway for an ED or health-system operations manager

1. **Staff to the hour of the week, not the daily average.** An average of 10.94 arrivals a day hides a range from 0.04 to 1.17 arrivals an hour. Build the provider schedule from a weekday × hour heatmap like this one, refreshed every quarter.
2. **Put a second provider (an APP or swing shift) on Monday 09:00–20:00 and Tuesday–Friday 17:00–20:00 first.** Under the stated assumption that is 23 extra provider-hours a week covering 12 of the 15 peak hours, about a quarter of the hours a flat 09:00–21:00 second shift would cost.
3. **Test the assumption before changing the roster.** The case for a second provider ranges from 4 to 56 hours a week as capacity moves from 1.25 to 0.75 patients an hour. Measure real provider throughput and track LWBS in the newly covered hours (now 10.7%) to confirm the change is working.
