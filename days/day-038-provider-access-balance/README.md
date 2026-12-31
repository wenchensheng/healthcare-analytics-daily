# Day 038 — Provider panel and access balance

**Date:** 2026-12-31 (America/New_York) · **Skills:** SQL (joins, CTEs, conditional aggregation, distinct counts, window shares, clinic-adjusted expected counts, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Completed visits, no-show rate, and virtual visit share for individual providers by specialty and credential](chart.png)

## Business question

A clinic manager needs to know whether physicians and nurse practitioners carry similar workloads and give patients similar access. **Is completed outpatient care evenly distributed across provider credentials and specialties, and do no-show rates or virtual visit shares differ between those groups?**

[Day 022](../day-022-provider-visits-vs-session-capacity/) measured provider productivity against session capacity. This day compares volume, attendance, and virtual access side by side.

**Definitions.** One row of `fact_appointment` is one scheduled outpatient appointment. `dim_provider` records each provider's clinic, specialty, and credential: physician (MD) or nurse practitioner (NP).

- **Completed visits per provider** = completed appointments ÷ providers with outpatient appointments in the group, over the full period shown.
- **Patients seen** = distinct patients with at least one completed visit in the group. This is an observed count, not an assigned patient panel; patients can appear in several groups.
- **Completed visits per daily slot** = completed appointments ÷ the sum of `daily_slot_capacity` across the group's providers. For example, a group with 36 daily slots recorded across six providers divides its completed visits by 36. This puts groups with different master capacity on the same scale; it is not a percentage of all available slots.
- **No-show rate** = no-shows ÷ (completed + no-shows), the definition used elsewhere in this series. Cancellations are excluded from this rate.
- **Virtual visit share** = completed video and audio visits ÷ all completed visits, as in [Day 019](../day-019-telehealth-share-vs-cms-benchmark/).

## Approach

1. **Data check first:** all **49,538** appointments have unique IDs and join to one provider, and every appointment's clinic matches the provider's clinic. Statuses, modalities, and provider attributes are valid. `dim_provider` has **38** providers: **24** have outpatient appointments and **14** (Hospital Medicine and Emergency Medicine) have none and record zero daily slots. Every appointment is kept; the 14 non-outpatient providers are left out of the per-provider denominators.
2. Tables: `fact_appointment` and `dim_provider`, both synthetic, January 2024–December 2025.
3. Calculate completed volume, patients seen, no-shows, and virtual visits by credential, by specialty, and by the two combined. All NPs are in Family Medicine, so the within-Family Medicine comparison is the like-for-like credential comparison.
4. Check individual providers and clinics. Each of the six clinics has one provider from each of the four specialty-credential groups. Compare observed no-shows with the number expected from each group's clinic mix, and compare 2024 with 2025.
5. In the notebook, recompute the SQL results in pandas, add 95% Wilson intervals, and run permutation tests (2,000 repetitions) for no-show rates and virtual visit shares.

## Results

The 24 outpatient providers completed **37,192** of **49,538** appointments for **7,888** distinct patients, an average of **1,549.7** completed visits per provider over two years. There were **7,898** no-shows (**17.5%**) and **4,448** cancellations. Of completed visits, **11,102** were virtual (**29.9%**): 7,574 by video (20.4%) and 3,528 by audio (9.5%).

### Credential

| Credential | Providers | Completed visits | Completed per provider | Completed per daily slot | Patients seen | No-show rate (95% CI) | Virtual share (95% CI) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Physician (MD) | 18 | 28,911 | 1,606.2 | 283.4 | 7,727 | 17.3% (16.9–17.7) | 29.6% (29.1–30.2) |
| Nurse practitioner (NP) | 6 | 8,281 | 1,380.2 | 276.0 | 5,067 | 18.1% (17.4–18.9) | 30.6% (29.6–31.6) |

Physicians averaged **1,606.2** completed visits each, and nurse practitioners **1,380.2**. No-show rates were 17.3% for physicians and 18.1% for NPs; virtual shares were 29.6% and 30.6%. The two credentials' confidence intervals overlap for both rates.

### Specialty

| Specialty | Providers | Completed visits | Completed per provider | Completed per daily slot | Patients seen | No-show rate (95% CI) | Virtual share (95% CI) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Family Medicine | 12 | 18,535 | 1,544.6 | 280.8 | 7,094 | 17.6% (17.1–18.1) | 29.9% (29.3–30.6) |
| Internal Medicine | 6 | 10,244 | 1,707.3 | 284.6 | 5,665 | 17.6% (17.0–18.3) | 29.9% (29.0–30.8) |
| Pediatrics | 6 | 8,413 | 1,402.2 | 280.4 | 5,142 | 17.2% (16.5–17.9) | 29.7% (28.7–30.7) |

Family Medicine has half of the outpatient providers (12 of 24) and nearly half of completed visits (**49.8%**). Per provider, Internal Medicine completed the most visits (**1,707.3**) and Pediatrics the fewest (**1,402.2**). Across specialties, no-show rates are between 17.2% and 17.6%, and virtual shares are between 29.7% and 29.9%.

### Specialty and credential together

| Specialty and credential | Providers | Completed visits | Completed per provider | Completed per daily slot | Patients seen | No-show rate (95% CI) | Virtual share (95% CI) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Family Medicine - MD | 6 | 10,254 | 1,709.0 | 284.8 | 5,690 | 17.2% (16.5–17.8) | 29.4% (28.5–30.3) |
| Family Medicine - NP | 6 | 8,281 | 1,380.2 | 276.0 | 5,067 | 18.1% (17.4–18.9) | 30.6% (29.6–31.6) |
| Internal Medicine - MD | 6 | 10,244 | 1,707.3 | 284.6 | 5,665 | 17.6% (17.0–18.3) | 29.9% (29.0–30.8) |
| Pediatrics - MD | 6 | 8,413 | 1,402.2 | 280.4 | 5,142 | 17.2% (16.5–17.9) | 29.7% (28.7–30.7) |

Within Family Medicine, physicians completed **1,709.0** visits each and NPs **1,380.2**, a difference of **328.8** visits per provider. NPs completed **19.2%** fewer visits. Family Medicine physicians and Internal Medicine physicians each have 6 daily slots recorded, while NPs and pediatricians have 5. Per recorded daily slot, Family Medicine physicians completed **284.8** visits and NPs **276.0**, so the gap narrows to **3.1%**.

Family Medicine NPs have the highest no-show rate of the four groups (**18.1%**, against 17.2% for Family Medicine physicians) and the highest virtual share (**30.6%**, against 29.4%). None of the permutation tests for credential, specialty, the four groups, or the two Family Medicine credentials found a difference in no-show rates or virtual shares at the 0.05 level. The smallest of these p-values was Family Medicine physicians versus NPs for no-shows (p = 0.054). This does not prove the groups are identical, but the observed differences are small.

### Patients overlap across providers

Of the **7,888** patients with a completed visit, **7,151** (**90.7%**) were seen by more than one provider and **737** by only one. There are **24,005** distinct provider-patient pairs, or **3.04** providers per patient on average. Adding together the patient counts of individual providers would therefore count many patients more than once.

### Clinics and individual providers

| Clinic | Completed visits | Completed per provider | No-shows | No-show rate (95% CI) | Virtual share | Video share | Audio share |
|---|---:|---:|---:|---:|---:|---:|---:|
| C01 | 6,756 | 1,689.0 | 1,265 | 15.8% (15.0–16.6) | 29.8% | 22.2% | 7.5% |
| C02 | 6,438 | 1,609.5 | 1,154 | 15.2% (14.4–16.0) | 29.1% | 21.4% | 7.7% |
| C03 | 6,057 | 1,514.3 | 1,172 | 16.2% (15.4–17.1) | 29.5% | 16.9% | 12.6% |
| C04 | 6,502 | 1,625.5 | 1,269 | 16.3% (15.5–17.2) | 28.8% | 20.8% | 7.9% |
| C05 | 5,574 | 1,393.5 | 1,930 | 25.7% (24.7–26.7) | 32.5% | 24.3% | 8.3% |
| C06 | 5,865 | 1,466.3 | 1,108 | 15.9% (15.1–16.8) | 29.8% | 16.4% | 13.4% |

**C05** stands out with a no-show rate of **25.7%**, compared with **15.9%** at the other five clinics combined. C05 delivered 15.0% of completed visits but had **24.4%** of no-shows (**1,930**). Permutation testing across the six clinics shows that no-show rates differ more than chance would explain (p < 0.001).

| Specialty and credential | C05 no-show rate | Other five clinics no-show rate | C05 virtual share | Other five clinics virtual share |
|---|---:|---:|---:|---:|
| Family Medicine - MD | 25.6% | 15.5% | 30.3% | 29.3% |
| Family Medicine - NP | 26.7% | 16.4% | 33.4% | 30.1% |
| Internal Medicine - MD | 26.3% | 15.9% | 34.3% | 29.1% |
| Pediatrics - MD | 24.1% | 15.8% | 32.3% | 29.2% |

All four C05 providers have no-show rates between **24.1%** and **26.7%**. The other 20 providers are between **14.8%** and **17.0%**. C05 also has the highest overall virtual share (32.5%).

If C05 had the other clinics' no-show rate, its completed and no-show appointments would include about **1,191.5** no-shows instead of 1,930. The difference is about **738.5** appointments.

| Specialty and credential | No-shows | Expected no-shows from clinic mix | Observed / expected |
|---|---:|---:|---:|
| Family Medicine - MD | 2,123 | 2,167.0 | 0.98 |
| Family Medicine - NP | 1,835 | 1,774.5 | 1.03 |
| Internal Medicine - MD | 2,193 | 2,174.2 | 1.01 |
| Pediatrics - MD | 1,747 | 1,782.3 | 0.98 |

After accounting for clinic mix, each provider group's observed no-shows remain within 3% of expected (ratios from 0.98 to 1.03). Every group has one provider at each clinic, so clinic mix changes little between groups.

### Modality and year

| Modality | Appointments | Completed visits | No-shows | No-show rate (95% CI) | Share of no-shows |
|---|---:|---:|---:|---:|---:|
| In person | 36,005 | 26,090 | 6,618 | 20.2% (19.8–20.7) | 83.8% |
| Video | 9,289 | 7,574 | 941 | 11.1% (10.4–11.7) | 11.9% |
| Audio | 4,244 | 3,528 | 339 | 8.8% (7.9–9.7) | 4.3% |

No-show rates differ much more by modality than by provider group: **20.2%** for in-person appointments, **11.1%** for video, and **8.8%** for audio. In-person appointments account for 83.8% of no-shows.

| Year | Specialty and credential | Completed visits | Completed per provider | No-show rate | Virtual share |
|---|---:|---:|---:|---:|---:|
| 2024 | Family Medicine - MD | 5,050 | 841.7 | 17.8% | 26.7% |
| 2024 | Family Medicine - NP | 4,112 | 685.3 | 18.7% | 27.8% |
| 2024 | Internal Medicine - MD | 5,075 | 845.8 | 18.3% | 28.7% |
| 2024 | Pediatrics - MD | 4,219 | 703.2 | 17.4% | 28.6% |
| 2025 | Family Medicine - MD | 5,204 | 867.3 | 16.5% | 32.1% |
| 2025 | Family Medicine - NP | 4,169 | 694.8 | 17.6% | 33.3% |
| 2025 | Internal Medicine - MD | 5,169 | 861.5 | 16.9% | 31.0% |
| 2025 | Pediatrics - MD | 4,194 | 699.0 | 17.0% | 30.8% |

From 2024 to 2025, no-show rates decreased and virtual shares increased in all four provider groups. Completed visits increased in three groups and fell slightly for pediatricians, from 4,219 to 4,194. In both years, Family Medicine and Internal Medicine physicians completed more visits per provider than Family Medicine NPs and pediatricians, and Family Medicine NPs had the highest no-show rate.

## Takeaway for a clinic or health-system manager

1. **Compare workloads with the provider's recorded slots.** Raw visit counts make NPs and pediatricians look much less busy. Before moving patients between providers, reconcile the provider master's daily slots with the sessions actually offered; [Day 022](../day-022-provider-visits-vs-session-capacity/) found that these two capacity sources disagree.
2. **Focus no-show improvement on C05 rather than on a credential or specialty.** High no-show rates affect every provider at C05. Start with clinic-level reminders, transportation, and rebooking support, and measure whether the gap closes before extending changes to all NPs or to a whole specialty.
3. **Use a defined panel to balance access.** Because 90.7% of patients saw more than one provider, define an assigned panel before deciding who needs more capacity. Virtual shares are similar across specialties, but C03 and C06 use more audio and less video than the other clinics; ask those patients whether video is practical for them. The lower no-show rates for virtual appointments support testing voluntary virtual options, rather than assuming that switching visits would cause fewer no-shows.

## Limits

- The data are synthetic. There is no assigned panel, wait time, or measure of unmet demand, so completed visits are only a partial view of access.
- All NPs are in Family Medicine, and each of the four provider groups has only six providers.
- Daily slot capacity comes from the provider master and conflicts with the session template used in Day 022. The normalized volume is therefore only a sensitivity check.
- C05 was singled out after seeing that it had the highest no-show rate. The estimated excess no-shows is a descriptive comparison, not a forecast of recovered visits.
- Confidence intervals and tests treat appointments as independent, although patients and providers repeat many times. Several tests were run.
- Associations only: patients choose or are directed to different providers and modalities, which may explain part of the differences.
