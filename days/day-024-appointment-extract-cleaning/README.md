# Day 024 — Python cleaning notebook: standardize status and modality labels, repair date order, quarantine bad rows

**Date:** 2026-12-18 (America/New_York) · **Skills:** Python/pandas cleaning pipeline (reusable step functions with a logged row count per step, `str.strip` and dictionary label mapping, conditional date swap with a `lead_days` safety check, `duplicated` de-duplication with an identical-copy check, multi-reason `quarantine_reason` flags, recovery rules checked against `dim_provider` and `lead_days`, field-by-field grading against the trusted source), SQL profiling (`ROW_NUMBER` duplicate flags, `CASE` label mapping, `julianday` cross-field checks, overlap counts, clinic defect rates), pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Defect inventory, rows through the cleaning pipeline, before-vs-after KPIs, and clinic volume against the trusted source](chart.png)

## Business question

A monthly appointment report is about to be built from a raw extract instead of the curated appointment table. **What has to be cleaned before the numbers can be trusted, which defects can a rule repair safely, which rows should be set aside rather than guessed, and how different would the KPIs look if the extract were reported as delivered?**

[Day 005](../day-005-appointment-extract-data-quality-audit/) audited this same extract in SQL. This day turns that audit into a reproducible Python cleaning pipeline: every step is a function that returns its log row, repaired rows are checked before they are accepted, and rows that cannot be fixed safely go to a quarantine file with explicit reasons.

**Definitions:** **Extract window** = `visit_date` from 2024-01-01 to 2025-12-31; booked dates in late 2023 are normal lead time, not a defect. **Canonical labels**: status `completed`, `no_show`, `cancelled`; modality `in_person`, `video`, `audio`. **Duplicate extra copy** = a later row (higher `extract_row_id`) that repeats an `appointment_id`. **No-show rate** = no-shows ÷ (completed + no-shows). **Virtual** = `video` or `audio`. **Trusted source** = the same appointment IDs in `fact_appointment`, used as the answer key the way an analyst reconciles an extract to the system of record.

## Approach

1. Use `raw_appointment_extract` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional), with `dim_provider` and `dim_clinic` for the clinic checks and `fact_appointment` as the answer key.
2. Profile the extract in [`query.sql`](query.sql): raw counts, defect inventory, checks per row, defect overlaps, every label variant, duplicate groups and the conflicting pairs, date anomalies, clinic defect rates, and the effect of filtering on exact labels.
3. In the notebook, run the pipeline in this order, because the order matters for the conflicting duplicates:
   1. **Standardize labels:** strip whitespace, then map `Completed` → `completed`, `NoShow` → `no_show`, `CANCELED` → `cancelled`, `In Person` → `in_person`, `VIDEO` → `video`, `audio-only` → `audio`.
   2. **Repair date order:** where `booked_date > visit_date`, swap the two dates, but only if the swapped lead time equals `lead_days` and the swapped visit date is inside the window.
   3. **De-duplicate:** keep the first row (lowest `extract_row_id`) per `appointment_id`, after checking that every removed copy is identical to the kept row.
   4. **Quarantine:** rows with no clinic, a visit date still outside 2024–2025, an unknown label, or a `lead_days` mismatch get a `quarantine_reason` and are written to `results/quarantine_rows.csv`.
4. Test whether the quarantined rows can be recovered (clinic from the provider's home clinic, visit date from `booked_date + lead_days`), grade every stage against the source, and compare KPIs and clinic volumes across the raw extract, the cleaned table, the recovered table and the source.

## Results

**The extract is 8,120 rows for 8,000 appointments.** Visit dates run from 2023-12-16 to 2026-03-15, status and modality each have 6 distinct labels instead of 3, and 80 rows have no clinic. Every appointment ID, patient and provider exists in the source tables, and no field has padding whitespace. **429 rows (5.3%) carry at least one defect**; 419 carry one and 10 carry two.

| Check | Rows flagged | Share of rows | Pipeline action |
|---|---:|---:|---|
| Duplicate appointment ID (extra copy) | 120 | 1.5% | de-duplicate after repair |
| Null clinic ID | 80 | 1.0% | quarantine |
| Booked date after visit date (reversed) | 78 | 1.0% | repair: swap |
| Visit date outside 2024–2025 | 41 | 0.5% | repair by swap if reversed, else quarantine |
| Non-standard status label | 60 | 0.7% | repair: map |
| Non-standard modality label | 60 | 0.7% | repair: map |
| Any of the six defects | 429 | 5.3% | |
| `lead_days` differs from visit − booked (cross-check) | 118 | 1.5% | flag only |

**Labels.** Status arrives as `Completed` (43), `NoShow` (11) and `CANCELED` (6); modality as `In Person` (48), `VIDEO` (8) and `audio-only` (4). An exact filter `status = 'completed'` counts **6,100** completed visits instead of **6,143**, and misses 11 no-shows (1,256 instead of 1,267) and 6 cancellations (704 instead of 710). Lower-casing alone would not fix `NoShow`.

**Duplicates: order matters.** Of the 120 duplicated IDs, 114 are identical copies, but **6 disagree**: 2 on dates, 2 on status and 2 on modality. In both date conflicts the *first* copy is the reversed one, so "keep the first row" before repairing dates would keep the wrong copy. After label mapping and the date swap, all 120 removed copies are identical to the row kept for their ID, so the tie-break no longer matters.

**Dates.** All **78** reversed rows pass the safety check: after the swap, 78 of 78 visit dates are inside the window and 78 of 78 lead times equal `lead_days`. One out-of-window visit date (2023-12-16) belongs to a reversed row and is fixed by the swap. The other **40** all read **2026-03-15**. The 118 `lead_days` mismatches are exactly the 78 reversed rows plus those 40, so one cheap cross-check catches both date defects. The 144 booked dates before 2024 are normal lead time.

**Pipeline log:**

| Step | Action | Rows in | Rows out | Rows affected |
|---:|---|---:|---:|---:|
| 0 | Raw extract | 8,120 | 8,120 | 0 |
| 1 | Standardize status and modality labels | 8,120 | 8,120 | 120 |
| 2 | Repair reversed date order (swap) | 8,120 | 8,120 | 78 |
| 3 | De-duplicate appointment IDs (keep first row) | 8,120 | 8,000 | 120 |
| 4 | Quarantine unrecoverable rows | 8,000 | 7,882 | 118 |

**Quarantine: 118 rows (1.5% of the 8,000).**

| Quarantine reason | Rows | Share of quarantine |
|---|---:|---:|
| `missing_clinic` | 78 | 66.1% |
| `visit_date_out_of_window; lead_days_mismatch` | 38 | 32.2% |
| `missing_clinic; visit_date_out_of_window; lead_days_mismatch` | 2 | 1.7% |
| All quarantined rows | 118 | 100.0% |

**The quarantined rows are recoverable, with rules that borrow from another field.** The provider's home clinic matches the recorded clinic on **100.0%** of rows that have one, so it fills all **80** missing clinics. `booked_date + lead_days` rebuilds a visit date inside the window for **40 of 40** rows dated 2026-03-15. The pipeline keeps these rows quarantined until the extract owner confirms the rules, and writes the recovered version separately.

**Graded against the source:**

| Version | Rows | Clinic differs | Booked date differs | Visit date differs | Status differs | Modality differs | Any field differs |
|---|---:|---:|---:|---:|---:|---:|---:|
| Raw extract (as delivered) | 8,120 | 80 | 78 | 118 | 60 | 60 | 312 |
| Raw, first row per ID (no repair) | 8,000 | 80 | 78 | 118 | 59 | 58 | 309 |
| After label mapping, date repair, de-duplication | 8,000 | 80 | 0 | 40 | 0 | 0 | 118 |
| Cleaned (quarantine excluded) | 7,882 | 0 | 0 | 0 | 0 | 0 | 0 |
| Cleaned + recovered quarantined rows | 8,000 | 0 | 0 | 0 | 0 | 0 | 0 |

**Before vs after: rates barely move, counts do.**

| Version | Rows | Eligible visits | No-shows | No-show rate | Virtual share of completed | Rows without clinic | Visit months | Negative lead-time rows | Mean lead time (days) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Raw extract (as delivered) | 8,120 | 7,356 | 1,256 | 17.07% | 29.74% | 80 | 26 | 78 | 12.29 |
| Raw, labels mapped only | 8,120 | 7,410 | 1,267 | 17.10% | 29.81% | 80 | 26 | 78 | 12.29 |
| Cleaned (quarantine excluded) | 7,882 | 7,191 | 1,224 | 17.02% | 29.73% | 0 | 24 | 0 | 10.39 |
| Cleaned + recovered quarantined rows | 8,000 | 7,297 | 1,246 | 17.08% | 29.83% | 0 | 24 | 0 | 10.38 |
| Trusted source (same 8,000 IDs) | 8,000 | 7,297 | 1,246 | 17.08% | 29.83% | 0 | 24 | 0 | 10.38 |

The no-show rate is about 17.1% in every version, because duplicates add rows and dropped label variants remove them in roughly equal measure. The raw extract still overstates rows by 120, leaves 80 visits with no clinic, adds 2 phantom visit months (one in 2023, one in 2026), and carries 78 negative lead times that push the mean lead time from 10.38 to **12.29** days. The cleaned table is correct but **106 eligible visits short** of the source (7,191 vs 7,297). Only the recovered table matches the source on every KPI.

**By clinic, the raw extract looks close to right for the wrong reason.** Duplicates inflate clinic counts while missing clinics and bad dates remove them, so C05 is only +1 against the source and C06 is −4. After cleaning, every clinic is short: from **−12** (C04) to **−27** (C06).

| Clinic | Raw rows | Cleaned rows | Recovered rows | Source rows | Raw − source | Cleaned − source | Raw no-show rate | Cleaned no-show rate | Source no-show rate |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | 1,435 | 1,405 | 1,427 | 1,427 | +8 | −22 | 15.4% | 15.1% | 15.2% |
| C02 Oakridge Family Medicine | 1,334 | 1,306 | 1,324 | 1,324 | +10 | −18 | 15.6% | 15.7% | 15.9% |
| C03 Cedar Hollow Clinic | 1,224 | 1,196 | 1,217 | 1,217 | +7 | −21 | 15.4% | 15.2% | 15.4% |
| C04 Lakeside Family Practice | 1,451 | 1,421 | 1,433 | 1,433 | +18 | −12 | 15.8% | 15.8% | 15.9% |
| C05 Brookfield Medical Group | 1,298 | 1,279 | 1,297 | 1,297 | +1 | −18 | 25.2% | 25.5% | 25.3% |
| C06 Pine Ridge Clinic | 1,298 | 1,275 | 1,302 | 1,302 | −4 | −27 | 15.2% | 15.1% | 15.2% |
| No clinic recorded | 80 | 0 | 0 | 0 | +80 | 0 | 20.8% |  |  |

Defect rates by recorded clinic sit between 3.97% (C02) and 4.89% (C04), so no clinic stands out as the source of the defects.

| Clinic as recorded | Extract rows | Duplicate extra copies | Reversed dates | Visit out of window | Non-standard status | Non-standard modality | Rows with any defect | Defect rate |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| C01 Maple Street Primary Care | 1,435 | 21 | 14 | 9 | 7 | 12 | 63 | 4.39% |
| C02 Oakridge Family Medicine | 1,334 | 25 | 11 | 3 | 10 | 4 | 53 | 3.97% |
| C03 Cedar Hollow Clinic | 1,224 | 20 | 13 | 8 | 6 | 8 | 54 | 4.41% |
| C04 Lakeside Family Practice | 1,451 | 25 | 16 | 6 | 16 | 10 | 71 | 4.89% |
| C05 Brookfield Medical Group | 1,298 | 13 | 13 | 6 | 8 | 15 | 55 | 4.24% |
| C06 Pine Ridge Clinic | 1,298 | 16 | 10 | 7 | 12 | 9 | 53 | 4.08% |
| No clinic recorded | 80 | 0 | 1 | 2 | 1 | 2 | 80 | 100.00% |

(Caveats: the data is synthetic, and the defects were injected at fixed rates, so the clinic pattern is noise. The recovery rules work here because `lead_days` was left intact and each provider works at one clinic; both assumptions should be checked on a real extract before recovering rows.)

## Takeaway for a clinic or health-system manager

1. **Do not judge an extract by its headline rate.** The no-show rate reads about 17.1% raw, cleaned and at the source, while the raw file overstates rows by 120, leaves 80 visits with no clinic, adds 2 phantom months and overstates the mean lead time by 1.91 days (12.29 vs 10.38). Check counts, attribution, the month axis and lead times, not just the rate.
2. **Repair in the right order and log every step.** Map labels and fix dates before de-duplicating: 2 of the 6 conflicting duplicate pairs would otherwise keep the reversed copy. A logged pipeline (8,120 → 8,000 → 7,882) makes each refresh auditable.
3. **Quarantine instead of guessing, but report what quarantine costs.** Setting aside 118 rows gives a clean table with 0 disagreements with the source, but every clinic ends up 12–27 appointments short. Publish the quarantine count with the report, and recover rows only with a checked rule: here the provider's clinic (valid on 100.0% of rows) and `booked_date + lead_days` (40 of 40) restore all 118 and match the source exactly. Then ask the extract owner to fix the 2026-03-15 dates and missing clinics upstream.
