-- Day 024: Python cleaning notebook: standardize status and modality labels, repair date order, quarantine bad rows
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Extract window = visit_date from 2024-01-01 to 2025-12-31. Booked dates in late 2023 are normal lead time, not a defect.
--   Canonical labels: status in (completed, no_show, cancelled); modality in (in_person, video, audio).
--   Duplicate (extra copy) = a later row (higher extract_row_id) that repeats an appointment_id.
--   Reversed dates = booked_date > visit_date.
--   Out-of-window = visit_date before 2024-01-01 or after 2025-12-31.
--   lead_days check = lead_days differs from visit_date - booked_date (cross-field check, reported but not counted as a defect).
--   No-show rate = no-shows / (completed + no-shows); cancellations excluded.
--   Virtual = modality video or audio.
-- These SQL blocks profile the raw extract. The cleaning pipeline itself is in Python in analysis.ipynb.
-- Every named block repeats the CTE it needs so it can run on its own.

/* name: raw_profile */
SELECT
  (SELECT COUNT(*) FROM raw_appointment_extract) AS extract_rows,
  (SELECT COUNT(DISTINCT appointment_id) FROM raw_appointment_extract) AS distinct_appointment_ids,
  (SELECT COUNT(*) FROM raw_appointment_extract) - (SELECT COUNT(DISTINCT appointment_id) FROM raw_appointment_extract) AS extra_copies,
  (SELECT COUNT(DISTINCT extract_row_id) FROM raw_appointment_extract) AS distinct_extract_row_ids,
  (SELECT MIN(booked_date) FROM raw_appointment_extract) AS min_booked_date,
  (SELECT MAX(booked_date) FROM raw_appointment_extract) AS max_booked_date,
  (SELECT MIN(visit_date) FROM raw_appointment_extract) AS min_visit_date,
  (SELECT MAX(visit_date) FROM raw_appointment_extract) AS max_visit_date,
  (SELECT COUNT(DISTINCT status) FROM raw_appointment_extract) AS distinct_status_labels,
  (SELECT COUNT(DISTINCT modality) FROM raw_appointment_extract) AS distinct_modality_labels,
  (SELECT COUNT(DISTINCT visit_type) FROM raw_appointment_extract) AS distinct_visit_types,
  (SELECT COUNT(DISTINCT substr(visit_date, 1, 7)) FROM raw_appointment_extract) AS distinct_visit_months,
  (SELECT COUNT(*) FROM raw_appointment_extract WHERE clinic_id IS NULL) AS null_clinic_rows,
  (SELECT COUNT(*) FROM raw_appointment_extract r WHERE NOT EXISTS (SELECT 1 FROM fact_appointment f WHERE f.appointment_id = r.appointment_id)) AS ids_not_in_source,
  (SELECT COUNT(*) FROM raw_appointment_extract r WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = r.patient_id)) AS patients_not_in_dim,
  (SELECT COUNT(*) FROM raw_appointment_extract r WHERE NOT EXISTS (SELECT 1 FROM dim_provider p WHERE p.provider_id = r.provider_id)) AS providers_not_in_dim,
  (SELECT COUNT(*) FROM raw_appointment_extract WHERE appointment_id <> TRIM(appointment_id) OR status <> TRIM(status)
      OR modality <> TRIM(modality) OR clinic_id <> TRIM(clinic_id)) AS rows_with_padding_whitespace,
  (SELECT COUNT(*) FROM fact_appointment) AS source_rows_all;

/* name: defect_summary */
-- One row per check. "Rows flagged" counts rows in the raw extract; shares are of all 8,120 rows.
WITH r AS (
  SELECT *,
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END AS dup_extra,
    CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END AS null_clinic,
    CASE WHEN booked_date > visit_date THEN 1 ELSE 0 END AS reversed_dates,
    CASE WHEN visit_date < '2024-01-01' OR visit_date > '2025-12-31' THEN 1 ELSE 0 END AS visit_out_of_window,
    CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END AS nonstandard_status,
    CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS nonstandard_modality,
    CASE WHEN CAST(julianday(visit_date) - julianday(booked_date) AS INTEGER) <> lead_days THEN 1 ELSE 0 END AS lead_days_mismatch
  FROM raw_appointment_extract
),
tot AS (SELECT COUNT(*) AS n FROM r)
SELECT 1 AS sort_order, 'Duplicate appointment ID (extra copy)' AS check_name, SUM(dup_extra) AS rows_flagged,
       ROUND(100.0 * SUM(dup_extra) / (SELECT n FROM tot), 2) AS share_of_rows_pct, 'deduplicate' AS planned_action FROM r
UNION ALL SELECT 2, 'Null clinic ID', SUM(null_clinic), ROUND(100.0 * SUM(null_clinic) / (SELECT n FROM tot), 2), 'quarantine; recoverable from provider' FROM r
UNION ALL SELECT 3, 'Booked date after visit date (reversed)', SUM(reversed_dates), ROUND(100.0 * SUM(reversed_dates) / (SELECT n FROM tot), 2), 'repair: swap dates' FROM r
UNION ALL SELECT 4, 'Visit date outside 2024-2025', SUM(visit_out_of_window), ROUND(100.0 * SUM(visit_out_of_window) / (SELECT n FROM tot), 2), 'repair by swap if reversed, else quarantine' FROM r
UNION ALL SELECT 5, 'Non-standard status label', SUM(nonstandard_status), ROUND(100.0 * SUM(nonstandard_status) / (SELECT n FROM tot), 2), 'repair: map to canonical' FROM r
UNION ALL SELECT 6, 'Non-standard modality label', SUM(nonstandard_modality), ROUND(100.0 * SUM(nonstandard_modality) / (SELECT n FROM tot), 2), 'repair: map to canonical' FROM r
UNION ALL SELECT 7, 'Any of the six defects', SUM(CASE WHEN dup_extra + null_clinic + reversed_dates + visit_out_of_window + nonstandard_status + nonstandard_modality > 0 THEN 1 ELSE 0 END),
       ROUND(100.0 * SUM(CASE WHEN dup_extra + null_clinic + reversed_dates + visit_out_of_window + nonstandard_status + nonstandard_modality > 0 THEN 1 ELSE 0 END) / (SELECT n FROM tot), 2), '' FROM r
UNION ALL SELECT 8, 'lead_days differs from visit - booked (cross-check)', SUM(lead_days_mismatch), ROUND(100.0 * SUM(lead_days_mismatch) / (SELECT n FROM tot), 2), 'flag only' FROM r
ORDER BY sort_order;

/* name: checks_per_row */
WITH r AS (
  SELECT
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END
    + CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END
    + CASE WHEN booked_date > visit_date THEN 1 ELSE 0 END
    + CASE WHEN visit_date < '2024-01-01' OR visit_date > '2025-12-31' THEN 1 ELSE 0 END
    + CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END
    + CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS checks_failed
  FROM raw_appointment_extract
)
SELECT checks_failed, COUNT(*) AS rows, ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM r), 1) AS share_of_rows_pct
FROM r GROUP BY checks_failed ORDER BY checks_failed;

/* name: defect_overlap */
-- Pairs of defects that land on the same row.
WITH r AS (
  SELECT
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END AS dup_extra,
    CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END AS null_clinic,
    CASE WHEN booked_date > visit_date THEN 1 ELSE 0 END AS reversed_dates,
    CASE WHEN visit_date < '2024-01-01' OR visit_date > '2025-12-31' THEN 1 ELSE 0 END AS visit_out_of_window,
    CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END AS nonstandard_status,
    CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS nonstandard_modality
  FROM raw_appointment_extract
)
SELECT 'duplicate extra copy' AS defect_a, 'non-standard status' AS defect_b, SUM(dup_extra * nonstandard_status) AS rows_with_both FROM r
UNION ALL SELECT 'duplicate extra copy', 'non-standard modality', SUM(dup_extra * nonstandard_modality) FROM r
UNION ALL SELECT 'null clinic', 'reversed dates', SUM(null_clinic * reversed_dates) FROM r
UNION ALL SELECT 'null clinic', 'visit out of window', SUM(null_clinic * visit_out_of_window) FROM r
UNION ALL SELECT 'null clinic', 'non-standard status', SUM(null_clinic * nonstandard_status) FROM r
UNION ALL SELECT 'null clinic', 'non-standard modality', SUM(null_clinic * nonstandard_modality) FROM r
UNION ALL SELECT 'reversed dates', 'visit out of window', SUM(reversed_dates * visit_out_of_window) FROM r
UNION ALL SELECT 'duplicate extra copy', 'null clinic', SUM(dup_extra * null_clinic) FROM r
UNION ALL SELECT 'duplicate extra copy', 'reversed dates', SUM(dup_extra * reversed_dates) FROM r
UNION ALL SELECT 'duplicate extra copy', 'visit out of window', SUM(dup_extra * visit_out_of_window) FROM r;

/* name: label_variants */
-- Every status and modality label as it arrives, with the canonical value it should map to.
SELECT 'status' AS field, status AS raw_label, COUNT(*) AS rows,
       CASE status WHEN 'completed' THEN 'completed' WHEN 'Completed' THEN 'completed'
                   WHEN 'no_show' THEN 'no_show' WHEN 'NoShow' THEN 'no_show'
                   WHEN 'cancelled' THEN 'cancelled' WHEN 'CANCELED' THEN 'cancelled' END AS canonical_label,
       CASE WHEN status IN ('completed', 'no_show', 'cancelled') THEN 0 ELSE 1 END AS is_nonstandard
FROM raw_appointment_extract GROUP BY status
UNION ALL
SELECT 'modality', modality, COUNT(*),
       CASE modality WHEN 'in_person' THEN 'in_person' WHEN 'In Person' THEN 'in_person'
                     WHEN 'video' THEN 'video' WHEN 'VIDEO' THEN 'video'
                     WHEN 'audio' THEN 'audio' WHEN 'audio-only' THEN 'audio' END,
       CASE WHEN modality IN ('in_person', 'video', 'audio') THEN 0 ELSE 1 END
FROM raw_appointment_extract GROUP BY modality
ORDER BY field, is_nonstandard, rows DESC;

/* name: duplicate_groups */
-- Duplicated appointment IDs: identical copies, or copies that disagree (and on which field).
WITH d AS (
  SELECT * FROM raw_appointment_extract
  WHERE appointment_id IN (SELECT appointment_id FROM raw_appointment_extract GROUP BY appointment_id HAVING COUNT(*) > 1)
),
g AS (
  SELECT appointment_id, COUNT(*) AS copies,
         COUNT(DISTINCT booked_date || '|' || visit_date) AS date_versions,
         COUNT(DISTINCT status) AS status_versions,
         COUNT(DISTINCT modality) AS modality_versions,
         COUNT(DISTINCT patient_id || '|' || provider_id || '|' || COALESCE(clinic_id, '') || '|' || visit_type || '|' || lead_days) AS other_versions
  FROM d GROUP BY appointment_id
)
SELECT CASE WHEN date_versions = 1 AND status_versions = 1 AND modality_versions = 1 AND other_versions = 1 THEN 'Identical copies'
            WHEN date_versions > 1 THEN 'Copies disagree on dates'
            WHEN status_versions > 1 THEN 'Copies disagree on status'
            WHEN modality_versions > 1 THEN 'Copies disagree on modality'
            ELSE 'Copies disagree on another field' END AS duplicate_type,
       COUNT(*) AS appointment_ids, SUM(copies) AS rows_in_groups, SUM(copies - 1) AS extra_copies
FROM g GROUP BY 1
ORDER BY appointment_ids DESC;

/* name: duplicate_conflicts */
-- The conflicting duplicate pairs side by side, with the trusted source dates and labels for grading.
WITH d AS (
  SELECT r.*, ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) AS copy_no
  FROM raw_appointment_extract r
  WHERE appointment_id IN (SELECT appointment_id FROM raw_appointment_extract GROUP BY appointment_id HAVING COUNT(*) > 1)
),
conf AS (
  SELECT appointment_id FROM d GROUP BY appointment_id
  HAVING COUNT(DISTINCT booked_date || '|' || visit_date || '|' || status || '|' || modality) > 1
)
SELECT d.appointment_id, d.copy_no, d.extract_row_id, d.booked_date, d.visit_date, d.status, d.modality,
       f.booked_date AS source_booked_date, f.visit_date AS source_visit_date, f.status AS source_status, f.modality AS source_modality
FROM d JOIN conf USING (appointment_id)
JOIN fact_appointment f ON f.appointment_id = d.appointment_id
ORDER BY d.appointment_id, d.copy_no;

/* name: date_anomalies */
-- Reversed rows, out-of-window visit dates, and the lead_days cross-check.
WITH r AS (
  SELECT *,
    CASE WHEN booked_date > visit_date THEN 1 ELSE 0 END AS reversed,
    CASE WHEN visit_date < '2024-01-01' OR visit_date > '2025-12-31' THEN 1 ELSE 0 END AS oow,
    CASE WHEN CAST(julianday(visit_date) - julianday(booked_date) AS INTEGER) <> lead_days THEN 1 ELSE 0 END AS lead_mm
  FROM raw_appointment_extract
)
SELECT 'Reversed: booked date after visit date' AS anomaly, COUNT(*) AS rows,
       SUM(CASE WHEN date(visit_date, '+' || lead_days || ' days') BETWEEN '2024-01-01' AND '2025-12-31' THEN 1 ELSE 0 END) AS swapped_visit_in_window,
       SUM(CASE WHEN CAST(julianday(booked_date) - julianday(visit_date) AS INTEGER) = lead_days THEN 1 ELSE 0 END) AS swapped_lead_matches
FROM r WHERE reversed = 1
UNION ALL
SELECT 'Visit date ' || visit_date, COUNT(*), NULL, NULL FROM r WHERE oow = 1 GROUP BY visit_date
UNION ALL
SELECT 'lead_days mismatch', COUNT(*), NULL, NULL FROM r WHERE lead_mm = 1
UNION ALL
SELECT 'lead_days mismatch on reversed rows', COUNT(*), NULL, NULL FROM r WHERE lead_mm = 1 AND reversed = 1
UNION ALL
SELECT 'lead_days mismatch on 2026-03-15 rows', COUNT(*), NULL, NULL FROM r WHERE lead_mm = 1 AND visit_date = '2026-03-15'
UNION ALL
SELECT 'Booked date before 2024-01-01 (normal lead time)', COUNT(*), NULL, NULL FROM r WHERE booked_date < '2024-01-01';

/* name: by_clinic */
-- Defects by the clinic as recorded. Duplicate extra copies carry their clinic, so they are counted where recorded.
WITH r AS (
  SELECT COALESCE(clinic_id, 'No clinic') AS clinic_key, *,
    CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END AS dup_extra,
    CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END AS null_clinic,
    CASE WHEN booked_date > visit_date THEN 1 ELSE 0 END AS reversed_dates,
    CASE WHEN visit_date < '2024-01-01' OR visit_date > '2025-12-31' THEN 1 ELSE 0 END AS visit_out_of_window,
    CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END AS nonstandard_status,
    CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS nonstandard_modality
  FROM raw_appointment_extract
)
SELECT r.clinic_key AS clinic_id, COALESCE(c.clinic_name, 'No clinic recorded') AS clinic_name,
       COUNT(*) AS extract_rows,
       SUM(dup_extra) AS duplicate_extra_copies,
       SUM(null_clinic) AS null_clinic,
       SUM(reversed_dates) AS reversed_dates,
       SUM(visit_out_of_window) AS visit_out_of_window,
       SUM(nonstandard_status) AS nonstandard_status,
       SUM(nonstandard_modality) AS nonstandard_modality,
       SUM(CASE WHEN dup_extra + null_clinic + reversed_dates + visit_out_of_window + nonstandard_status + nonstandard_modality > 0 THEN 1 ELSE 0 END) AS rows_with_any_defect,
       ROUND(100.0 * SUM(CASE WHEN dup_extra + null_clinic + reversed_dates + visit_out_of_window + nonstandard_status + nonstandard_modality > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS defect_rate_pct
FROM r LEFT JOIN dim_clinic c ON c.clinic_id = r.clinic_key
GROUP BY r.clinic_key, c.clinic_name
ORDER BY r.clinic_key;

/* name: naive_label_counts */
-- What a report that filters on the exact canonical labels counts, against the same count after mapping variants.
WITH r AS (
  SELECT *,
    CASE status WHEN 'Completed' THEN 'completed' WHEN 'NoShow' THEN 'no_show' WHEN 'CANCELED' THEN 'cancelled' ELSE status END AS status_std,
    CASE modality WHEN 'In Person' THEN 'in_person' WHEN 'VIDEO' THEN 'video' WHEN 'audio-only' THEN 'audio' ELSE modality END AS modality_std
  FROM raw_appointment_extract
)
SELECT 'completed' AS label, SUM(status = 'completed') AS exact_match_rows, SUM(status_std = 'completed') AS after_mapping_rows FROM r
UNION ALL SELECT 'no_show', SUM(status = 'no_show'), SUM(status_std = 'no_show') FROM r
UNION ALL SELECT 'cancelled', SUM(status = 'cancelled'), SUM(status_std = 'cancelled') FROM r
UNION ALL SELECT 'in_person', SUM(modality = 'in_person'), SUM(modality_std = 'in_person') FROM r
UNION ALL SELECT 'video', SUM(modality = 'video'), SUM(modality_std = 'video') FROM r
UNION ALL SELECT 'audio', SUM(modality = 'audio'), SUM(modality_std = 'audio') FROM r
UNION ALL SELECT 'virtual (video or audio)', SUM(modality IN ('video', 'audio')), SUM(modality_std IN ('video', 'audio')) FROM r;

/* name: source_reconciliation_raw */
-- Grade the raw extract field by field against the trusted source table, the way an analyst reconciles to the system of record.
WITH m AS (
  SELECT r.*, f.clinic_id AS s_clinic, f.booked_date AS s_booked, f.visit_date AS s_visit, f.status AS s_status, f.modality AS s_modality
  FROM raw_appointment_extract r JOIN fact_appointment f ON f.appointment_id = r.appointment_id
)
SELECT COUNT(*) AS joined_rows,
       SUM(CASE WHEN clinic_id IS NOT s_clinic THEN 1 ELSE 0 END) AS clinic_differs,
       SUM(CASE WHEN booked_date <> s_booked THEN 1 ELSE 0 END) AS booked_date_differs,
       SUM(CASE WHEN visit_date <> s_visit THEN 1 ELSE 0 END) AS visit_date_differs,
       SUM(CASE WHEN status <> s_status THEN 1 ELSE 0 END) AS status_differs,
       SUM(CASE WHEN modality <> s_modality THEN 1 ELSE 0 END) AS modality_differs,
       SUM(CASE WHEN clinic_id IS NOT s_clinic OR booked_date <> s_booked OR visit_date <> s_visit
                  OR status <> s_status OR modality <> s_modality THEN 1 ELSE 0 END) AS any_field_differs
FROM m;
