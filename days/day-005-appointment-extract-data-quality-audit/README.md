# Day 005 — Data-quality audit of an appointment extract: duplicates, null clinics, reversed dates, mixed labels

**Date:** 2026-11-29 (America/New_York) · **Skills:** SQL data-quality checks (`ROW_NUMBER` de-duplication, `CASE` label mapping, `julianday` cross-field checks, `COALESCE` fills from a dimension), source reconciliation, pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Rows flagged by each data-quality check, and fields that disagree with the source before and after cleaning](chart.png)

## Business question

Days 001–004 read from a clean appointment table. Real reporting often starts from a raw extract instead: a file dropped by an interface or a scheduled export. **Before a monthly no-show or access report is built from that extract, can it be trusted? Which defects does it carry, how many rows do they touch, which ones can a simple rule repair, and how wrong would the KPIs be if nobody cleaned it?** A reporting lead uses the answer to decide which checks must run before every refresh and which rows need a person to look at them.

**Definition:** a row *fails* the audit if it is an extra copy of an appointment ID, has no clinic, has a visit date before its booked date, has a visit date outside the 2024–2025 extract window, or carries a status or modality label outside the standard codes. A seventh, cross-field check (`lead_days` ≠ visit date − booked date) is reported but not counted, because it restates the date checks. The trusted table `fact_appointment` is used only to grade the audit, the way an analyst reconciles an extract against the system of record.

## Approach

1. Use `raw_appointment_extract` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional), with `dim_provider` and `dim_clinic` for the clinic fill and `fact_appointment` as the answer key.
2. Profile the extract, then run each check in [`query.sql`](query.sql): rows flagged per check, checks failed per row, duplicate groups (identical or conflicting copies), every label variant and its standard code, and null clinics filled from the provider's home clinic.
3. Apply simple cleaning rules: keep the first row per appointment ID, map label variants, fill a null clinic from `dim_provider`, swap reversed dates, and quarantine rows whose visit date is still outside the window. Grade the rules field by field against the source, and compute the same KPIs from the raw extract, the cleaned extract, and the source.
4. Re-run the checks in pandas in the notebook as a cross-check, then chart rows flagged by check and source mismatches before and after cleaning.

## Results

The extract has **8,120** rows but only **8,000** distinct appointment IDs, visit dates running from 2023-12-16 to 2026-03-15 for a 2024–2025 extract, and **6** distinct labels each for status and modality where there should be 3.

**429 of 8,120 rows (5.3%) fail at least one check**; 419 fail one and 10 fail two. Every check found something:

| Check | Rows flagged | Share of rows | Action |
|---|---:|---:|---|
| Duplicate appointment ID (extra copy) | 120 | 1.5% | drop: keep the first row per ID |
| Null clinic ID | 80 | 1.0% | repair: fill from the provider's home clinic |
| Visit date before booked date | 78 | 1.0% | repair: swap the two dates |
| Visit date outside 2024–2025 | 41 | 0.5% | quarantine if still outside after the swap |
| Non-standard status label | 60 | 0.7% | repair: map to the standard code |
| Non-standard modality label | 60 | 0.7% | repair: map to the standard code |
| `lead_days` ≠ visit − booked (cross-check) | 118 | 1.5% | flag only |

- **Duplicates:** 114 of the 120 duplicated IDs are identical copies; **6** disagree with themselves (2 on dates, 2 on status, 2 on modality), so a tie-break rule is needed, not just `DISTINCT`.
- **Labels:** status arrives as `Completed` (43), `NoShow` (11), and `CANCELED` (6); modality as `In Person` (48), `VIDEO` (8), and `audio-only` (4). A report that filters on `status = 'no_show'` silently drops these rows.
- **Null clinics:** all 80 are recoverable. On every row that does carry a clinic, the provider's home clinic agrees with it (100.0%), so the fill is safe here.
- **Dates:** 41 visit dates fall outside the window. One is a reversed row whose real booked date (2023-12-16) sat in the visit-date column; the swap fixes it. The other **40** all read 2026-03-15, an impossible date for this extract, and are quarantined.
- **The cross-check earns its place:** the 118 `lead_days` mismatches are exactly the 78 reversed rows plus the 40 impossible dates, so one cheap rule catches both date defects.

**Graded against the source, the rules work.** Before cleaning, **309** of the 8,000 de-duplicated rows disagree with the source on at least one field (80 on clinic, 78 on booked date, 118 on visit date, 58 on status, 59 on modality). After cleaning, **0** of the 7,960 kept rows disagree, with **40** quarantined. Those 40 also have an intact `lead_days`: `booked_date + lead_days` rebuilds a visit date in 40 of 40 cases, and it matches the source in **40 of 40**.

**What an uncleaned extract does to the report:**

| Version | Rows used | Eligible visits | No-shows | No-show rate | Completed virtual | Virtual share | Rows without clinic | Visit months |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Raw extract | 8,120 | 7,356 | 1,256 | 17.1% | 1,814 | 29.9% | 80 | 26 |
| Cleaned (quarantine excluded) | 7,960 | 7,262 | 1,239 | 17.1% | 1,795 | 29.8% | 0 | 24 |
| Cleaned + lead-day repair | 8,000 | 7,297 | 1,246 | 17.1% | 1,805 | 29.8% | 0 | 24 |
| Trusted source | 8,000 | 7,297 | 1,246 | 17.1% | 1,805 | 29.8% | 0 | 24 |

The headline no-show rate is **17.1%** in every version: duplicates (which add rows) and dropped label variants (which remove them) roughly cancel at this defect level. The counts do not: the raw extract overstates eligible visits by **59** (7,356 vs 7,297), leaves **80** visits with no clinic, and adds **2** phantom months (26 instead of 24), one of them in 2026. With the lead-day repair, the cleaned extract matches the source on every KPI.

## Takeaway for a clinic manager

1. **Make these seven checks a gate on every extract refresh.** They are a few lines of SQL each, and here they caught 429 bad rows (5.3%). A clean-looking rate is not proof of a clean file: the no-show rate held at 17.1% while visit counts, clinic attribution, and the month axis were wrong.
2. **Fix the defects that have a safe rule, and prove the rule.** Drop extra copies with a tie-break, map label variants, fill clinic from the provider only after confirming the provider-to-clinic link holds (it did on 100.0% of rows here), and swap reversed dates.
3. **Quarantine, don't guess, then ask the source team.** The 40 rows dated 2026-03-15 point to an interface default or a bad date field upstream. `booked_date + lead_days` recovers them, but report the defect to the extract owner so it is fixed at the source, not patched every month.
