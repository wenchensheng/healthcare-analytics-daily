# Healthcare Analytics Daily

[![CI](https://github.com/wenchensheng/healthcare-analytics-daily/actions/workflows/ci.yml/badge.svg)](https://github.com/wenchensheng/healthcare-analytics-daily/actions/workflows/ci.yml)

A series of small, complete healthcare analytics exercises — one per day — written so they render on GitHub with nothing to install. Each day answers a realistic operations or quality question with SQL and Python, using the same synthetic clinic database.

Chensheng Wen is an Epic-certified (Cogito, Clarity, Caboodle) BI Specialist targeting healthcare data analyst, BI analyst, and Epic analyst roles, working in SQL, Python, Jupyter, and Tableau.

The latest entry is **[Day 034: Payer payment speed and net collection ratio](days/day-034-payer-payment-speed-and-collection/)**.

## Days

| Day | Date added | Title | Skills | Link |
|---:|---|---|---|---|
| 001 | 2026-11-25 | Monthly clinic no-show rate by visit type | SQL window functions, Python, Matplotlib | [day-001-monthly-no-show-by-visit-type](days/day-001-monthly-no-show-by-visit-type/) |
| 002 | 2026-11-26 | Share of visits booked more than 14 days out, by clinic and modality | SQL CASE and joins, ROW_NUMBER percentiles, Python, Matplotlib | [day-002-long-lead-bookings-by-clinic-modality](days/day-002-long-lead-bookings-by-clinic-modality/) |
| 003 | 2026-11-27 | No-show rate by lead-time band and payer | SQL CASE bands and joins, ROW_NUMBER, indirect standardization, Python, Matplotlib | [day-003-no-show-by-lead-time-and-payer](days/day-003-no-show-by-lead-time-and-payer/) |
| 004 | 2026-11-28 | Clinic outlier: which site's no-show rate stays above the network, month after month | SQL window functions (SUM OVER, RANK, ROW_NUMBER gaps-and-islands), two-proportion z-scores, indirect standardization, Python, Matplotlib | [day-004-clinic-no-show-outlier-z-score](days/day-004-clinic-no-show-outlier-z-score/) |
| 005 | 2026-11-29 | Data-quality audit of an appointment extract: duplicates, null clinics, reversed dates, mixed labels | SQL data-quality checks (ROW_NUMBER de-duplication, CASE label mapping, julianday cross-field checks), source reconciliation, pandas, Matplotlib | [day-005-appointment-extract-data-quality-audit](days/day-005-appointment-extract-data-quality-audit/) |
| 006 | 2026-11-30 | Claim denial rate by payer and denial reason | SQL CASE rates, window shares (SUM OVER, RANK), MATERIALIZED CTE joins, indirect standardization, pandas cross-check, Matplotlib | [day-006-claim-denial-rate-by-payer-and-reason](days/day-006-claim-denial-rate-by-payer-and-reason/) |
| 007 | 2026-12-01 | Accounts receivable aging: share of unpaid balances older than 120 days | SQL CASE aging buckets, running shares (SUM OVER ORDER BY), RANK, julianday data checks, pandas cross-check, Matplotlib | [day-007-ar-aging-over-120-days](days/day-007-ar-aging-over-120-days/) |
| 008 | 2026-12-02 | 30-day all-cause readmission rate by principal condition | SQL self-join date windows (julianday, date()), ROW_NUMBER, LAG overlap checks, RANK, running shares, pandas cross-check, Wilson intervals, Matplotlib | [day-008-readmission-30-day-by-condition](days/day-008-readmission-30-day-by-condition/) |
| 009 | 2026-12-03 | Heart-failure readmissions: observed rate vs a simple age-band expected rate | SQL EXISTS date windows, indirect standardization (O/E), UNION ALL sensitivity tables, pandas cross-check, Poisson (Byar) intervals, Matplotlib | [day-009-heart-failure-readmission-observed-vs-expected](days/day-009-heart-failure-readmission-observed-vs-expected/) |
| 010 | 2026-12-04 | ED door-to-provider time and left-without-being-seen rate by hour of day | SQL hour bucketing (strftime), median and p90 from window functions, CASE day parts, acuity standardization, pandas cross-check, Wilson intervals, Matplotlib | [day-010-ed-door-to-provider-and-lwbs-by-hour](days/day-010-ed-door-to-provider-and-lwbs-by-hour/) |
| 011 | 2026-12-05 | ED arrival heatmap (weekday × hour) and a staffing implication for the peak cells | SQL recursive calendar CTE, weekday × hour grid (strftime, CROSS JOIN), RANK and window medians, VALUES scenario tables, pandas cross-check, Poisson (Byar) intervals, Matplotlib heatmap | [day-011-ed-arrival-heatmap-weekday-hour](days/day-011-ed-arrival-heatmap-weekday-hour/) |
| 012 | 2026-12-06 | A simple 14-day forecast of ED arrivals from the recent daily trend | SQL recursive calendar CTE, window moving averages, rolling-origin backtest, least-squares slope, nearest-rank percentiles, MAE/MAPE, pandas cross-check, empirical intervals, Matplotlib | [day-012-ed-arrivals-14-day-forecast](days/day-012-ed-arrivals-14-day-forecast/) |
| 013 | 2026-12-07 | Late and missed medication administration rate by night vs day shift | SQL hour bucketing (strftime), CASE shift mapping, UNION ALL shift schemes and segment tables, window shares, RANK, median and p90 from ROW_NUMBER, excess-vs-reference counts, pandas cross-check, Wilson intervals, Matplotlib | [day-013-late-missed-medication-admin-by-shift](days/day-013-late-missed-medication-admin-by-shift/) |
| 014 | 2026-12-08 | High-alert medication orders and cancellation rate vs other drug classes | SQL joins to a drug dimension, CASE status rates, UNION ALL segment tables, window shares and ratios, RANK, medians from ROW_NUMBER, excess-vs-reference counts, pandas cross-check, Wilson intervals, Matplotlib | [day-014-high-alert-order-cancellation-rate](days/day-014-high-alert-order-cancellation-rate/) |
| 015 | 2026-12-09 | Generic substitution opportunity: brand vs generic share and estimated cost difference | SQL joins to a drug dimension, REPLACE string keys to pair brand and generic products, conditional aggregation, HAVING, units-weighted prices, window shares, RANK, VALUES scenario tables, pandas cross-check, Wilson intervals, Matplotlib | [day-015-generic-substitution-opportunity](days/day-015-generic-substitution-opportunity/) |
| 016 | 2026-12-10 | Opioid ordering rate by attending specialty during inpatient stays | SQL three-table joins to a provider directory, LEFT JOIN from the dimension, MAX(CASE) stay flags, indirect standardization (O/E), funnel z-scores (SQRT), window shares, RANK, pandas cross-check, Wilson intervals, Matplotlib | [day-016-opioid-ordering-by-attending-specialty](days/day-016-opioid-ordering-by-attending-specialty/) |
| 017 | 2026-12-11 | Patient retention: return primary-care visit within 12 months of an index visit | SQL ROW_NUMBER index visits, julianday and date() 365-day windows, LEFT JOIN follow-up, CASE outcome classes, medians and quartiles from ROW_NUMBER, VALUES day grid with CROSS JOIN, UNION ALL segment tables, window shares, RANK, pandas cross-check, Wilson intervals, Matplotlib | [day-017-primary-care-12-month-return-rate](days/day-017-primary-care-12-month-return-rate/) |
| 018 | 2026-12-12 | New-to-established: time from first completed visit to the third visit | SQL LEAD for 2nd and 3rd visit dates, LAG gaps between visits, named WINDOW clause, ROW_NUMBER same-day dedupe, six-month look-back cohort, 365-day windows, CASE stage classes, medians from ROW_NUMBER, VALUES day grid with CROSS JOIN, UNION ALL segment tables, RANK, pandas cross-check, Wilson intervals, Matplotlib | [day-018-new-patient-time-to-third-visit](days/day-018-new-patient-time-to-third-visit/) |
| 019 | 2026-12-13 | Telehealth share at Amber Ridge vs a CMS national Medicare telehealth benchmark | SQL patient-level shares with COUNT(DISTINCT CASE), strftime quarter labels, UNION ALL totals, VALUES benchmark table from a public CMS file joined on period, CASE age-band mapping, RANK by clinic and year, NOT EXISTS data checks, pandas cross-check, Matplotlib | [day-019-telehealth-share-vs-cms-benchmark](days/day-019-telehealth-share-vs-cms-benchmark/) |
| 020 | 2026-12-14 | Audio-only use and in-person versus virtual mix by rurality and age band | SQL conditional modality counts, shares of shares, CASE rurality grouping, COUNT(DISTINCT CASE) patient counts, RANK by clinic, AVG of a flag, concentration shares, Wilson intervals, pandas cross-check, Matplotlib | [day-020-audio-only-by-rurality-and-age](days/day-020-audio-only-by-rurality-and-age/) |
| 021 | 2026-12-15 | Influenza immunization rate among eligible patients, two seasons | SQL measure numerator/denominator logic, same-point season comparison with date cut-offs, VALUES month list with CROSS JOIN cumulative curve, patient self-join across seasons, CASE age ordering, RANK by clinic, gap-to-target counts, Wilson intervals, pandas pivot cross-check, Matplotlib | [day-021-flu-immunization-two-seasons](days/day-021-flu-immunization-two-seasons/) |
| 022 | 2026-12-16 | Provider productivity: completed visits versus weekday session capacity | SQL provider × calendar capacity grid from a weekday session template, LEFT JOIN with COALESCE for empty session days, conditional SUM status counts, utilization and fill ratios, RANK on template vs master capacity, running share with SUM OVER, peer no-show counterfactual with CROSS JOIN, NOT EXISTS data checks, pandas cross-check, Matplotlib | [day-022-provider-visits-vs-session-capacity](days/day-022-provider-visits-vs-session-capacity/) |
| 023 | 2026-12-17 | Diabetes A1C monitoring: share of patients with diabetes who have a result in the calendar year | SQL HEDIS/CMS-style denominator and numerator logic, patient self-join across years, LEFT JOIN to a visit rollup for missed opportunities, conditional SUM pivots, long-format UNION ALL segment table, result bands with windowed shares, CROSS JOIN month list with running SUM OVER, RANK by clinic, gap-to-goal counts, Wilson intervals, pandas cross-check, Matplotlib | [day-023-diabetes-a1c-monitoring](days/day-023-diabetes-a1c-monitoring/) |
| 024 | 2026-12-18 | Python cleaning notebook: standardize status and modality labels, repair date order, quarantine bad rows | SQL extract profiling (ROW_NUMBER duplicate flags, CASE label mapping, julianday cross-checks, defect overlaps, clinic defect rates), pandas cleaning pipeline with logged steps, label mapping, checked date swap, de-duplication after repair, multi-reason quarantine, checked recovery rules, source reconciliation, Matplotlib | [day-024-appointment-extract-cleaning](days/day-024-appointment-extract-cleaning/) |
| 025 | 2026-12-19 | Loose duplicate-patient check: same home clinic, age band, and tightly clustered visit dates | SQL patient-pair screening without identifiers (blocking on home clinic + age band, offsets CTE for the ±3-day visit window, pair-level COUNT(DISTINCT) same-day clinic and provider dates, conditional SUM funnel steps, LAG step retention, block-size summaries, ranked candidate list with ROW_NUMBER), low-memory pandas re-derivation, Jupyter, Matplotlib | [day-025-loose-duplicate-patient-check](days/day-025-loose-duplicate-patient-check/) |
| 026 | 2026-12-20 | Window-function drill: 3-month running no-show average and monthly clinic rank | SQL window functions (SUM/AVG OVER ROWS, RANK, ROW_NUMBER, LAG), volatility & rank-churn diagnostics, pandas cross-check, Matplotlib | [day-026-rolling-no-show-and-clinic-rank](days/day-026-rolling-no-show-and-clinic-rank/) |
| 027 | 2026-12-16 | Days from inpatient discharge to first primary-care follow-up, by condition and disposition | SQL (patient-level join from stays to later appointments, `MIN(CASE ...)` first-event dates, `julianday` day differences, right-censoring with full-window denominators, `ROW_NUMBER`, Kaplan-Meier curve built in SQL with a running product, medians), pandas cross-check, Jupyter, Matplotlib | [day-027-discharge-to-primary-care-followup](days/day-027-discharge-to-primary-care-followup/) |
| 028 | 2026-12-19 | Denial rework queue: unpaid denials with recoverable reasons (coding, authorization) vs low-yield reasons | SQL (`CASE` rework groups and priority tiers, conditional `SUM` by age band, window shares with `SUM() OVER`, running cumulative share, `ROW_NUMBER` queue ranking and top-N concentration, joins to the payer dimension), pandas cross-check, Jupyter, Matplotlib | [day-028-denial-rework-queue](days/day-028-denial-rework-queue/) |
| 029 | 2026-12-21 | Inpatient pharmacy spend concentration: top drug classes as a share of estimated medication cost | SQL (order-status filters, aggregation by drug class and product, `RANK()` by spend, running cumulative share with `SUM() OVER (ORDER BY ...)`, conditional `SUM` class shares by admitting condition, year splits, high-alert flags), Pareto analysis, pandas cross-check, Jupyter, Matplotlib | [day-029-inpatient-pharmacy-spend-concentration](days/day-029-inpatient-pharmacy-spend-concentration/) |
| 030 | 2026-12-22 | Year-in-review executive brief: eight KPIs, one chart pack, three recommended actions | SQL (eight KPI definitions rebuilt from earlier days in one CTE chain, conditional `SUM` year pivots, `UNION ALL` scorecard rows, 30-day readmission window with censoring, `CASE` shift bands from `strftime`, `CASE` direction rules), executive scorecard design, pandas cross-check, Jupyter, Matplotlib | [day-030-year-in-review-executive-brief](days/day-030-year-in-review-executive-brief/) |
| 031 | 2026-12-24 | Inpatient length of stay by principal condition and discharge disposition, with long-stay outliers | SQL (window-function median and 90th percentile by condition, condition-mix expected values, conditional `SUM` year splits, data checks), long-stay outlier rules, pandas cross-check, Jupyter, Matplotlib | [day-031-inpatient-length-of-stay](days/day-031-inpatient-length-of-stay/) |
| 032 | 2026-12-25 | ED throughput funnel: door-to-triage, triage-to-provider, and total length of stay by acuity | SQL (window-function median and 90th percentile, stage intervals, conditional aggregation, data checks), pandas cross-check, Jupyter, Matplotlib | [day-032-ed-throughput-funnel](days/day-032-ed-throughput-funnel/) |
| 033 | 2026-12-26 | ED admission conversion and length of stay by chief complaint | SQL (CTEs, conditional aggregation, acuity-mix expected rates, data checks), Wilson confidence intervals, pandas cross-check, Jupyter, Matplotlib | [day-033-ed-admission-conversion](days/day-033-ed-admission-conversion/) |
| 034 | 2026-12-27 | Payer payment speed and net collection ratio by payer and claim type | SQL (conditional aggregation, dollar-weighted ratios, payer joins, data checks), collection-ratio decomposition, pandas percentiles and cross-check, Jupyter, Matplotlib | [day-034-payer-payment-speed-and-collection](days/day-034-payer-payment-speed-and-collection/) |
| 035 | 2026-12-28 | Chronic-condition multimorbidity burden: patient count, outpatient utilization, and inpatient admission rate by chronic-condition count | SQL (patient-level grouped joins in CTEs, conditional `SUM`, window shares with `SUM() OVER`, `CASE` condition labels, data checks), age standardization, Wilson confidence intervals, pandas cross-check, Jupyter, Matplotlib | [day-035-chronic-condition-multimorbidity](days/day-035-chronic-condition-multimorbidity/) |
| 036 | 2026-12-29 | Medication administration timeliness by route and drug class: late and missed dose rates for IV vs oral and high-alert vs standard drugs | SQL (three-table joins, CTEs, conditional aggregation, window shares, direct standardization, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib | [day-036-medication-timeliness-by-route-drug-class](days/day-036-medication-timeliness-by-route-drug-class/) |
| 037 | 2026-12-30 | Outpatient appointment cancellation patterns: cancellation rate by lead-time band, weekday, and visit type vs no-shows | SQL (joins, CTEs, conditional aggregation, window shares, lead-time adjusted expected counts, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib | [day-037-outpatient-cancellation-patterns](days/day-037-outpatient-cancellation-patterns/) |
| 038 | 2026-12-31 | Provider panel and access balance: completed visit volume, no-show rate, and virtual visit share by provider credential and specialty | SQL (joins, CTEs, conditional aggregation, distinct counts, window shares, clinic-adjusted expected counts, data checks), Wilson confidence intervals, permutation test, pandas cross-check, Jupyter, Matplotlib | [day-038-provider-access-balance](days/day-038-provider-access-balance/) |

Planned topics for later days are in [BACKLOG.md](BACKLOG.md). How to add the next day is in [HOW_TO_ADD_A_DAY.md](HOW_TO_ADD_A_DAY.md).

## Data and privacy

- **All clinic data in this repo is synthetic.** It is built by a seeded generator ([`shared/generate_synthetic.py`](shared/generate_synthetic.py), `SEED=42`) and describes no real patient, provider, clinic, or health system. Identifiers are zero-padded codes such as `P000001`. There are no names, dates of birth, addresses, phone numbers, medical record numbers, or other direct identifiers.
- A compact SQLite database lives at [`shared/clinic.db`](shared/clinic.db). The [data dictionary](shared/data_dictionary.md) lists every table, its grain, and row counts. A 500-row appointment preview is in [`shared/samples/appointments_sample.csv`](shared/samples/appointments_sample.csv).
- Some later days will add a small **public** CMS file (for example Medicare Telehealth Trends or Hospital Compare). Those files will be cited and stored under `shared/public/`. They are not patient-level data.
- Table and column names (`fact_appointment`, `dim_patient`, `fact_medication_order`, and so on) are generic inventions. They are **not** Epic's Clarity, Caboodle, or Willow schema, and this project is not affiliated with or endorsed by Epic Systems Corporation. When a day uses a "Willow-style" pharmacy question, that phrase refers to the business problem only.

## What's in a day

Each folder under [`days/`](days/) is meant to stand on its own:

- a short README with the business question, the approach, results that match the query output, and a takeaway for a clinic or hospital leader
- `query.sql` with named, runnable SQLite queries
- an executed Jupyter notebook (`analysis.ipynb`) whose outputs display on GitHub
- one clean chart as `chart.png`

## How to run

Requires Python 3.10+.

```bash
python -m venv .venv && source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements.txt
python run_all.py            # uses shared/clinic.db; add --refresh-db to regenerate it
pytest
```

Lint and tests also run in GitHub Actions on every push and pull request
([`.github/workflows/ci.yml`](.github/workflows/ci.yml), Python 3.10–3.13):

```bash
pip install -r requirements-dev.txt
ruff check run_all.py shared tests scripts
pytest
```

To start the next day:

```bash
python scripts/new_day.py short-slug --title "Human title"
```

## Project structure

```
healthcare-analytics-daily/
├── README.md
├── BACKLOG.md                      # 30 planned day topics
├── HOW_TO_ADD_A_DAY.md
├── run_all.py                      # generate db, run SQL, execute notebooks
├── requirements.txt
├── shared/
│   ├── generate_synthetic.py       # seeded generator
│   ├── clinic.db                   # reusable SQLite database
│   ├── data_dictionary.md
│   ├── samples/appointments_sample.csv
│   └── public/                     # cited public CMS files (Day 019)
├── days/
│   ├── _template/                  # copied by scripts/new_day.py
│   ├── day-001-monthly-no-show-by-visit-type/
│   ├── day-002-long-lead-bookings-by-clinic-modality/
│   ├── day-003-no-show-by-lead-time-and-payer/
│   ├── day-004-clinic-no-show-outlier-z-score/
│   ├── day-005-appointment-extract-data-quality-audit/
│   ├── day-006-claim-denial-rate-by-payer-and-reason/
│   ├── day-007-ar-aging-over-120-days/
│   ├── day-008-readmission-30-day-by-condition/
│   ├── day-009-heart-failure-readmission-observed-vs-expected/
│   ├── day-010-ed-door-to-provider-and-lwbs-by-hour/
│   ├── day-011-ed-arrival-heatmap-weekday-hour/
│   ├── day-012-ed-arrivals-14-day-forecast/
│   ├── day-013-late-missed-medication-admin-by-shift/
│   ├── day-014-high-alert-order-cancellation-rate/
│   ├── day-015-generic-substitution-opportunity/
│   ├── day-016-opioid-ordering-by-attending-specialty/
│   ├── day-017-primary-care-12-month-return-rate/
│   ├── day-018-new-patient-time-to-third-visit/
│   ├── day-019-telehealth-share-vs-cms-benchmark/
│   ├── day-020-audio-only-by-rurality-and-age/
│   ├── day-021-flu-immunization-two-seasons/
│   ├── day-022-provider-visits-vs-session-capacity/
│   ├── day-023-diabetes-a1c-monitoring/
│   ├── day-024-appointment-extract-cleaning/
│   ├── day-025-loose-duplicate-patient-check/
│   ├── day-026-rolling-no-show-and-clinic-rank/
│   ├── day-027-discharge-to-primary-care-followup/
│   ├── day-028-denial-rework-queue/
│   ├── day-029-inpatient-pharmacy-spend-concentration/
│   ├── day-030-year-in-review-executive-brief/
│   ├── day-031-inpatient-length-of-stay/
│   ├── day-032-ed-throughput-funnel/
│   ├── day-033-ed-admission-conversion/
│   ├── day-034-payer-payment-speed-and-collection/
│   ├── day-035-chronic-condition-multimorbidity/
│   ├── day-036-medication-timeliness-by-route-drug-class/
│   ├── day-037-outpatient-cancellation-patterns/
│   └── day-038-provider-access-balance/
├── scripts/new_day.py
└── tests/
```

## Related work

Larger, self-contained projects in the same portfolio:

- [Hybrid Clinic KPI Dashboard](https://github.com/wenchensheng/hybrid-clinic-kpi-dashboard) — virtual vs in-person primary care KPIs
- [Clinic Pocket Huddle](https://github.com/wenchensheng/clinic-pocket-huddle) — mobile no-show risk huddle
- [Telehealth Access Explorer](https://github.com/wenchensheng/telehealth-access-explorer) — CMS telehealth trends
- [Healthcare Reporting Warehouse](https://github.com/wenchensheng/healthcare-reporting-warehouse) — star schema, ETL, and monthly reports
