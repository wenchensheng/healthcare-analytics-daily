# Day 013 — Late and missed medication administration rate by night vs day shift

**Date:** 2026-12-07 (America/New_York) · **Skills:** SQL (hour bucketing with strftime, CASE shift mapping, `UNION ALL` shift schemes and segment tables, window shares and ratios with `SUM OVER`, `RANK`, median and nearest-rank p90 with `ROW_NUMBER`, julianday data checks), excess-vs-reference counts, pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Late-or-missed dose rate by hour of the scheduled time, and night vs daytime rates across drug, route, weekday and year segments](chart.png)

## Business question

A dose given hours late, or not at all, is a quality and safety problem, and nursing and pharmacy leaders need to know where to look first. **Are scheduled inpatient doses more often late or missed on the night shift, by how much, and is that a night-shift problem or a drug-mix problem?**

**Definitions:** one row of `fact_medication_admin` is one scheduled dose. **Late** = given more than 60 minutes after the scheduled time; **missed** = never given; **refused** = the patient declined. **Late-or-missed rate** = (late + missed) ÷ all scheduled doses; refusals stay in the denominator but do not count as failures. Shift comes from the hour of the scheduled time: **day** 07:00–14:59, **evening** 15:00–22:59, **night** 23:00–06:59. **Daytime** = day + evening.

This is a Willow-style pharmacy operations question. The tables are generic inventions, not Epic's schema.

## Approach

1. Use `fact_medication_admin` joined to `fact_medication_order` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one hospital, doses scheduled 2024–2025. Check that every dose links to an order, that the status and timestamps agree, and that the stored minutes-from-schedule matches the two timestamps.
2. In [`query.sql`](query.sql), compute the rate by hour and by 8-hour shift, then redraw the same doses as 12-hour shifts (07–19 / 19–07) to see how the shift line changes the answer.
3. Repeat the night vs daytime comparison inside segments (high-alert vs other drugs, IV vs oral, weekday vs weekend, 2024 vs 2025) and by drug class, to test whether drug mix explains the gap.
4. Measure how late the late doses are, and count the excess night doses: late or missed doses beyond what the daytime rate would give on the same number of night doses.
5. In the notebook, recompute the shift rates, the 12-hour split, the excess and the late-dose medians from raw rows in pandas (they match the SQL), add Wilson 95% intervals, and draw the chart.

## Results

The data are clean: **20,410** scheduled doses on **11,986** orders across **2,802** stays. **16,875** were given on time, **2,062** late, **1,066** missed and **407** refused, for an overall late-or-missed rate of **15.3%**. No dose lacks an order or sits on a cancelled order, and the minutes-from-schedule field matches the timestamps on every row (**0** mismatches).

**Night doses are late or missed 2.44× as often as daytime doses.**

| Shift | Hours | Doses | Late | Missed | Refused | Late or missed | Share of doses | Share of late or missed |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Day | 07:00-14:59 | 6,861 | 471 | 240 | 128 | 10.4% | 33.6% | 22.7% |
| Evening | 15:00-22:59 | 6,918 | 506 | 222 | 133 | 10.5% | 33.9% | 23.3% |
| Night | 23:00-06:59 | 6,631 | 1,085 | 604 | 146 | 25.5% | 32.5% | 54.0% |

Night holds a third of the doses but **54.0%** of the late or missed ones. Both parts of the measure rise: **16.4%** of night doses are late (vs 6.9% day) and **9.1%** are missed (vs 3.5% day), so missed doses run **2.72×** the daytime rate. Refusals barely move (2.2% vs 1.9%), which fits a staff-side rather than patient-side cause. The Wilson 95% intervals do not come close: night **24.4%–26.5%**, day **9.7%–11.1%**, evening **9.8%–11.3%**.

**It is a step, not a slope.** Hour by hour, the rate jumps at 23:00 and drops back at 07:00. The lowest night hour (**23.5%** at 00:00) is nearly double the highest daytime hour (**12.1%** at 21:00); the peak is 04:00 at **28.6%**.

**The shift line changes the headline.** The same doses cut into 12-hour shifts:

| Scheme | Shift | Hours | Doses | Late or missed | Ratio vs day |
|---|---|---|---:|---:|---:|
| 8-hour | night | 23:00-06:59 | 6,631 | 25.5% | 2.46 |
| 12-hour | day | 07:00-18:59 | 10,387 | 10.3% | 1.00 |
| 12-hour | night | 19:00-06:59 | 10,023 | 20.5% | 1.99 |

A 12-hour night pulls in four normal evening hours (19:00–22:59), so the gap looks like 2.0× instead of 2.5×, and the report points at the whole 12-hour night team instead of the overnight block.

**Drug mix does not explain it.** The night ratio holds inside every segment:

| Segment | Daytime doses | Night doses | Daytime | Night | Gap (points) | Night ratio |
|---|---:|---:|---:|---:|---:|---:|
| All doses | 13,779 | 6,631 | 10.4% | 25.5% | 15.0 | 2.44 |
| High-alert drugs | 4,197 | 1,986 | 10.1% | 26.2% | 16.1 | 2.59 |
| Other drugs | 9,582 | 4,645 | 10.6% | 25.2% | 14.6 | 2.38 |
| IV route | 1,604 | 756 | 9.5% | 23.4% | 13.9 | 2.47 |
| Oral route | 12,175 | 5,875 | 10.6% | 25.7% | 15.2 | 2.43 |
| Weekday (Mon-Fri) | 9,855 | 4,814 | 10.7% | 25.8% | 15.1 | 2.41 |
| Weekend (Sat-Sun) | 3,924 | 1,817 | 9.7% | 24.6% | 14.9 | 2.53 |
| 2024 | 7,111 | 3,411 | 10.2% | 25.4% | 15.2 | 2.49 |
| 2025 | 6,668 | 3,220 | 10.7% | 25.5% | 14.8 | 2.39 |

High-alert drugs (insulin, anticoagulants, opioids, vancomycin) are not protected at night: **520** of their **1,986** night doses were late or missed. By drug class, night rates run from **21.5%** (corticosteroid) to **28.6%** (bronchodilator), and every class is at least double its own daytime rate except antiplatelet, PPI and corticosteroid, which are still 1.8–1.9×.

**Night has more late doses, not later ones.** The median late dose is **118** minutes late on day shift, **125** on evening and **123** on night, with a p90 of about 170 minutes on every shift.

**What the gap costs.** Night averages **63.5** scheduled doses a week and **16.2** late or missed ones; at the daytime rate it would be **6.6**. That is an excess of **9.5** a week, or **996** doses over the two years, **382** of them missed outright.

(A caveat of the synthetic data: the generator sets a higher late and missed probability for 23:00–06:59 and nothing else, which is why the gap is so uniform across segments and why it starts and stops exactly on the hour. Real data would show ragged edges around shift change and differences by unit. The method carries over; the specific numbers are not clinical findings.)

## Takeaway for a nursing, pharmacy or quality manager

1. **Report medication timeliness on an 8-hour cut with 23:00–06:59 on its own line.** A 12-hour day/night report shows a 2.0× gap and blames the whole night team; the 8-hour view shows the problem is the overnight block at 2.44× daytime.
2. **Treat it as a night-process problem, not a drug problem.** The gap is the same for high-alert and routine drugs, IV and oral, weekdays and weekends. Start with the overnight workflow: how many scheduled doses each night nurse carries, how quickly new orders are verified and stocked overnight, and whether routine dose times can move out of 23:00–06:59.
3. **Set a target in doses, not just percent.** Bringing night to the daytime rate would prevent about 9.5 late or missed doses a week (996 over two years). Track that count weekly by unit, with high-alert night doses (520 late or missed over two years) as the first sub-measure.
