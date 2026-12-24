# Backlog

Forty-five concrete day topics. Days 001–030 are done; Days 031–045 are queued. Each remaining line is one small, complete exercise that should take well under a day and still produce a real finding. Data sources point at tables in [`shared/clinic.db`](shared/clinic.db) unless a public CMS file is named.

Check a line off when the day folder is added and the root README index is updated.

- [x] **Day 001.** Monthly clinic no-show rate and trend by visit type. Data: synthetic `fact_appointment`.
- [x] **Day 002.** Access: share of visits booked more than 14 days out, by clinic and modality. Data: synthetic `fact_appointment`.
- [x] **Day 003.** No-show rate by lead-time band and payer. Data: synthetic `fact_appointment`, `dim_payer`.
- [x] **Day 004.** Clinic outlier: which site's no-show rate stays above the network, month after month (z-score / window functions). Data: synthetic `fact_appointment`.
- [x] **Day 005.** Data-quality audit of an appointment extract: duplicates, null clinics, reversed dates, mixed labels. Data: synthetic `raw_appointment_extract`.
- [x] **Day 006.** Claim denial rate by payer and denial reason. Data: synthetic `fact_claim`, `dim_payer`.
- [x] **Day 007.** Accounts receivable aging: share of unpaid balances older than 120 days. Data: synthetic `fact_claim`.
- [x] **Day 008.** 30-day all-cause readmission rate by principal condition (computed from stay dates, not a pre-flag). Data: synthetic `fact_inpatient_stay`.
- [x] **Day 009.** Heart-failure readmissions: observed rate vs a simple age-band expected rate. Data: synthetic `fact_inpatient_stay`, `dim_patient`.
- [x] **Day 010.** ED door-to-provider time and left-without-being-seen rate by hour of day. Data: synthetic `fact_ed_visit`.
- [x] **Day 011.** ED arrival heatmap (weekday × hour) and a staffing implication for the peak cells. Data: synthetic `fact_ed_visit`.
- [x] **Day 012.** A simple 14-day forecast of ED arrivals from the recent daily trend. Data: synthetic `fact_ed_visit`.
- [x] **Day 013.** Late and missed medication administration rate by night vs day shift (Willow-style pharmacy operations; not Epic's schema). Data: synthetic `fact_medication_admin`.
- [x] **Day 014.** High-alert medication orders and cancellation rate vs other drug classes. Data: synthetic `fact_medication_order`, `dim_drug`.
- [x] **Day 015.** Generic substitution opportunity: brand vs generic share and estimated cost difference for the same drug class. Data: synthetic `fact_medication_order`, `dim_drug`.
- [x] **Day 016.** Opioid ordering rate by attending specialty during inpatient stays. Data: synthetic `fact_medication_order`, `fact_inpatient_stay`, `dim_provider`.
- [x] **Day 017.** Patient retention: share of patients with a return primary-care visit within 12 months of an index visit. Data: synthetic `fact_appointment`.
- [x] **Day 018.** New-to-established: time from first completed visit to the third visit (window `LAG` / `LEAD`). Data: synthetic `fact_appointment`.
- [x] **Day 019.** Telehealth share at Amber Ridge vs a CMS national Medicare telehealth benchmark. Data: synthetic `fact_appointment` plus public CMS Medicare Telehealth Trends.
- [x] **Day 020.** Audio-only use and in-person versus virtual mix by rurality and age band. Data: synthetic `fact_appointment`, `dim_patient`.
- [x] **Day 021.** Influenza immunization rate among eligible patients, two seasons (CMS-style logic, not an official CMS spec). Data: synthetic `fact_quality_event`, `dim_patient`.
- [x] **Day 022.** Provider productivity: completed visits versus weekday session capacity. Data: synthetic `fact_appointment`, `fact_provider_session`.
- [x] **Day 023.** Diabetes A1C monitoring: share of patients with diabetes who have a result in the calendar year. Data: synthetic `fact_quality_event`, `dim_patient`.
- [x] **Day 024.** Python cleaning notebook: standardize status and modality labels, repair date order, quarantine bad rows. Data: synthetic `raw_appointment_extract`.
- [x] **Day 025.** Loose duplicate-patient check: same home clinic, age band, and tightly clustered visit dates. Data: synthetic `dim_patient`, `fact_appointment`.
- [x] **Day 026.** Window-function drill: 3-month running no-show average and monthly clinic rank. Data: synthetic `fact_appointment`.
- [x] **Day 027.** Days from inpatient discharge to first primary-care follow-up, by condition and disposition. Data: synthetic `fact_inpatient_stay`, `fact_appointment`.
- [x] **Day 028.** Denial rework queue: unpaid denials with recoverable reasons (coding, authorization) vs low-yield reasons. Data: synthetic `fact_claim`.
- [x] **Day 029.** Inpatient pharmacy spend concentration: top drug classes as a share of estimated medication cost (Willow-style; not Epic's schema). Data: synthetic `fact_medication_order`.
- [x] **Day 030.** Year-in-review executive brief: eight KPIs, one chart pack, three recommended actions. Data: the shared synthetic tables used across earlier days.
- [ ] **Day 031.** Inpatient length of stay (LOS) by principal condition and discharge disposition, including long-stay outliers. Data: synthetic `fact_inpatient_stay`.
- [ ] **Day 032.** ED throughput funnel: door-to-triage, triage-to-provider, and total ED length of stay by acuity level. Data: synthetic `fact_ed_visit`.
- [ ] **Day 033.** ED boarding and admission conversion: admission rate and ED length of stay for admitted vs discharged patients by chief complaint group. Data: synthetic `fact_ed_visit`.
- [ ] **Day 034.** Revenue cycle speed: payer payment turnaround (`days_to_payment`) and net collection ratio (`paid_amount / billed_amount`) by payer and claim type. Data: synthetic `fact_claim`, `dim_payer`.
- [ ] **Day 035.** Chronic-condition multimorbidity burden: patient count, outpatient utilization, and inpatient admission rate by chronic-condition count. Data: synthetic `dim_patient`, `fact_appointment`, `fact_inpatient_stay`.
- [ ] **Day 036.** Medication administration timeliness by route and drug class: late and missed dose rates for IV vs oral and high-alert vs standard drugs (Willow-style pharmacy ops; not Epic's schema). Data: synthetic `fact_medication_admin`, `fact_medication_order`, `dim_drug`.
- [ ] **Day 037.** Outpatient appointment cancellation patterns: cancellation rate by lead-time band, weekday, and visit type vs no-shows. Data: synthetic `fact_appointment`, `dim_date`.
- [ ] **Day 038.** Provider panel and access balance: completed visit volume, no-show rate, and virtual visit share by provider credential and specialty. Data: synthetic `fact_appointment`, `dim_provider`.
- [ ] **Day 039.** High-utilizer ED cohort: share of total ED visits driven by frequent visitors (3+ visits) and their top chief complaints and dispositions. Data: synthetic `fact_ed_visit`, `dim_patient`.
- [ ] **Day 040.** Inpatient discharge day-of-week patterns: weekend vs weekday discharges, LOS differences, and 30-day readmission rates by discharge weekday. Data: synthetic `fact_inpatient_stay`, `dim_date`.
- [ ] **Day 041.** Unbilled or unlinked clinical encounters audit: reconciling completed outpatient visits and inpatient stays against `fact_claim` to size potential revenue leakage. Data: synthetic `fact_appointment`, `fact_inpatient_stay`, `fact_claim`.
- [ ] **Day 042.** Post-ED primary care follow-up: share of discharged ED patients seen in primary care within 7 and 14 days, by rurality and payer. Data: synthetic `fact_ed_visit`, `fact_appointment`, `dim_patient`, `dim_payer`.
- [ ] **Day 043.** High-alert medication administration timing risk: distribution of `minutes_from_schedule` and early/late tail risk for high-alert vs non-high-alert inpatient orders (Willow-style; not Epic's schema). Data: synthetic `fact_medication_admin`, `fact_medication_order`.
- [ ] **Day 044.** Quality measure equity gap: comparing diabetes A1C monitoring and flu immunization rates jointly across payer, rurality, and chronic-condition count. Data: synthetic `fact_quality_event`, `dim_patient`, `dim_payer`.
- [ ] **Day 045.** Clinic capacity and demand mismatch: weekday booking and completed-visit profile vs `fact_provider_session` slot capacity by day of week and clinic. Data: synthetic `fact_appointment`, `fact_provider_session`, `dim_date`.
