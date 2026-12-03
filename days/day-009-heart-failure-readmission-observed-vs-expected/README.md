# Day 009 — Heart-failure readmissions: observed rate vs a simple age-band expected rate

**Date:** 2026-12-03 (America/New_York) · **Skills:** SQL (patient join, `EXISTS` date-window readmission flag, indirect standardization by age band, `UNION ALL` sensitivity and segment tables), pandas cross-check, Poisson (Byar) intervals for O/E, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Heart-failure 30-day readmission rate vs the age-band expected rate, and the observed-to-expected ratio by segment](chart.png)

## Business question

[Day 008](../day-008-readmission-30-day-by-condition/) found heart failure (HF) has the highest 30-day readmission rate in the hospital. The first pushback from any physician leader is: *"HF patients are older and sicker, of course they come back more."* **Is the HF readmission rate high only because of who the patients are, or is it high for their ages too?** If age explains the gap, the hospital should leave it alone; if not, HF care transitions are where the effort belongs.

**Definition:** index stays and 30-day all-cause readmissions follow Day 008: discharged alive, not transferred out, discharged on or before 2025-12-01, and readmitted when the same patient has any admission 0–30 days after discharge (computed from stay dates). **Expected readmissions** use indirect standardization: each HF index stay gets the 30-day readmission rate of **non-HF** index stays in the same age band, and those rates are summed. **O/E ratio** = observed ÷ expected; 1.00 means "about what you would expect for these ages". (A teaching version, not the CMS HF readmission measure, which uses Medicare claims for patients 65+, many clinical risk factors, hierarchical models, and planned-readmission exclusions.)

## Approach

1. Join `fact_inpatient_stay` to `dim_patient` (for age band) in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check join coverage and how the HF cohort differs from other stays.
2. In [`query.sql`](query.sql), flag each index stay as readmitted with an `EXISTS` date-window check, compute the non-HF readmission rate per age band as the yardstick, and build expected HF readmissions band by band.
3. Test the method: a different reference group (HF included), adults only, and no age adjustment at all.
4. Break the O/E ratio down by discharge year, discharge disposition, and whether the patient record carries the chronic heart-failure flag.
5. In the notebook, recompute observed and expected from raw rows with pandas, add 95% Byar intervals for each O/E ratio, and chart it.

## Results

The join is clean: all **2,511** index stays find a patient row and an age band. **449** of them (**17.9%**) are heart-failure stays, for **361** patients. HF stays skew a little older: **59.5%** are age 65+, vs **52.9%** of other stays.

**Heart failure: 95 readmissions vs 55.8 expected for age — an O/E ratio of 1.70.** The observed rate is **21.2%**; the age-band expected rate is **12.4%**, a gap of **8.7** points, or about **39.2** extra readmissions over two years. The 95% interval for the ratio is **1.38 to 2.08**, well clear of 1.

| Age band | Non-HF stays | Non-HF readmit rate (expected) | HF stays | HF readmitted | HF rate | Expected HF readmits | O/E |
|---|---:|---:|---:|---:|---:|---:|---:|
| 0-17 | 149 | 10.1% | 27 | 6 | 22.2% | 2.72 | 2.21 |
| 18-34 | 208 | 14.9% | 23 | 4 | 17.4% | 3.43 | 1.17 |
| 35-49 | 272 | 8.8% | 59 | 10 | 16.9% | 5.21 | 1.92 |
| 50-64 | 342 | 13.7% | 73 | 14 | 19.2% | 10.03 | 1.40 |
| 65-74 | 651 | 12.1% | 132 | 29 | 22.0% | 16.02 | 1.81 |
| 75+ | 440 | 13.6% | 135 | 32 | 23.7% | 18.41 | 1.74 |

**Age explains almost none of the gap.** HF stays beat the yardstick in every band. Non-HF readmission rates barely change with age in this data (8.8% to 14.9%, with no upward trend), so the age-adjusted expected rate (**12.4%**) is the same as the flat non-HF rate (**12.4%**). The older HF case mix buys almost nothing.

| Method | HF stays | Observed | Expected | Expected rate | O/E |
|---|---:|---:|---:|---:|---:|
| Age band, non-HF reference (main) | 449 | 95 | 55.8 | 12.4% | 1.70 |
| Age band, all-condition reference (HF included) | 449 | 95 | 63.3 | 14.1% | 1.50 |
| Adults only (18+), non-HF reference | 422 | 89 | 53.1 | 12.6% | 1.68 |
| No age adjustment (crude non-HF rate) | 449 | 95 | 55.7 | 12.4% | 1.70 |

The result holds up. Dropping the 27 pediatric HF stays (an oddity of the synthetic data) leaves the ratio at 1.68. Putting HF into its own yardstick pulls the ratio down to 1.50, because HF then inflates the expected rate; that is why the main method compares HF with everything else.

| Segment | HF stays | Observed | Expected | Observed rate | Expected rate | O/E (95% interval) |
|---|---:|---:|---:|---:|---:|---:|
| Discharged 2024 | 226 | 44 | 27.9 | 19.5% | 12.4% | 1.58 (1.15–2.12) |
| Discharged 2025 | 223 | 51 | 27.9 | 22.9% | 12.5% | 1.83 (1.36–2.40) |
| Home | 320 | 60 | 39.5 | 18.8% | 12.3% | 1.52 (1.16–1.96) |
| Home with services | 71 | 21 | 9.0 | 29.6% | 12.6% | 2.34 (1.44–3.57) |
| Skilled nursing | 58 | 14 | 7.3 | 24.1% | 12.6% | 1.91 (1.05–3.22) |
| Chronic HF flag on record | 107 | 29 | 13.9 | 27.1% | 13.0% | 2.08 (1.40–3.00) |
| No chronic HF flag | 342 | 66 | 41.9 | 19.3% | 12.2% | 1.58 (1.22–2.00) |

Every segment's interval sits above 1. The ratio went from 1.58 in 2024 to 1.83 in 2025, but the intervals overlap, so that is a watch item, not a proven rise. HF patients discharged home with services have the highest ratio (2.34), a different picture from Day 008's all-condition view, where disposition barely mattered.

**A data-quality side finding:** **342** of the 449 HF stays (**76.2%**) belong to patients whose record does *not* carry the chronic heart-failure flag. A registry or outreach list built from that flag would miss three in four HF admissions; the stay's principal condition is the safer trigger.

(A caveat of the synthetic data: the generator sets readmission odds by condition and does not tie them to age, which is why the age adjustment changes so little. In real data, age and comorbidities usually move expected rates more. The method carries over; the specific numbers are not clinical findings.)

## Takeaway for a heart-failure program or care-transitions manager

1. **The HF gap is real, not case mix.** At an O/E of 1.70, roughly 39 HF readmissions in two years (about 20 a year) are above what age would predict. That is the size of the prize for an HF transitions program, and it answers the "our patients are just older" objection with numbers.
2. **Start with HF patients going home with services.** They come back at 29.6%, more than twice the age-expected rate. Line up the home-health start date, a medication reconciliation call within 48 hours, and a cardiology or primary-care visit within 7 days before discharge.
3. **Trigger outreach from the stay, not the patient's chronic flag, and report O/E quarterly.** Three in four HF stays would be missed by the chronic flag. Report the observed rate, expected rate, and O/E with its interval each quarter, so a real change can be told apart from noise.
