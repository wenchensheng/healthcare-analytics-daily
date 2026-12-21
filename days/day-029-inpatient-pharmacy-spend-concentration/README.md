# Day 029 — Inpatient pharmacy spend concentration: top drug classes as a share of estimated medication cost

**Date:** 2026-12-21 (America/New_York) · **Skills:** SQL (order-status filters, aggregation by drug class and product, `RANK()` by spend, running cumulative share with `SUM() OVER (ORDER BY ...)`, conditional `SUM` class shares by admitting condition, year splits, high-alert flags), Pareto analysis, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Pareto chart of spend by drug class, spend share vs order share, top products, and top-two class share by principal condition](chart.png)

## Business question

An inpatient pharmacy budget review has limited time, so it should start where the money is. **Which drug classes account for most of the estimated inpatient medication cost, how concentrated is that spend compared with the number of orders, and is the pattern the same across years and admitting conditions?** This is a Willow-style pharmacy operations question. The tables are generic inventions, not Epic's schema, and the unit costs are invented for the synthetic catalog, not real acquisition prices.

**Definitions:**
- One row of `fact_medication_order` = one inpatient medication order at the one hospital (H01).
- **Dispensed** = order status completed or discontinued, the same rule as Day 015. Cancelled orders were never dispensed and are left out of spend.
- **Spend** = `estimated_cost` on dispensed orders.
- **Class share** = class spend ÷ total dispensed spend. **Cumulative share** adds classes in order of spend rank.

## Approach

1. Use `fact_medication_order` joined to `fact_inpatient_stay` (for the principal condition) in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional).
2. Check the order table: statuses, missing classes or costs, and number of classes and products.
3. In [`query.sql`](query.sql), rank the 15 drug classes by spend with a running cumulative share, summarize the top 1, 2, 3 and 5 classes against their share of orders, and rank the 30 products the same way.
4. Check whether the concentration holds by year (2024 vs 2025) and by principal condition, and compare high-alert with other orders.
5. In the notebook, rebuild every table in pandas, confirm **pandas matches SQL**, and draw the chart.

## Results

The check is clean: **15,396** orders on 2,806 stays; 9,079 completed, 2,907 discontinued and 3,410 cancelled. That leaves **11,986** dispensed orders on 2,802 stays with **$91,144.11** of estimated spend, across 15 drug classes and 30 products, with no missing class or cost.

**Two drug classes — antidiabetics and anticoagulants — account for 77.4% of inpatient medication spend ($70,516.85) from only 24.0% of dispensed orders.** Antidiabetics alone are **49.0%** of spend ($44,686.21) from 11.7% of orders.

| Rank | Drug class | Orders | Share of orders | Spend | Share of spend | Cumulative | Spend per order | High-alert class |
|---:|---|---:|---:|---:|---:|---:|---:|---|
| 1 | antidiabetic | 1,406 | 11.7% | $44,686.21 | 49.0% | 49.0% | $31.78 | yes |
| 2 | anticoagulant | 1,470 | 12.3% | $25,830.64 | 28.3% | 77.4% | $17.57 | yes |
| 3 | statin | 1,144 | 9.5% | $10,455.67 | 11.5% | 88.8% | $9.14 | no |
| 4 | antibiotic | 689 | 5.7% | $3,863.62 | 4.2% | 93.1% | $5.61 | yes |
| 5 | opioid | 967 | 8.1% | $2,444.87 | 2.7% | 95.8% | $2.53 | yes |
| 6 | bronchodilator | 909 | 7.6% | $1,193.27 | 1.3% | 97.1% | $1.31 | no |
| 7 | ppi | 957 | 8.0% | $715.30 | 0.8% | 97.9% | $0.75 | no |
| 8 | antihypertensive | 1,175 | 9.8% | $532.83 | 0.6% | 98.4% | $0.45 | no |
| 9–15 | 7 other classes | 3,269 | 27.3% | $1,421.70 | 1.7% | 100.0% | — | no |

| Top N classes | Spend | Share of spend | Share of orders |
|---:|---:|---:|---:|
| 1 | $44,686.21 | 49.0% | 11.7% |
| 2 | $70,516.85 | 77.4% | 24.0% |
| 3 | $80,972.52 | 88.8% | 33.5% |
| 5 | $87,281.01 | 95.8% | 47.4% |

The other seven classes together are 27.3% of orders but only **1.6%** of spend. Spend per order is $31.78 for antidiabetics and $17.57 for anticoagulants, against under $1 for PPIs, antihypertensives and most other classes.

**At product level, five products make up 83.8% of spend, and the three brand products make up 61.5%:** insulin lispro (brand) **$24,045.79 (26.4%)**, apixaban **$22,222.67 (24.4%)**, insulin glargine $12,138.15 (13.3%), rosuvastatin (brand) $9,755.83 (10.7%) and insulin lispro (generic) $8,229.95 (9.0%).

**High-alert orders are 30.6% of dispensed orders but 83.3% of spend ($75,921.31)**, because the top classes are high-alert classes.

**The pattern is stable.** Antidiabetics were 49.7% of spend in 2024 and 48.4% in 2025; anticoagulants were 28.5% and 28.1%; statins 10.4% and 12.5%. By principal condition, antidiabetics plus anticoagulants are between **71.0%** (COPD) and **79.5%** (sepsis) of spend.

| Principal condition | Stays with orders | Spend | Spend per stay | Antidiabetic | Anticoagulant | Statin | Top 2 classes |
|---|---:|---:|---:|---:|---:|---:|---:|
| other_medical | 727 | $27,884.34 | $38.36 | 50.9% | 28.0% | 10.7% | 78.9% |
| other_surgical | 417 | $15,419.15 | $36.98 | 46.4% | 29.6% | 13.3% | 76.0% |
| pneumonia | 328 | $12,907.87 | $39.35 | 50.1% | 28.6% | 11.5% | 78.7% |
| joint_replacement | 247 | $10,273.36 | $41.59 | 52.8% | 25.3% | 12.1% | 78.1% |
| sepsis | 225 | $9,235.68 | $41.05 | 54.6% | 24.9% | 12.0% | 79.5% |
| heart_failure | 500 | $8,565.63 | $17.13 | 40.2% | 34.5% | 10.5% | 74.7% |
| copd | 358 | $6,858.08 | $19.16 | 43.2% | 27.8% | 9.9% | 71.0% |

## Takeaway for a pharmacy or hospital operations manager

1. **Focus cost review on three classes.** Antidiabetics, anticoagulants and statins are 88.8% of spend. A formulary or purchasing review of these classes reaches almost all of the budget; the bottom seven classes are 1.7% of spend.
2. **Start with the brand products.** Brand insulin lispro, apixaban and brand rosuvastatin are 61.5% of spend. Day 015 measured the generic substitution opportunity for insulin lispro and rosuvastatin; pair that with a review of apixaban use and duration.
3. **Track spend, not order counts.** Order volume points at antihypertensives, PPIs and bronchodilators, which together are 2.7% of spend. A monthly pharmacy dashboard should rank classes by estimated cost and show the cumulative share.
4. **Treat the result as stable, not a one-year spike.** The class mix barely changed from 2024 to 2025 and holds for every admitting condition, so the same priorities apply across the hospital.
