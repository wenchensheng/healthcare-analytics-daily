# Day 039 — ED use by high-utilizer patients

**Date:** 2027-01-01 (America/New_York) · **Skills:** SQL (joins, CTEs, conditional aggregation, window shares, LAG, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![ED patient and visit shares by visit frequency, chief complaints, dispositions, and age](chart.png)

## Business question

A care-management team wants to know whether a small group of patients drives a large share of emergency department visits, and how to identify those patients. **What share of ED visits comes from patients with 3 or more visits, and do their chief complaints and dispositions differ from other ED patients?**

[Day 033](../day-033-ed-admission-conversion/) looked at admission conversion by chief complaint. This day groups visits by patient.

**Definitions.**

- **Frequent visitor (high utilizer)** = a patient with 3 or more rows in `fact_ed_visit` across the full period, January 2024–December 2025. The comparison group has 1 or 2 visits.
- **ED patient** = a patient with at least one ED visit. Every arrival counts, including left-without-being-seen (LWBS) visits.
- **Complaint, disposition, and acuity shares** = visits in that category ÷ all visits by the cohort. This differs from [Day 033](../day-033-ed-admission-conversion/), where admission rates exclude LWBS visits.
- Counts include all visits by a frequent visitor, including the first and second visits that precede reaching the threshold.

## Approach

1. **Data check first:** all **8,000** ED visits have unique IDs and join to one patient. Complaint, disposition, acuity, and arrival values are valid, and `dim_patient` has unique patient IDs. No visits are excluded. Of **8,000** patients, **4,897** had an ED visit and **3,103** did not.
2. Tables: `fact_ed_visit` and `dim_patient`, both synthetic, January 2024–December 2025.
3. Count visits per patient, compare complaint, disposition, and acuity mixes, and cross-tabulate complaints and dispositions for frequent visitors.
4. Compare frequent-visitor rates by age band and by number of recorded chronic conditions (diabetes, hypertension, heart failure, and COPD).
5. Check sensitivity by applying the same threshold within each calendar year, and measure the time between consecutive visits.
6. In the notebook, recompute the SQL results in pandas, add 95% Wilson intervals, and run 1,000 patient-level permutations to compare the two cohorts' mixes.

## Results

### Concentration of visits

| Cohort | Patients | Share of ED patients | Visits | Share of ED visits | Visits per patient |
|---|---:|---:|---:|---:|---:|
| Frequent (3+ visits) | 742 | 15.2% | 2,523 | 31.5% | 3.40 |
| Other (1-2 visits) | 4,155 | 84.8% | 5,477 | 68.5% | 1.32 |

Frequent visitors are **742** of **4,897** ED patients (**15.2%**), but they account for **2,523** of **8,000** visits (**31.5%**). They averaged **3.40** visits, compared with **1.32** for other ED patients.

| Visits per patient | Patients | Share of ED patients | Visits | Share of ED visits |
|---|---:|---:|---:|---:|
| 1 visit | 2,833 | 57.9% | 2,833 | 35.4% |
| 2 visits | 1,322 | 27.0% | 2,644 | 33.0% |
| 3 visits | 523 | 10.7% | 1,569 | 19.6% |
| 4 visits | 164 | 3.3% | 656 | 8.2% |
| 5+ visits | 55 | 1.1% | 298 | 3.7% |

Most frequent visitors had exactly three visits (**523** patients). Only **55** patients had five or more, accounting for **298** visits (**3.7%**).

### Chief complaints

| Chief complaint | Frequent visitors: visits | Frequent visitors: share | Other patients: visits | Other patients: share |
|---|---:|---:|---:|---:|
| Other | 561 | 22.2% | 1,165 | 21.3% |
| Injury | 453 | 18.0% | 949 | 17.3% |
| Abdominal pain | 426 | 16.9% | 925 | 16.9% |
| Fever / infection | 352 | 14.0% | 742 | 13.5% |
| Chest pain | 275 | 10.9% | 627 | 11.4% |
| Shortness of breath | 275 | 10.9% | 608 | 11.1% |
| Neuro symptom | 181 | 7.2% | 461 | 8.4% |

Excluding the generic category Other (**561** visits, **22.2%**), the most common complaints among frequent visitors are injury (**453**, **18.0%**), abdominal pain (**426**, **16.9%**), and fever / infection (**352**, **14.0%**). The largest gap between the two cohorts is for neuro symptom: 1.24 percentage points.

### Dispositions

| Disposition | Frequent visitors: visits | Frequent visitors: share | Other patients: visits | Other patients: share |
|---|---:|---:|---:|---:|
| Discharged | 1,811 | 71.8% | 3,918 | 71.5% |
| Admitted | 422 | 16.7% | 902 | 16.5% |
| Left without being seen | 213 | 8.4% | 501 | 9.1% |
| Transferred | 77 | 3.1% | 156 | 2.8% |

Most frequent-visitor visits ended in discharge: **1,811** (**71.8%**), against **71.5%** for other patients. Admissions were **422** (**16.7%**) versus **16.5%**, and LWBS visits were **213** (**8.4%**) versus **9.1%**. High-acuity visits (acuity 1–2) were **447** (**17.7%**) for frequent visitors and **987** (**18.0%**) for other patients. The patient-level permutation tests found no clear difference in complaint, disposition, or acuity mixes; this does not prove that the groups are identical.

Dispositions for frequent visitors by chief complaint:

| Complaint (frequent visitors) | Visits | Discharged | Admitted | Transferred | LWBS |
|---|---:|---:|---:|---:|---:|
| Other | 561 | 398 | 91 | 21 | 51 |
| Injury | 453 | 337 | 72 | 9 | 35 |
| Abdominal pain | 426 | 314 | 69 | 14 | 29 |
| Fever / infection | 352 | 248 | 67 | 9 | 28 |
| Chest pain | 275 | 200 | 44 | 8 | 23 |
| Shortness of breath | 275 | 192 | 51 | 6 | 26 |
| Neuro symptom | 181 | 122 | 28 | 10 | 21 |

### Age and chronic conditions

| Age band | ED patients | Frequent visitors | Frequent visitors within group | All visits | Visits by frequent visitors | Visit share of frequent visitors |
|---|---:|---:|---:|---:|---:|---:|
| 0-17 | 689 | 150 | 21.8% | 1,256 | 511 | 40.7% |
| 18-34 | 704 | 65 | 9.2% | 1,042 | 220 | 21.1% |
| 35-49 | 852 | 88 | 10.3% | 1,274 | 284 | 22.3% |
| 50-64 | 1,011 | 112 | 11.1% | 1,521 | 367 | 24.1% |
| 65-74 | 921 | 138 | 15.0% | 1,492 | 465 | 31.2% |
| 75+ | 720 | 189 | 26.3% | 1,415 | 676 | 47.8% |

Frequent use is most common at ages 75 and older: **189** of **720** ED patients (**26.3%**) were frequent visitors, and they made **47.8%** of that age band's visits. Children aged 0–17 were next at **21.8%**. Among patients aged 18–74, **403** of **3,488** (**11.6%**) were frequent visitors.

| Chronic conditions | ED patients | Frequent visitors | Frequent visitors within group | All visits | Visits by frequent visitors | Visit share of frequent visitors |
|---|---:|---:|---:|---:|---:|---:|
| 0 | 2,758 | 362 | 13.1% | 4,336 | 1,196 | 27.6% |
| 1 | 1,636 | 249 | 15.2% | 2,670 | 848 | 31.8% |
| 2+ | 503 | 131 | 26.0% | 994 | 479 | 48.2% |

The share of frequent visitors rises from **13.1%** among ED patients with no recorded chronic conditions to **26.0%** among those with two or more. In the latter group, frequent visitors made **479** of **994** visits (**48.2%**). Even so, **362** frequent visitors (**48.8%**) had none of the four recorded conditions, so a chronic-condition rule alone would miss about half of the cohort.

### Time window and return visits

| Year | ED patients | Frequent visitors | Share of ED patients | Visits | Visits by frequent visitors | Share of visits |
|---|---:|---:|---:|---:|---:|---:|
| 2024 | 3,070 | 151 | 4.9% | 4,036 | 493 | 12.2% |
| 2025 | 3,083 | 133 | 4.3% | 3,964 | 422 | 10.6% |

When the 3-visit threshold is applied separately within each calendar year, the cohort is much smaller: **4.9%** of ED patients and **12.2%** of visits in 2024, and **4.3%** of ED patients and **10.6%** of visits in 2025.

| Cohort | Return visits | Within 30 days of previous visit | Share within 30 days | Same complaint as previous visit | Share with same complaint |
|---|---:|---:|---:|---:|---:|
| Frequent (3+ visits) | 1,781 | 265 | 14.9% | 235 | 13.2% |
| Other (1-2 visits) | 1,322 | 90 | 6.8% | 185 | 14.0% |

Return visits exclude each patient's first visit. For frequent visitors, **265** of **1,781** return visits (**14.9%**) occurred within 30 days, compared with **6.8%** for patients with exactly two visits. Only **13.2%** of frequent visitors' return visits had the same complaint group as the previous visit.

## Takeaway for a clinic or health-system manager

1. **Start a care-management review with patients aged 75 and older, children, and adults with multiple chronic conditions, but do not limit it to those groups.** Frequent visitors are more common in these groups, while their complaints and dispositions look much like everyone else's. Include the visit count itself as the main referral rule so that frequent visitors without recorded chronic conditions are still reviewed.
2. **Have the ED and primary care coordinate follow-up at discharge.** Most frequent-visitor visits ended in discharge, and consecutive visits usually had different complaint groups. Offer a general follow-up appointment and a review of access to care when a patient reaches the third visit, rather than building outreach around a single complaint.
3. **State the measurement window in every high-utilizer report.** Three visits over two years and three visits within one year identify very different numbers of patients and imply different staffing needs.

## Limits

- The data are synthetic; these patterns should not be treated as estimates for a real emergency department.
- The two-year threshold is retrospective. It classifies all of a patient's visits after observing the whole period and does not predict which patient will return next.
- Frequent visitors have more return visits by definition, which mechanically gives them more opportunities for a return within 30 days. Visits at other facilities are not recorded.
- Age and chronic conditions are examined separately, without adjusting one for the other. Only one ED facility is included.
