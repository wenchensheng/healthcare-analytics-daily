# Day 014 — High-alert medication orders and cancellation rate vs other drug classes

**Date:** 2026-12-08 (America/New_York) · **Skills:** SQL (joins to a drug dimension, CASE status rates, `UNION ALL` segment tables, window shares and ratios with `SUM OVER`, `RANK`, `GROUP_CONCAT`, medians with `ROW_NUMBER`, julianday stay-window checks), excess-vs-reference counts, pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Cancellation rate by drug class with Wilson 95% intervals, and high-alert vs other cancellation rates across route, order time, weekday and year segments](chart.png)

## Business question

Every cancelled medication order is work that was started and thrown away: a prescriber entered it, a pharmacist may have verified it, and a nurse may have pulled it. For high-alert drugs, where an error does the most harm, a high cancellation rate can also point at order sets or dose checks that catch problems late. **Are high-alert medication orders cancelled more often than orders for other drugs, by how much, and is that about the drugs themselves or about route, timing or patient mix?**

**Definitions:** one row of `fact_medication_order` is one inpatient medication order. **Cancelled** = stopped before any dose was scheduled; **discontinued** = started, then stopped; **completed** = ran its course. **Cancellation rate** = cancelled orders ÷ all orders; discontinued orders stay in the denominator. **High-alert** = `dim_drug.is_high_alert = 1` (insulins, anticoagulants, opioids and vancomycin in this catalog), a stand-in for a hospital's high-alert medication list; **other** = every other drug. **Excess** = high-alert cancellations beyond what the other-drug rate would give on the same number of orders.

This is a Willow-style pharmacy operations question. The tables are generic inventions, not Epic's schema.

## Approach

1. Use `fact_medication_order` joined to `dim_drug` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one hospital, orders placed 2024–2025. Check that each order's drug attributes agree with `dim_drug`, that every order falls inside its stay (`fact_inpatient_stay`), that cancelled orders never have doses and active orders always do (`fact_medication_admin`), and that estimated cost equals quantity × unit cost.
2. In [`query.sql`](query.sql), compare the status mix and cancellation rate for high-alert vs other drugs, then break it down by drug class (split by flag where a class has both kinds) and by product.
3. Test whether the gap is a mix effect: compare the two drug groups inside the two mixed classes, and inside segments (IV vs oral, ordered day vs night, weekday vs weekend, 2024 vs 2025) and admitting conditions.
4. Compare the profile of cancelled and non-cancelled orders (hours from admission, quantity, cost), and count the excess cancellations per week.
5. In the notebook, recompute the group and class rates, segment counts, excess and medians from raw rows in pandas (they match the SQL), add Wilson 95% intervals, and draw the chart.

## Results

The data are clean: **15,396** orders on **2,806** stays for **2,014** patients, across **30** drugs. **9,079** orders were completed, **2,907** discontinued and **3,410** cancelled, an overall cancellation rate of **22.1%**. Every order matches its drug in `dim_drug` (**0** mismatches) and falls inside its stay, no cancelled order has a dose, and every completed or discontinued order has at least one.

**High-alert orders are cancelled 1.30× as often as other orders.**

| Drug group | Drugs | Orders | Completed | Discontinued | Cancelled | Cancelled rate | Share of orders | Share of cancellations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| High-alert | 11 | 4,966 | 55.4% | 18.4% | 1,301 | 26.2% | 32.3% | 38.2% |
| Other | 19 | 10,430 | 60.7% | 19.1% | 2,109 | 20.2% | 67.7% | 61.8% |

The gap is **6.0** points. The Wilson 95% intervals do not overlap: high-alert **25.0%–27.4%**, other **19.5%–21.0%**. The discontinued share is nearly the same in both groups, so the extra cancellations come out of orders that would otherwise have completed.

**By class, the high-alert classes sit at the top.** Opioids (**27.0%**), high-alert antidiabetics (insulins, **26.9%**) and anticoagulants (**26.1%**) rank first to third. Vancomycin, the one high-alert antibiotic, is lower at **22.1%**, and routine classes run from **17.2%** (thyroid) to **23.2%** (antiplatelet). By product, the top nine are all high-alert, led by oxycodone at **29.1%**; atorvastatin (**24.1%**) is the only routine drug inside the high-alert range.

| Drug class | Group | Orders | Cancelled rate | Ratio vs other drugs |
|---|---|---:|---:|---:|
| opioid | High-alert | 1,324 | 27.0% | 1.33 |
| antidiabetic | High-alert | 1,233 | 26.9% | 1.33 |
| anticoagulant | High-alert | 1,989 | 26.1% | 1.29 |
| antibiotic | High-alert | 420 | 22.1% | 1.10 |
| antidiabetic | Other | 631 | 20.0% | 0.99 |
| antibiotic | Other | 443 | 18.3% | 0.90 |

**Same class, different flag.** Insulin orders are cancelled **26.9%** of the time against **20.0%** for metformin (1.35×), and vancomycin **22.1%** against **18.3%** for cefazolin (1.21×). The antibiotic pair is small and its intervals overlap, so it supports the pattern rather than proving it.

**Route, timing and year do not explain it.** The high-alert rate stays near 26% in every segment and the other-drug rate near 20%:

| Segment | High-alert orders | Other orders | High-alert | Other | Gap (points) | Ratio |
|---|---:|---:|---:|---:|---:|---:|
| All orders | 4,966 | 10,430 | 26.2% | 20.2% | 6.0 | 1.30 |
| IV route | 1,652 | 205 | 26.2% | 16.6% | 9.6 | 1.58 |
| Oral route | 3,314 | 10,225 | 26.2% | 20.3% | 5.9 | 1.29 |
| Ordered 07:00-22:59 | 3,394 | 7,192 | 26.0% | 20.3% | 5.7 | 1.28 |
| Ordered 23:00-06:59 | 1,572 | 3,238 | 26.7% | 20.1% | 6.5 | 1.32 |
| Weekday (Mon-Fri) | 3,490 | 7,517 | 26.3% | 19.9% | 6.5 | 1.33 |
| Weekend (Sat-Sun) | 1,476 | 2,913 | 25.9% | 21.1% | 4.7 | 1.22 |
| 2024 | 2,585 | 5,364 | 26.7% | 20.2% | 6.5 | 1.32 |
| 2025 | 2,381 | 5,066 | 25.6% | 20.2% | 5.4 | 1.27 |

The IV ratio looks largest, but only 205 IV orders are for routine drugs. By admitting condition the ratio runs from **1.17** (copd) to **1.45** (pneumonia), always above 1.

**Cancelled orders look like any other order.** There is no cancellation timestamp, so time-to-cancel cannot be measured. Cancelled high-alert orders were placed a median **38.5** hours after admission, the same as those that went ahead (**38.5**), with the same quantity and cost.

**What the gap costs.** High-alert drugs average **47.6** orders a week and **12.5** cancellations; at the other-drug rate it would be **9.6**. That is an excess of **2.8** a week, or **297** orders over the two years. The cancelled high-alert orders carried an estimated drug cost of **$25,581.47**; this is the value of what was ordered, not money lost, since cancelled orders were never dosed.

(A caveat of the synthetic data: the generator adds a flat extra cancellation chance to every high-alert drug and nothing else, which is why the gap is so even across segments and why order timing and size do not differ. Real data would show specific products, order sets and units driving it. The method carries over; the specific numbers are not clinical findings.)

## Takeaway for a pharmacy or medication-safety manager

1. **Report high-alert cancellations as their own line.** At 26.2% vs 20.2% for other drugs, high-alert orders are a third of the volume but 38.2% of cancellations, which a single all-drug rate hides.
2. **Start with insulins, opioids and anticoagulants, product by product.** They rank first to third by class, and the top nine products are all high-alert, led by oxycodone at 29.1%. Review the order sets and default doses for those products before looking at routine drugs.
3. **Capture a cancellation reason so the excess can be worked.** The data show about 2.8 extra high-alert cancellations a week (297 over two years) but not why; adding a short reason list (duplicate, dose-check stop, wrong product, patient change) would separate avoidable re-work from cancellations that are the safety net working.
