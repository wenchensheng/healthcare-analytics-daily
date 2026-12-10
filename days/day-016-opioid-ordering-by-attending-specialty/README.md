# Day 016 — Opioid ordering rate by attending specialty during inpatient stays

**Date:** 2026-12-10 (America/New_York) · **Skills:** SQL (three-table joins from orders to stays to a provider directory, `LEFT JOIN` from the dimension so empty specialties still show, `MAX(CASE …)` stay flags, indirect standardization on principal condition, funnel z-scores with `SQRT`, window shares with `SUM OVER`, `RANK`, cross-table data checks with `NOT EXISTS`), pandas cross-check, Wilson intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Opioid stay rate by principal condition with Wilson 95% intervals, and each attending hospitalist's observed rate against the range expected from their case mix](chart.png)

## Business question

Opioid stewardship committees usually start with a prescriber or specialty report: who orders opioids most often for their inpatients? That report is only fair if it allows for the patients each prescriber looks after. **What share of inpatient stays get an opioid ordered, does it differ by the attending's specialty or by the individual attending, and how much of any difference is just case mix?**

**Definitions:** one row of `fact_inpatient_stay` is one hospital stay; its `provider_id` is the attending, and the attending's specialty comes from `dim_provider`. An **opioid order** is an order in `fact_medication_order` for a drug in the `opioid` class of `dim_drug` (hydrocodone-acetaminophen, oxycodone, hydromorphone). Every order counts, including ones later cancelled, because the question is about ordering behaviour. **Opioid stay rate** = stays with at least one opioid order ÷ all stays. **Expected** opioid stays for an attending = the sum, over their stays, of the hospital-wide opioid stay rate for each stay's principal condition (indirect standardization). **O/E** = observed ÷ expected, and **z** = (observed − expected) ÷ √Σ p(1 − p); |z| above 1.96 is outside the 95% funnel limit.

This is a Willow-style pharmacy question. The tables are generic inventions, not Epic's schema, and the rates describe a synthetic hospital, not real prescribing.

## Approach

1. Use `fact_medication_order`, `fact_inpatient_stay` and `dim_provider` (with `dim_drug` for the opioid class) in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one hospital, stays admitted 2024–2025. Check that every order belongs to a stay and to the same patient, falls inside the stay's dates, and agrees with `dim_drug`, and that every stay has an attending in the directory.
2. In [`query.sql`](query.sql), start from the provider directory and compute the opioid stay rate and opioid orders per 100 patient-days for each specialty.
3. Compute the same rate by principal condition, then for each attending: raw rate, case-mix expected rate, O/E, a case-mix adjusted rate, z, and the 95% range their caseload could produce by chance.
4. Look at the opioid product and route mix, how often an opioid stay also has acetaminophen (the first-line non-opioid analgesic) ordered, and 2024 vs 2025.
5. In the notebook, recompute the stay flags, condition rates, expected counts and z-scores from raw rows in pandas (they match the SQL), add Wilson 95% intervals for the condition rates, and draw the chart.

## Results

The links are clean: **2,806** stays (**10,976** patient-days) and **15,396** orders, **1,324** of them for **3** opioid products. Every order belongs to a stay (**0** orphans), matches the stay's patient (**0** mismatches) and falls inside the stay's dates (**0** outside), and every stay's attending is in the directory (**0** missing). One clinical sense check fails: **173** hydrocodone-acetaminophen orders are coded IV, a form that does not exist. That is an artifact of the synthetic generator (in real data it would be a route-mapping defect to send to pharmacy informatics); it does not change whether a stay had an opioid ordered.

**38.3% of stays had at least one opioid ordered** (**1,075** of 2,806), or **12.1** opioid orders per 100 patient-days. Counting only orders that were dispensed, the rate is **29.6%**.

**The specialty comparison has only one row.** The directory lists **5** specialties, but **1** of them attends inpatients: Hospital Medicine, through **8** hospitalists, attends every stay. Emergency, family, internal medicine and pediatrics providers have no inpatient stays, so a specialty report would show one number. The meaningful comparisons are by condition and by attending.

**Condition drives the rate.** Other surgical stays get an opioid about **2.1×** as often as heart failure stays.

| Principal condition | Stays | Opioid stays | Opioid stay rate (95% CI) | Opioid orders per 100 patient-days | Share of all opioid stays |
|---|---:|---:|---:|---:|---:|
| other_surgical | 417 | 204 | 48.9% (44.2%–53.7%) | 15.0 | 19.0% |
| sepsis | 225 | 105 | 46.7% (40.3%–53.2%) | 10.4 | 9.8% |
| joint_replacement | 247 | 115 | 46.6% (40.4%–52.8%) | 17.9 | 10.7% |
| other_medical | 729 | 315 | 43.2% (39.7%–46.8%) | 16.5 | 29.3% |
| pneumonia | 329 | 136 | 41.3% (36.1%–46.7%) | 13.6 | 12.7% |
| copd | 359 | 85 | 23.7% (19.6%–28.3%) | 7.3 | 7.9% |
| heart_failure | 500 | 115 | 23.0% (19.5%–26.9%) | 5.8 | 10.7% |

**No hospitalist stands out once case mix is allowed for.** Raw rates run from **33.9%** to **40.9%**, a **7.0**-point spread. Case-mix adjusted rates run from **34.3%** to **41.0%** (O/E **0.89** to **1.07**), and all **8** sit inside their 95% range: the largest |z| is **1.59**, and **0** are outside the 95% limits (chance alone would put about **0.4** there). With about 350 stays each, a hospitalist's rate can drift about **±5.1** points from the hospital rate by chance, which covers almost the whole spread.

| Attending | Stays | Surgical share | Observed rate | Expected from case mix | 95% range | O/E | z | Opioid orders per 100 patient-days |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| PR031 | 354 | 21.8% | 33.9% | 37.9% | 33.0%–42.9% | 0.89 | -1.59 | 10.7 |
| PR032 | 326 | 25.8% | 40.2% | 39.0% | 33.8%–44.2% | 1.03 | 0.45 | 12.8 |
| PR033 | 405 | 26.7% | 38.0% | 38.6% | 33.9%–43.2% | 0.99 | -0.24 | 12.5 |
| PR034 | 325 | 23.1% | 40.3% | 37.9% | 32.7%–43.0% | 1.06 | 0.92 | 12.7 |
| PR035 | 333 | 21.6% | 34.8% | 37.9% | 32.9%–43.0% | 0.92 | -1.20 | 11.6 |
| PR036 | 359 | 23.4% | 40.4% | 39.1% | 34.2%–44.1% | 1.03 | 0.50 | 12.5 |
| PR037 | 374 | 21.7% | 40.9% | 38.2% | 33.4%–43.1% | 1.07 | 1.09 | 12.5 |
| PR038 | 330 | 25.2% | 37.9% | 37.7% | 32.6%–42.8% | 1.00 | 0.07 | 11.1 |

A raw league table would put PR037 top and PR031 bottom; the funnel says both are within what their caseloads could produce by chance.

**The bigger levers are route and multimodal analgesia.** **49.4%** of opioid stays had an IV opioid ordered, and hydromorphone, the most potent of the three, is **33.4%** of opioid orders. Only **13.6%** of opioid stays also had acetaminophen ordered, no more than stays without an opioid (**14.6%**). The rate is steady over time: **38.8%** of stays admitted in 2024 and **37.8%** in 2025.

(A caveat of the synthetic data: the generator draws drugs largely at random, with heart failure and COPD stays steered toward cardiac and respiratory drugs, which is why those two conditions sit low and why no hospitalist differs. Real data would also need pain scores, surgery type and opioid-tolerant patients in the case mix. The method carries over; the rates are not real prescribing.)

## Takeaway for a hospital medicine or pharmacy stewardship lead

1. **Do not publish a raw hospitalist league table.** The 7.0-point spread between hospitalists is inside the ±5.1-point chance band at about 350 stays each, and all eight are within their case-mix funnel. Report O/E with funnel limits, and only follow up with someone who falls outside 95% for more than one quarter.
2. **Report by condition, not by specialty.** Hospital Medicine attends every stay here, so a specialty view is one number. Condition is what separates 48.9% (other surgical) from 23.0% (heart failure); set stewardship targets for the surgical, sepsis and medical groups that carry most opioid stays.
3. **Start with multimodal and IV-to-oral defaults.** Only 13.6% of opioid stays also had acetaminophen ordered and 49.4% had an IV opioid, so adding scheduled acetaminophen and an oral-first default to the post-operative and general medicine order sets is a bigger lever than any prescriber conversation. Ask pharmacy informatics to fix the 173 IV hydrocodone-acetaminophen route codes before the report goes live.
