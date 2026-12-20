# Day 025 — Loose duplicate-patient check: same home clinic, age band, and tightly clustered visit dates

**Date:** 2026-12-19 (America/New_York) · **Skills:** SQL patient-pair screening without identifiers (blocking on `home_clinic_id` + `age_band`, a 7-row `offsets` CTE for the ±3-day visit window joined to a compact visit CTE, pair-level `COUNT(DISTINCT ...)` of same-day clinic and provider dates, conditional `SUM` funnel steps, `LAG` step-to-step retention, block-size summaries, ranked candidate list with `ROW_NUMBER`), low-memory pandas re-derivation (one join per day offset with integer codes, incremental pair aggregation), Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Screening funnel, clinic reversal between the loose and tight queues, clinical-flag selectivity by age band, and HIM review hours](chart.png)

## Business question

Health information management (HIM) wants to screen the patient list for possible duplicate records **without using names, dates of birth, addresses or other direct identifiers**. A loose rule — same home clinic, same age band, and visits at the same clinic within ±3 days — is cheap to run, but **how many candidate pairs does it produce, which extra non-PHI checks shrink the queue to something a person can review, and where do the strongest lookalike pairs sit?**

The synthetic patient table has one row per patient ID and no planted duplicates, so every candidate pair here is a *false positive by construction*. That makes this a stress test of how selective each screening rule is: a rule that returns tens of thousands of pairs on data with no duplicates is not a review queue, it is noise.

**Definitions:**
- **Pair** = two different patient IDs (`patient_a < patient_b`). **All patient pairs** = 8,000 × 7,999 ÷ 2 = 31,996,000.
- **Block** = patients with the same `home_clinic_id` and `age_band` (6 clinics × 6 age bands = 36 blocks).
- **Visit** = any scheduled appointment row, whatever its status (completed, no-show, cancelled). **Same clinic** = the same appointment `clinic_id`, not necessarily the home clinic.
- **Loose match** = both patients have a visit at the same clinic on dates at most 3 days apart. **Loose queue** = pairs with at least one loose match.
- **Same-day clinic dates** = distinct dates on which both patients had a visit at the same clinic. **Same-day provider dates** = distinct dates on which both saw the same provider.
- **Non-PHI profile** = sex, payer, rural flag and the four chronic-condition flags (diabetes, hypertension, heart failure, COPD). **Full non-PHI profile match** = all of these agree.
- **Tight queue** = full non-PHI profile match and at least 2 same-day same-clinic dates.
- **HIM review hours** = pairs × 3 minutes ÷ 60; **review days** = hours ÷ 8.

## Approach

1. Use `dim_patient`, `fact_appointment` and `dim_clinic` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). The tables are generic inventions, not Epic's schema.
2. In [`query.sql`](query.sql), build a compact visit list (one row per patient, clinic, date, provider, visit type and modality), pair visits through an `offsets` CTE of day shifts −3 to +3, keep pairs in the same block, and roll the visit pairs up to one row per patient pair.
3. Count the screening funnel in ten steps, then summarize by home clinic, by age band and by block, and list the 89 tight-queue pairs ranked by same-day same-provider dates, same-day same-clinic dates and number of chronic conditions.
4. In the notebook, rebuild the same pairs in pandas without SQL. One self-merge of all visits inside each block would create tens of millions of rows, so the notebook joins visits one day offset at a time with integer codes and aggregates pair counts incrementally; it then checks every table against the SQL results and draws the chart.

## Results

**The loose rule flags 227,641 pairs.** From 31,996,000 possible pairs, blocking leaves 997,404, and the ±3-day visit rule keeps 227,641 of them (22.82% of blocked pairs). At 3 minutes a pair that is **11,382.0 HIM hours, or 1,422.8 working days**.

| Step | Screening step | Pairs | % of prior step | % of loose queue | HIM review hours | Review days (8 h) |
|---:|---|---:|---:|---:|---:|---:|
| 1 | All patient pairs | 31,996,000 |  | 14,055.4645% | 1,599,800.0 | 199,975.0 |
| 2 | Same home clinic + age band (blocking) | 997,404 | 3.12% | 438.1478% | 49,870.2 | 6,233.8 |
| 3 | Loose: ≥1 visit within ±3 days at same clinic | 227,641 | 22.82% | 100.0000% | 11,382.0 | 1,422.8 |
| 4 | Same-day visit at same clinic | 53,367 | 23.44% | 23.4435% | 2,668.3 | 333.5 |
| 5 | Same-day visit with same provider | 13,750 | 25.76% | 6.0402% | 687.5 | 85.9 |
| 6 | + exact sex and payer | 1,700 | 12.36% | 0.7468% | 85.0 | 10.6 |
| 7 | + exact rural flag and 4 chronic-condition flags | 685 | 40.29% | 0.3009% | 34.3 | 4.3 |
| 8 | + same visit type and modality | 134 | 19.56% | 0.0589% | 6.7 | 0.8 |
| 9 | ≥2 same-day same-clinic dates + full non-PHI profile | 89 | 66.42% | 0.0391% | 4.5 | 0.6 |
| 10 | ≥2 same-day same-provider dates + full non-PHI profile | 6 | 6.74% | 0.0026% | 0.3 | 0.0 |

**How the steps connect.** Steps 1–8 each narrow the step before them. **Steps 9 and 10 do not continue from step 8**: they branch from step 7, the full non-PHI profile tier (685 pairs). Step 9 keeps full-profile pairs that share **at least 2 same-day visits at the same clinic**, whether or not the visit type and modality match; step 10 keeps the step-9 pairs that also shared the **provider** on at least 2 of those dates. The 66.42% shown for step 9 is 89 ÷ 134, an artefact of listing step 9 after step 8; against its real parent, step 7, the tight queue is 89 of 685 (13.0%). Only **8 of the 89** tight-queue pairs also match visit type and modality, so requiring that match (as step 8 does) would throw away 81 of the strongest repeated-visit lookalikes. Repetition across dates, not similarity of the visit itself, is what separates steps 9–10 from the rest.

The tight queue of **89 pairs (4.5 review hours)** is **99.96% smaller** than the loose queue, and the 6 same-provider pairs (0.3 hours) are the first pairs a reviewer could open.

**By clinic, the loose queue and the tight queue point in opposite directions.** C01 Maple Street has the largest loose queue (46,735 pairs, 20.5%) but only 6 tight pairs (6.7%). The two rural clinics, C03 Cedar Hollow and C06 Pine Ridge, have the smallest loose queues (13.9% and 11.5%) but hold **29 + 24 = 53 of the 89 tight pairs (59.6%)**. Rural patients average 7.88 and 9.40 appointments per patient, against 5.02–6.00 elsewhere, and a loose match occurs inside 37.7% and 49.8% of their blocked pairs, against 16.5–23.0% at the other clinics. More visits per patient means more chances for repeated same-day coincidences.

| Clinic | Geography | Patients | Appointments | Appts per patient | Rural % | Loose pairs | Same-day clinic pairs | Same-day provider pairs | Full profile, same-day provider | Tight queue | Tight, ≥2 same-provider dates | Share of loose | Share of tight | Tight per loose |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | Urban | 1,798 | 9,033 | 5.02 | 6.1% | 46,735 | 10,247 | 2,557 | 124 | 6 | 1 | 20.5% | 6.7% | 0.013% |
| C02 Oakridge Family Medicine | Suburban | 1,445 | 8,347 | 5.78 | 4.9% | 39,242 | 8,982 | 2,326 | 109 | 10 | 0 | 17.2% | 11.2% | 0.025% |
| C03 Cedar Hollow Clinic | Rural | 974 | 7,676 | 7.88 | 100.0% | 31,735 | 8,078 | 2,141 | 136 | 29 | 1 | 13.9% | 32.6% | 0.091% |
| C04 Lakeside Family Practice | Suburban | 1,431 | 8,589 | 6.00 | 7.0% | 40,508 | 9,202 | 2,376 | 110 | 9 | 1 | 17.8% | 10.1% | 0.022% |
| C05 Brookfield Medical Group | Urban | 1,572 | 8,562 | 5.45 | 5.8% | 43,287 | 9,782 | 2,455 | 99 | 11 | 0 | 19.0% | 12.4% | 0.025% |
| C06 Pine Ridge Clinic | Rural | 780 | 7,331 | 9.40 | 100.0% | 26,134 | 7,076 | 1,895 | 107 | 24 | 3 | 11.5% | 27.0% | 0.092% |

Tight pairs per loose pair are 0.091–0.092% at C03 and C06, about 7 times C01's 0.013%.

**By age band, the clinical-condition flags are far more selective for older patients.** Among same-day same-provider pairs that already match sex and payer, adding the rural flag and the four condition flags removes **76.7% of 75+ lookalikes but only 18.8% of 0–17 lookalikes**, a **4.1× higher elimination rate**. Put the other way, **81.3%** of the 0–17 pairs are retained against **23.3%** of the 75+ pairs, a **3.5× retention ratio**. The reason is prevalence: diabetes rises from 2.0% at 0–17 to 30.8% at 75+, and hypertension from 4.9% to 50.8%, so older patients carry condition patterns that differ from one patient to the next, while most children share the same "no conditions" pattern.

| Age band | Patients | Diabetes % | Hypertension % | Loose pairs | Same-day clinic pairs | Same-day provider pairs | + sex and payer | + rural and condition flags | Retained by clinical flags | Removed by clinical flags | Tight queue |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 0-17 | 974 | 2.0% | 4.9% | 19,238 | 4,552 | 1,156 | 160 | 130 | 81.3% | 18.8% | 14 |
| 18-34 | 1,230 | 6.4% | 13.9% | 29,253 | 6,830 | 1,771 | 217 | 128 | 59.0% | 41.0% | 20 |
| 35-49 | 1,562 | 14.5% | 26.2% | 49,941 | 11,735 | 3,048 | 377 | 161 | 42.7% | 57.3% | 23 |
| 50-64 | 1,763 | 19.7% | 34.1% | 63,407 | 14,973 | 3,946 | 492 | 154 | 31.3% | 68.7% | 20 |
| 65-74 | 1,507 | 27.8% | 42.6% | 46,371 | 10,761 | 2,684 | 308 | 78 | 25.3% | 74.7% | 8 |
| 75+ | 964 | 30.8% | 50.8% | 19,431 | 4,516 | 1,145 | 146 | 34 | 23.3% | 76.7% | 4 |

**The strongest lookalikes.** Of the 89 tight-queue pairs, 88 share exactly 2 same-day clinic dates and 1 shares 3; 44 never saw the same provider on the same day, 39 did once, and **6 did on at least 2 dates**. They involve 174 distinct patient IDs; 70 pairs have no chronic condition, 18 have one and 1 has two. By age band: 0–17: 14, 18–34: 20, 35–49: 23, 50–64: 20, 65–74: 8, 75+: 4.

| Rank | Patient A | Patient B | Home clinic | Age band | Sex | Payer | Rural | Conditions | Loose matches | Same-day clinic dates | Same-day provider dates | Same visit type + modality | ≥2 same-provider dates |
|---:|---|---|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | P000838 | P002528 | C06 | 35-49 | M | BRCH | 1 | 0 | 4 | 3 | 2 | 0 | 1 |
| 2 | P000417 | P003978 | C01 | 35-49 | M | MEDCR | 0 | 0 | 2 | 2 | 2 | 0 | 1 |
| 3 | P000722 | P005109 | C03 | 50-64 | F | BRCH | 1 | 0 | 2 | 2 | 2 | 0 | 1 |
| 4 | P003470 | P004069 | C06 | 35-49 | M | SUMP | 1 | 0 | 2 | 2 | 2 | 1 | 1 |
| 5 | P004157 | P005561 | C06 | 18-34 | F | MEDCR | 1 | 0 | 3 | 2 | 2 | 1 | 1 |
| 6 | P004554 | P006891 | C04 | 50-64 | M | SUMP | 0 | 0 | 4 | 2 | 2 | 1 | 1 |

Three of the six are at C06. The top pair is the only one with 3 same-day clinic dates.

**Block sizes.** The 36 clinic × age-band blocks hold 4,005 (C06, 0–17) to 81,003 (C01, 50–64) within-block pairs. The share of blocked pairs that become loose matches depends mostly on the clinic, not the age band: 15.4–17.6% in C01 blocks and 47.8–51.2% in C06 blocks. Full block table: [`results/block_size_summary.csv`](results/block_size_summary.csv).

**Check.** The notebook's pandas re-derivation reproduces the funnel (31,996,000 → 997,404 → 227,641 → 53,367 → 13,750 → 1,700 → 685 → 134 → 89 → 6) and the clinic, age-band, top-pair and block tables exactly ("pandas matches SQL").

(Caveats: the data is synthetic and contains no real duplicates, so these counts measure how many coincidental lookalikes each rule lets through, not how many duplicates exist. On a real patient list the same funnel would mix true duplicates with lookalikes, and only a reviewer with access to identifiers could tell them apart. The 3 minutes per pair is an assumption for sizing the workload.)

## Takeaway for a clinic or HIM manager

1. **Do not send the loose ±3-day queue to reviewers.** It returns 227,641 pairs (11,382.0 hours) from a patient list with no duplicates at all. Require a full non-PHI profile match plus at least 2 same-day visits at the same clinic: that leaves **89 pairs, about 4.5 hours** of review, a 99.96% reduction.
2. **Start with the 6 pairs that also shared the provider on at least 2 dates** (0.3 hours), three of them at C06 Pine Ridge. Do not add "same visit type and modality" as a requirement for this tier: only 8 of the 89 tight pairs meet it, so it would discard 81 strong repeated-visit lookalikes.
3. **Staff the review by where the tight pairs are, not by loose-queue size.** C01 has the most loose pairs (20.5%) but only 6 tight pairs, while rural C03 and C06 hold 53 of 89 (59.6%). Expect clinical-condition flags to do less work for children (18.8% of 0–17 lookalikes removed vs 76.7% at 75+), so paediatric lookalikes need the repeated-visit checks most.
