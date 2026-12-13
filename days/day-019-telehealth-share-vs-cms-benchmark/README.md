# Day 019 — Telehealth share at Amber Ridge versus a CMS national Medicare telehealth benchmark

**Date:** 2026-12-13 (America/New_York) · **Skills:** SQL (patient-level shares with `COUNT(DISTINCT CASE …)`, quarter labels from `strftime`, `UNION ALL` for a both-years total, a `VALUES` benchmark table joined on period, `CASE` age-band mapping with `SUM` across CMS age bands, `RANK() OVER (PARTITION BY year)` by clinic, data checks with `NOT EXISTS`), joining synthetic clinic data to a public CMS file, pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Quarterly telehealth shares at Amber Ridge against CMS, annual comparison, and rural versus urban patient shares](chart.png)

## Business question

Virtual visits are now a normal part of primary care, and leaders want to know how their telehealth use compares with a national benchmark. **Is Amber Ridge Health's telehealth use above or below the national Medicare rate published by CMS, and is it moving the same way?**

**Definitions:** A **telehealth (virtual) visit** is a completed appointment with modality `video` or `audio`. **Visit share** = virtual completed visits ÷ completed visits, the number operations teams usually track. **Patient share** = patients with at least one virtual completed visit in the period ÷ patients with at least one completed visit in the period. The **CMS benchmark** is the public [CMS Medicare Telehealth Trends](https://data.cms.gov/summary-statistics-on-use-and-payments/medicare-medicaid-service-type-reports/medicare-telehealth-trends) national figure: beneficiaries with at least one telehealth service ÷ beneficiaries with at least one telehealth-eligible service. CMS counts people, so the patient share is the closest comparison.

## Approach

1. Use `fact_appointment` and `dim_patient` (plus `dim_payer` and `dim_clinic`) in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check modalities and patient links.
2. Take the national rows of the CMS file (release `TMEDTREND_PUBLIC_260914.csv`) and store the subset in [`shared/public/cms_medicare_telehealth_national.csv`](../../shared/public/cms_medicare_telehealth_national.csv), with the source and extract rules in [`shared/public/README.md`](../../shared/public/README.md). The 2024–2025 rows used here are copied into a `VALUES` table in [`query.sql`](query.sql) so every query runs on its own; the notebook checks that they match the CSV.
3. Compute visit and patient shares by year, quarter, payer, clinic, age group and rurality, and join each period to the CMS national figure for the same period.
4. In the notebook, rebuild the yearly shares from raw rows in pandas (they match the SQL) and draw the chart.

## Results

The data is clean: **49,538** appointments, **37,192** completed, **0** unexpected modalities and **0** appointments without a patient record. **7,888** patients had at least one completed visit.

**About 3 in 10 completed visits are virtual, but more than half of patients used telehealth at least once in a year.**

| Year | Completed visits | Virtual visits | Visit share | Patients | Patients with a virtual visit | Patient share |
|---|---:|---:|---:|---:|---:|---:|
| 2024 | 18,456 | 5,153 | 27.9% | 7,046 | 3,741 | **53.1%** |
| 2025 | 18,736 | 5,949 | 31.8% | 7,131 | 4,110 | **57.6%** |

Most telehealth users mix visit types: a patient who used telehealth had **1.38** virtual visits in 2024 and **1.45** in 2025, and only **18.0%** (2024) and **20.6%** (2025) of them had virtual visits only. That is why the patient share is much higher than the visit share.

**Compared like for like, on patients in a year, Amber Ridge is more than twice the CMS national rate, and the gap grew.**

| Year | Amber Ridge visit share | Amber Ridge patient share | CMS national annual | Gap (pts) | Patient share ÷ CMS |
|---|---:|---:|---:|---:|---:|
| 2024 | 27.9% | 53.1% | 24.7% | 28.4 | 2.15x |
| 2025 | 31.8% | 57.6% | 23.3% | 34.4 | 2.48x |

Amber Ridge's patient share rose **4.5** points while the CMS rate fell **1.4** points. Amber Ridge patients with Medicare fee-for-service, the group closest to the CMS population, look the same: **54.5%** in 2024 and **57.6%** in 2025.

**By quarter, the Amber Ridge patient share rose from 32.2% to 38.7%, while the CMS quarterly rate slipped from 13.8% to 10.8%.**

| Quarter | Completed visits | Amber Ridge visit share | Patients | Amber Ridge patient share | CMS national quarterly | Gap (pts) |
|---|---:|---:|---:|---:|---:|---:|
| 2024-Q1 | 4,831 | 26.1% | 3,570 | 32.2% | 13.8% | 18.4 |
| 2024-Q2 | 4,790 | 27.1% | 3,507 | 34.2% | 12.6% | 21.6 |
| 2024-Q3 | 4,166 | 28.7% | 3,194 | 34.8% | 13.2% | 21.6 |
| 2024-Q4 | 4,669 | 30.0% | 3,525 | 36.4% | 13.3% | 23.1 |
| 2025-Q1 | 4,777 | 30.6% | 3,537 | 37.5% | 13.6% | 23.9 |
| 2025-Q2 | 5,011 | 31.3% | 3,677 | 38.5% | 12.6% | 25.9 |
| 2025-Q3 | 4,329 | 32.9% | 3,293 | 39.1% | 12.9% | 26.2 |
| 2025-Q4 | 4,619 | 32.4% | 3,467 | 38.7% | 10.8% | 27.9 |

Quarterly rates are lower than annual rates on both sides because a quarter gives a patient less time to have a virtual visit. The comparison is fair only within the same period length.

**The rural pattern runs the other way.** In CMS, rural beneficiaries use telehealth less than urban ones. At Amber Ridge, rural patients are more likely to have had a virtual visit.

| Year | Patients | Amber Ridge visit share | Amber Ridge patient share | CMS national annual |
|---|---|---:|---:|---:|
| 2024 | Rural | 28.5% | 61.3% | 19.0% |
| 2024 | Urban | 27.6% | 49.9% | 26.4% |
| 2025 | Rural | 31.7% | 64.2% | 18.4% |
| 2025 | Urban | 31.8% | 55.0% | 24.7% |

**By age, Amber Ridge is flat while CMS is not.** In 2025, the Amber Ridge patient share was 57.4% under 65, 57.0% at 65–74 and 60.0% at 75+. The CMS 2025 rates were 35.9%, 21.5% and 22.6%: nationally, beneficiaries under 65 (mostly people with disabilities) use telehealth most.

| Year | Age group | Completed visits | Amber Ridge visit share | Patients | Amber Ridge patient share | CMS national annual |
|---|---|---:|---:|---:|---:|---:|
| 2024 | Under 65 | 12,847 | 27.9% | 4,892 | 53.2% | 36.2% |
| 2024 | 65–74 | 3,432 | 27.5% | 1,314 | 52.9% | 22.9% |
| 2024 | 75+ | 2,177 | 28.5% | 840 | 53.0% | 24.0% |
| 2025 | Under 65 | 12,896 | 31.5% | 4,901 | 57.4% | 35.9% |
| 2025 | 65–74 | 3,479 | 32.1% | 1,352 | 57.0% | 21.5% |
| 2025 | 75+ | 2,361 | 32.8% | 878 | 60.0% | 22.6% |

**Payers and clinics are close together.** In 2025, visit shares by payer ran from 30.7% (Medicare FFS) to 33.0% (Self-pay). By clinic, C05 Brookfield had the highest visit share in both years (30.8% and 34.2%), and every clinic rose from 2024 to 2025.

| Year | Clinic | Geography | Completed visits | Visit share | Patient share | Rank |
|---|---|---|---:|---:|---:|---:|
| 2025 | C05 Brookfield Medical Group | Urban | 2,851 | 34.2% | 50.5% | 1 |
| 2025 | C01 Maple Street Primary Care | Urban | 3,419 | 32.8% | 48.3% | 2 |
| 2025 | C06 Pine Ridge Clinic | Rural | 2,931 | 31.2% | 56.9% | 3 |
| 2025 | C03 Cedar Hollow Clinic | Rural | 3,044 | 31.1% | 50.8% | 4 |
| 2025 | C02 Oakridge Family Medicine | Suburban | 3,200 | 31.0% | 49.4% | 5 |
| 2025 | C04 Lakeside Family Practice | Suburban | 3,291 | 30.4% | 48.2% | 6 |

(Caveats: the Amber Ridge data is synthetic, and its telehealth use is set by the generator, so the level is not a real clinic's performance. The CMS measure covers all Medicare services on its telehealth list, not only primary care, and all of a beneficiary's care, not one health system. The method — matching the period length and counting patients, not visits — carries over to real data.)

## Takeaway for a primary-care operations manager

1. **Report telehealth two ways, and say which one.** The visit share (31.8% in 2025) and the patient share (57.6%) answer different questions: how much capacity is virtual, and how many patients rely on a virtual option. Only the patient share compares with CMS.
2. **Match the period before benchmarking.** CMS quarterly rates (about 11%–14%) are roughly half its annual rates (23%–25%). Comparing a quarterly clinic figure with an annual benchmark, or the reverse, gives the wrong answer.
3. **Keep virtual access for rural patients.** At Amber Ridge, 64.2% of rural patients had a virtual visit in 2025, against 55.0% of urban patients, while nationally rural Medicare use is lower. Audio-only and video slots at the rural clinics (C03, C06) are reaching patients; Day 020 looks at how.
