# Day 010 — ED door-to-provider time and left-without-being-seen rate by hour of day

**Date:** 2026-12-04 (America/New_York) · **Skills:** SQL (hour-of-day bucketing with `strftime`, median and nearest-rank 90th percentile from window functions, `CASE` day parts, indirect standardization by acuity), pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![ED door-to-provider time and left-without-being-seen rate by hour of arrival](chart.png)

## Business question

Two ED numbers get reported side by side and rarely read together: **door-to-provider time** (minutes from arrival to first provider contact) and the **left-without-being-seen (LWBS) rate** (share of arrivals who walk out before a provider sees them). **At what hours do patients wait longest, and is that also when they give up and leave?** And is the pattern just a change in how sick the arrivals are, or a flow and staffing problem the ED can fix?

**Definition:** hour = hour of arrival. LWBS = `disposition = 'lwbs'`; LWBS rate = LWBS visits / all arrivals that hour. Door-to-provider is summarized for **seen** (non-LWBS) visits only, as a median and a 90th percentile, because the people who left are not in a door-to-provider number.

## Approach

1. Use `fact_ed_visit` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): 8,000 visits, one facility, 2024–2025. Check how LWBS is labeled and whether the stored minutes match the timestamps.
2. In [`query.sql`](query.sql), build a 24-row hourly table (arrivals, LWBS, median and p90 door-to-provider, share seen within 60 minutes) and a six-band day-part rollup.
3. Test whether the pattern is just case mix: acuity mix by hour, and an acuity-adjusted expected LWBS count for each hour.
4. Compare when LWBS patients leave with how long seen patients wait.
5. In the notebook, recompute every hourly figure from raw rows with pandas, add Wilson 95% intervals for the hourly LWBS rates, and chart it.

## Results

The data are clean enough to use. The disposition label is `lwbs`: **714** of **8,000** visits (**8.9%**). The stored door-to-provider minutes match the timestamps on every row. One oddity: **218** LWBS visits do carry a provider timestamp and **496** do not, so the disposition label, not the timestamp, defines LWBS. Door-to-provider is summarized for the **7,286** seen visits, and **2** visits have a provider time before the triage time (left in; they do not move any figure).

**Both measures follow the same daily shape.** The median wait runs about 47 to 56 minutes overnight, rises through the morning to **92 minutes at 10:00**, dips mid-afternoon (78 minutes at 15:00), and peaks again at **94 minutes at 18:00**. The LWBS rate swings from **2.3% at 05:00** to **13.7% at 19:00**, with other high hours at 18:00 (**12.0%**), 09:00 (**11.5%**) and 10:00 (**10.8%**). Across the 24 hours, the median wait and the LWBS rate have a correlation of **0.79**.

| Day part | Arrivals | LWBS | LWBS rate | Median door-to-provider (min) | Seen within 60 min | LWBS vs afternoon rate |
|---|---:|---:|---:|---:|---:|---:|
| Overnight 00-05 | 593 | 27 | 4.6% | 52.0 | 70.1% | -23.3 |
| Early 06-08 | 942 | 70 | 7.4% | 72.0 | 23.1% | -10.0 |
| Morning 09-11 | 1570 | 162 | 10.3% | 88.0 | 4.2% | 28.7 |
| Afternoon 12-16 | 2156 | 183 | 8.5% | 82.0 | 10.4% | 0.0 |
| Evening 17-19 | 1684 | 197 | 11.7% | 91.0 | 2.8% | 54.1 |
| Late 20-23 | 1055 | 75 | 7.1% | 67.0 | 34.4% | -14.5 |

Morning and evening arrivals together produced about **82.8** more LWBS visits over the two years than they would have at the afternoon rate (roughly 41 a year). That is an illustration of scale, not a forecast of what a fix would deliver.

**It is not a case-mix effect.** The acuity mix barely changes by hour, so the acuity-expected LWBS rate stays between **8.4%** and **9.6%** in every hour, while the observed rate ranges from 2.3% to 13.7%. Acuity does matter on its own: LWBS rises from **3.0%** at acuity 1 to **14.5%** at acuity 5, and mean door-to-provider rises from **51.5** to **99.3** minutes. Adjusting for it, the highest observed-to-expected ratios are still 19:00 (**1.52**) and 18:00 (**1.37**).

| Acuity | Arrivals | Share of arrivals | LWBS rate | Mean door-to-provider, seen (min) |
|---|---:|---:|---:|---:|
| 1 | 328 | 4.1% | 3.0% | 51.5 |
| 2 | 1106 | 13.8% | 4.3% | 63.0 |
| 3 | 3058 | 38.2% | 6.9% | 75.4 |
| 4 | 2340 | 29.3% | 11.8% | 87.9 |
| 5 | 1168 | 14.6% | 14.5% | 99.3 |

**Door-to-provider understates the wait.** LWBS patients were gone at a median of **67 minutes**, and **84.9%** had left within 90 minutes, while the median seen patient reached a provider at **80 minutes**. Everyone who gave up before that is missing from the door-to-provider figure.

**Small-number caution.** Overnight hours have 73 to 133 arrivals each, so single-hour rates there are noisy (the 95% interval at 00:00 runs from about 3.6% to 13.4%; see the notebook). The evening and morning peaks sit on 500 to 600 arrivals per hour and are better supported, but individual hour-to-hour differences among 09:00 to 19:00 mostly overlap. Read the day parts, not single hours.

(A caveat of the synthetic data: waits here track arrival volume and acuity, and the data have one facility and no boarding or staffing detail. In a real ED, boarding of admitted patients, staffing and seasonal surges also drive these hours. The method carries over; the specific numbers are not clinical findings.)

## Takeaway for an ED or health-system operations manager

1. **Staff to the two pinch points, not the daily average.** The median wait is 88 to 91 minutes at 09-11 and 17-19, against 52 at night. Move provider hours, or a provider-in-triage / split-flow lane, to start before 09:00 and 17:00 rather than after the queue forms.
2. **Report LWBS next to door-to-provider, by hour.** A strong door-to-provider median hides walk-outs: LWBS patients left at 67 minutes, before the typical patient was seen. Track the hourly LWBS rate and the 90th percentile weekly, not just the daily median.
3. **Target the lower-acuity waiting room first.** LWBS reaches 11.8% at acuity 4 and 14.5% at acuity 5, versus 3.0% at acuity 1. A fast-track lane and a reassessment round at about 45 minutes for acuity 4–5 patients waiting during peaks would reach the people most likely to leave.
