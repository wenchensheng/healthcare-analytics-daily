# Day 036 — Medication administration timeliness by route and drug class

**Date:** 2026-12-29 (America/New_York) · **Skills:** SQL (three-table joins, CTEs, conditional aggregation, `UNION ALL`, window shares, `ROW_NUMBER`, direct standardization, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Late and missed dose rates by route and high-alert status, and missed high-alert doses by drug class and route](chart.png)

## Business question

IV doses usually require more preparation, and high-alert drugs can cause more harm when something goes wrong. **Are late and missed doses more common for IV or oral medications, and for high-alert or standard drugs? When route is crossed with drug class, which groups should pharmacy and nursing managers review first?**

[Day 013](../day-013-late-missed-medication-admin-by-shift/) found that night doses were late or missed far more often than daytime doses, and used route and high-alert status only to check that the night gap held. [Day 014](../day-014-high-alert-order-cancellation-rate/) found that high-alert orders were cancelled more often (26.2% vs 20.2%). This day asks a different question: once doses are scheduled, does timeliness differ across the intersections of **route and drug class**, and where does the resulting workload sit?

**Definitions.** One row of `fact_medication_admin` is one scheduled dose. **Late** = given more than 60 minutes after the scheduled time; **missed** = never given; **refused** = the patient declined. **Late-or-missed rate** = (late + missed) ÷ all scheduled doses. As in Day 013, refusals stay in the denominator and are not counted as late or missed. Route comes from the order (`PO` = oral). Drug class and the high-alert flag come from `dim_drug`; **standard** = every drug not flagged high-alert.

This is a Willow-style pharmacy operations question. The tables are generic inventions, not Epic's schema.

## Approach

1. Tables: `fact_medication_admin` (20,410 scheduled doses), `fact_medication_order` (15,396 orders), and `dim_drug` (30 drugs), all synthetic, 2024–2025.
2. Data check first: every dose links to an order and a drug, orders agree with the drug dimension, dose and order agree on stay and patient, no dose sits on a cancelled order, and every status agrees with its timing or administration record. All checks found **0** problems, and the join returns the same **20,410** doses.
3. Cross route (IV, oral) with drug group (high-alert, standard), separating late and missed doses, then break the result into drug class by route.
4. Because many oral-only classes could distort the route comparison, compare IV and oral for the same drugs and directly standardize both routes to the same drug mix.
5. Check stability in 2024 and 2025, and between the first dose of an order and later doses. Then count the hospital stays affected.
6. In the notebook, recompute the SQL results in pandas, add 95% Wilson intervals and two-proportion tests, and run a permutation test across all drug class and route groups.

## Results

### Route and high-alert status

| Route | Drug group | Doses | Late | Missed | Late or missed (95% CI) | Share of doses | Share of late or missed |
|---|---|---:|---:|---:|---:|---:|---:|
| IV | High-alert | 2,058 | 194 (9.4%) | 99 (4.8%) | **14.2%** (12.8–15.8) | 10.1% | 9.4% |
| IV | Standard | 302 | 23 (7.6%) | 13 (4.3%) | **11.9%** (8.7–16.1) | 1.5% | 1.2% |
| Oral | High-alert | 4,125 | 423 (10.3%) | 229 (5.6%) | **15.8%** (14.7–17.0) | 20.2% | 20.8% |
| Oral | Standard | 13,925 | 1,422 (10.2%) | 725 (5.2%) | **15.4%** (14.8–16.0) | 68.2% | 68.6% |

**High-alert and standard drugs are equally untimely.** High-alert doses were late or missed **15.3%** of the time (945 of 6,183), the same as standard doses at **15.3%** (2,183 of 14,227). Their separate rates are also close: high-alert 10.0% late and 5.3% missed, standard 10.2% late and 5.2% missed. The difference in combined rates is −0.1 points (95% CI −1.1 to +1.0, notebook). Unlike order cancellations in Day 014, scheduled administrations show no distinction between high-alert and standard drugs.

Oral doses were late or missed **15.5%** of the time and IV doses **13.9%**. That 1.6-point difference is small and borderline (two-proportion p = 0.047, unadjusted; four comparisons were made). The lowest group, IV standard drugs, has only 302 doses, all cefazolin, so its interval is wide. The highest of the four groups is **oral high-alert**, at **15.8%**.

Oral doses account for **2,799 of 3,128** late or missed doses (**89.5%**), close to their 88.4% share of all doses. Oral standard drugs alone account for **2,147** (**68.6%**). Removing refused doses from the denominator does not change the ordering: the oral high-alert rate is 16.1%, oral standard 15.7%, IV high-alert 14.5%, and IV standard 12.2%.

### Drug class by route

| Drug class | Drug group | Route | Doses | Late | Missed | Late or missed | Late or missed doses | Share of late or missed |
|---|---|---|---:|---:|---:|---:|---:|---:|
| antihypertensive | Standard | Oral | 2,031 | 10.5% | 5.1% | 15.6% | 316 | 10.1% |
| statin | Standard | Oral | 1,985 | 9.8% | 5.8% | 15.6% | 309 | 9.9% |
| antidiabetic | High-alert | Oral | 1,542 | 10.4% | 6.1% | 16.5% | 255 | 8.2% |
| bronchodilator | Standard | Oral | 1,510 | 10.8% | 5.7% | 16.5% | 249 | 8.0% |
| ppi | Standard | Oral | 1,626 | 10.9% | 4.4% | 15.3% | 249 | 8.0% |
| anticoagulant | High-alert | Oral | 1,331 | 9.7% | 5.4% | 15.1% | 201 | 6.4% |
| anticoagulant | High-alert | IV | 1,126 | 9.2% | 5.3% | 14.6% | 164 | 5.2% |
| diuretic | Standard | Oral | 1,019 | 9.3% | 5.7% | 15.0% | 153 | 4.9% |
| beta blocker | Standard | Oral | 991 | 9.6% | 5.8% | 15.3% | 152 | 4.9% |
| opioid | High-alert | Oral | 926 | 10.8% | 5.3% | 16.1% | 149 | 4.8% |
| antidiabetic | Standard | Oral | 864 | 9.8% | 5.4% | 15.3% | 132 | 4.2% |
| antiplatelet | Standard | Oral | 839 | 10.4% | 5.0% | 15.4% | 129 | 4.1% |
| antiemetic | Standard | Oral | 809 | 10.5% | 4.0% | 14.5% | 117 | 3.7% |
| corticosteroid | Standard | Oral | 751 | 9.6% | 5.2% | 14.8% | 111 | 3.5% |
| opioid | High-alert | IV | 702 | 9.4% | 4.1% | 13.5% | 95 | 3.0% |
| thyroid | Standard | Oral | 580 | 11.2% | 4.5% | 15.7% | 91 | 2.9% |
| analgesic | Standard | Oral | 593 | 8.8% | 4.9% | 13.7% | 81 | 2.6% |
| antibiotic | Standard | Oral | 327 | 11.9% | 5.8% | 17.7% | 58 | 1.9% |
| antibiotic | High-alert | Oral | 326 | 10.1% | 4.3% | 14.4% | 47 | 1.5% |
| antibiotic | Standard | IV | 302 | 7.6% | 4.3% | 11.9% | 36 | 1.2% |
| antibiotic | High-alert | IV | 230 | 10.4% | 4.3% | 14.8% | 34 | 1.1% |

Across the 21 combinations, the late-or-missed rate ranges from **11.9%** (standard IV antibiotics) to **17.7%** (standard oral antibiotics), and both extremes are among the smallest groups. A permutation test that randomly reassigned outcomes to doses 2,000 times gave **p = 0.886**, so the spread across these groups is consistent with chance. The largest counts are oral antihypertensives (316) and oral statins (309), which are also the two largest groups.

Within high-alert drugs, **328** doses were missed outright. **229** of them (**69.8%**) were oral, and oral high-alert drugs also account for **652 of 945** high-alert late or missed doses (**69.0%**). **Oral high-alert antidiabetics (insulin)** had the most missed doses: **94** (**28.7%** of all missed high-alert doses), a missed rate of **6.1%**. Oral anticoagulants were next with **72** (22.0%). On the same oral route, insulin missed 6.1% of doses against 5.4% for standard antidiabetics, and was late or missed 16.5% against 15.3%.

### The same drug by both routes

Nine drugs were given both by IV and orally. The other oral doses are for drugs that appear only as oral orders.

| Drug | Drug group | IV doses | IV late or missed | Oral doses | Oral late or missed | Oral minus IV (points) |
|---|---|---:|---:|---:|---:|---:|
| cefazolin | Standard | 302 | 11.9% | 327 | 17.7% | +5.8 |
| vancomycin | High-alert | 230 | 14.8% | 326 | 14.4% | -0.4 |
| apixaban | High-alert | 254 | 10.2% | 290 | 15.5% | +5.3 |
| enoxaparin | High-alert | 243 | 15.6% | 312 | 17.6% | +2.0 |
| heparin | High-alert | 379 | 14.5% | 446 | 12.8% | -1.7 |
| warfarin | High-alert | 250 | 18.0% | 283 | 15.5% | -2.5 |
| hydrocodone-acetaminophen | High-alert | 208 | 14.9% | 331 | 16.6% | +1.7 |
| hydromorphone | High-alert | 259 | 10.8% | 278 | 15.1% | +4.3 |
| oxycodone | High-alert | 235 | 15.3% | 317 | 16.4% | +1.1 |

For these drugs, **13.9%** of IV doses and **15.6%** of oral doses were late or missed. After standardizing both routes to the same mix of drugs, the rates are **14.0%** IV and **15.6%** oral, so drug mix does not explain the small gap. Oral rates were higher for **6 of the 9** drugs; heparin, vancomycin, and warfarin went the other way.

### Years and dose sequence

| Route | Drug group | 2024 | 2025 | First dose of order | Later doses |
|---|---|---:|---:|---:|---:|
| IV | High-alert | 14.6% | 13.8% | 14.1% | 14.4% |
| IV | Standard | 13.0% | 10.5% | 10.5% | 13.7% |
| Oral | High-alert | 15.9% | 15.7% | 15.7% | 16.0% |
| Oral | Standard | 15.1% | 15.8% | 15.4% | 15.5% |

The pattern repeats in both years: oral high-alert is the highest of the four groups and IV standard the lowest. First doses, which depend on a new order being verified and dispensed, are slightly less often late or missed than later doses in every group, but by at most 3.2 points (IV standard, 10.5% vs 13.7%) and by 0.3 points or less in the other three groups.

### Hospital stays affected

| Route | Drug group | Stays with a dose in group | Stays with ≥1 late or missed | Stays with ≥1 missed |
|---|---|---:|---:|---:|
| IV | High-alert | 1,012 | 260 (25.7%) | 93 (9.2%) |
| IV | Standard | 166 | 35 (21.1%) | 13 (7.8%) |
| Oral | High-alert | 1,652 | 567 (34.3%) | 217 (13.1%) |
| Oral | Standard | 2,733 | 1,488 (54.4%) | 649 (23.7%) |
| All routes | High-alert | 2,105 | 772 (36.7%) | 300 (14.3%) |

Of **2,105** stays with at least one high-alert dose, **772** (**36.7%**) had a late or missed high-alert dose and **300** (**14.3%**) missed at least one high-alert dose entirely. Oral high-alert doses were missed in **217** stays, compared with **93** stays for IV high-alert doses.

## Takeaway for a pharmacy or nursing manager

1. **Extend high-alert safeguards to oral doses.** Safety attention often centers on IV administration, and 2,058 of the 2,360 IV doses (87.2%) here are high-alert. Yet oral high-alert drugs produced 69.8% of missed high-alert doses. Include oral insulin and oral anticoagulants in the same end-of-round check for doses that remain ungiven.
2. **Start the high-alert review with insulin.** Oral insulin had 94 missed doses, the most of any high-alert class and route. During daily pharmacist review, reconcile each missed insulin dose with the nursing record and record the reason.
3. **Use one shared workflow to reduce the total volume.** No route or drug class stands out as a clearly different process, and oral standard drugs make up 68.6% of late or missed doses because they are most of the volume. A change to the common medication-pass workflow will reach more doses than a series of class-specific rules. Keep a separate count for high-alert missed doses, because those carry more potential harm even when their rate is the same.

## Limits

- The data are synthetic. The generator varies late and missed probabilities only by night versus daytime and not by route or drug class, which is why the groups look alike. Real data may show route- or drug-specific differences; the specific numbers are not clinical findings.
- Some routes in the synthetic data are not clinically realistic (for example, insulin and anticoagulants appear under both labels); routes are analyzed as recorded.
- The IV standard group contains one drug and 302 doses. Doses for the same stay may be correlated, while the intervals and tests treat doses as independent.
- The data do not record why a dose was missed, the nursing unit, or whether a missed dose was later given as a replacement.
- A non-significant test does not prove that the groups are identical.

## Results files

- [`results/data_check.csv`](results/data_check.csv): join and consistency checks.
- [`results/by_route_and_alert.csv`](results/by_route_and_alert.csv): overall, by route, by high-alert status, and crossed.
- [`results/by_drug_class_and_route.csv`](results/by_drug_class_and_route.csv): drug class, high-alert status, and route.
- [`results/high_alert_classes.csv`](results/high_alert_classes.csv): high-alert classes and their share of missed high-alert doses.
- [`results/within_drug_routes.csv`](results/within_drug_routes.csv) and [`results/same_drug_standardization.csv`](results/same_drug_standardization.csv): IV vs oral for the same drugs.
- [`results/by_year.csv`](results/by_year.csv) and [`results/by_dose_sequence.csv`](results/by_dose_sequence.csv): stability checks.
- [`results/stay_exposure.csv`](results/stay_exposure.csv): hospital stays with late or missed doses.
