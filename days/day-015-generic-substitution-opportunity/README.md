# Day 015 — Generic substitution opportunity: brand vs generic share and estimated cost difference

**Date:** 2026-12-09 (America/New_York) · **Skills:** SQL (joins to a drug dimension, string keys with `REPLACE` to pair brand and generic products, conditional aggregation, `HAVING` filters, units-weighted prices, window shares with `SUM OVER`, `RANK`, `VALUES` scenario tables, `GROUP_CONCAT`), savings scenarios, pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Brand share of dispensed orders and estimated spend for insulin lispro and rosuvastatin, and annual savings at 25%, 50%, 80% and 100% generic conversion](chart.png)

## Business question

When a hospital stocks both a brand and a generic version of the same molecule, every brand order is money spent on a product the formulary already has a cheaper equivalent for. **For the molecules where a like-for-like generic is stocked, what share of inpatient orders still go to the brand, what does that cost, and how much would switching save each year?**

**Definitions:** one row of `fact_medication_order` is one inpatient medication order. **Dispensed** = completed or discontinued; cancelled orders were never dosed, so they carry no spend. **Spend** = estimated cost (quantity × unit cost) on dispensed orders. A molecule is **substitutable** when the catalog carries both a brand and a generic product for it. **Generic price** = the generic product's units-weighted average unit cost on its own orders. **Savings** = brand spend − brand units × generic price. **Annualized** = the two-year figure ÷ 2.

This is a Willow-style pharmacy question. The tables are generic inventions, not Epic's schema, and the unit costs are invented for the synthetic catalog, not real acquisition prices.

## Approach

1. Use `fact_medication_order` joined to `dim_drug` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one hospital, orders placed 2024–2025. Check that each order's name, class and brand flag agree with `dim_drug`, that estimated cost equals quantity × unit cost, and that each brand/generic pair sits in one class.
2. In [`query.sql`](query.sql), measure the brand share of orders and spend overall and for each class that contains a brand product.
3. Pair brand and generic products by molecule (strip the "(brand)"/"(generic)" suffix), price brand units at the generic's own average price, and compute savings at 25%, 50%, 80% and full conversion.
4. Check whether the brand habit is drifting (2024 vs 2025) or concentrated in one admitting condition, and list brands with no generic separately.
5. In the notebook, recompute brand share, generic prices and savings from raw rows in pandas (they match the SQL), add Wilson 95% intervals for the brand shares, and draw the chart.

## Results

The data are clean: **15,396** orders, of which **11,986** were dispensed, across **30** drugs, **3** of them brand products. **2** molecules have both a brand and a generic in the catalog (insulin lispro and rosuvastatin), and neither pair is split across classes. Every order matches its drug in `dim_drug` (**0** mismatches) and every estimated cost equals quantity × unit cost. Dispensed orders carry **$91,144.11** of estimated spend.

**Brand products are 8.3% of dispensed orders but 61.5% of spend.** They cost **$12.62** a unit on average against **$0.71** for generics.

| Drug class | Orders | Brand share of orders | Brand spend | Brand share of spend |
|---|---:|---:|---:|---:|
| antidiabetic | 1,406 | 21.9% | $24,045.79 | 53.8% |
| anticoagulant | 1,470 | 22.7% | $22,222.67 | 86.0% |
| statin | 1,144 | 31.3% | $9,755.83 | 93.3% |

**Where a generic is stocked, about half of orders still go to the brand.**

| Molecule | Brand orders | Generic orders | Brand share (95% CI) | Brand $/unit | Generic $/unit | Price ratio | Brand spend | Savings over 2 years | Savings per year |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| insulin lispro | 308 | 278 | 52.6% (48.5%–56.6%) | $18.00 | $6.52 | 2.8× | $24,045.79 | $15,340.16 | $7,670.08 |
| rosuvastatin | 358 | 311 | 53.5% (49.7%–57.3%) | $6.22 | $0.28 | 22.2× | $9,755.83 | $9,316.76 | $4,658.38 |

Brand insulin lispro takes **74.5%** of the molecule's spend, and brand rosuvastatin **96.2%**. Insulin lispro is the bigger dollar opportunity because its unit price is higher; rosuvastatin is the bigger relative one, since switching would remove **91.9%** of the molecule's spend (insulin lispro: **47.5%**).

**Savings if pharmacy converts brand orders to the generic, per year:**

| Brand orders switched | Savings per year |
|---|---:|
| 25% | $3,082.11 |
| 50% | $6,164.23 |
| 80% | $9,862.77 |
| 100% | $12,328.46 |

A full like-for-like switch is worth **$12,328.46** a year, about **27.1%** of all dispensed medication spend in this synthetic catalog.

**The habit is spread out and edging up.** The brand share rose from **51.0%** to **54.1%** for insulin lispro and from **51.1%** to **55.8%** for rosuvastatin between 2024 and 2025. By admitting condition it runs from **43.3%** (copd) to **60.9%** (joint_replacement), so no single service explains it.

**Apixaban is a different conversation.** It is a brand with no generic in the catalog: **334** dispensed orders and **$22,222.67** of spend (**$11,111.33** a year, **24.4%** of all spend). Moving those patients to warfarin or another anticoagulant is a therapeutic interchange, a clinical decision for the pharmacy and therapeutics committee, so it is not counted as savings here.

(A caveat of the synthetic data: the generator picks brand and generic products at random, which is why the split is close to 50/50 everywhere and why no prescriber or order set stands out. Real data would show specific order-set defaults and prescribers driving brand use. The method carries over; the dollar amounts are not real prices.)

## Takeaway for a pharmacy or formulary manager

1. **Start with the order-set defaults for insulin lispro and rosuvastatin.** About half of orders for each still go to the brand although the generic is on the shelf; making the generic the default is the cheapest fix, worth up to $12,328.46 a year here.
2. **Lead with insulin lispro for dollars, rosuvastatin for an easy win.** Insulin lispro carries $7,670.08 of the yearly opportunity; brand rosuvastatin costs 22.2× its generic, so almost every brand order is avoidable spend.
3. **Track brand share monthly and keep apixaban separate.** The brand share edged up in 2025 for both molecules, so a monthly line will show whether a default change holds. Apixaban (24.4% of spend) belongs on the P&T committee agenda as a therapeutic-interchange question, not in the substitution savings.
