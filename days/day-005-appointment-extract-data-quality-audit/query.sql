-- Day 005: Data-quality audit of an appointment extract: duplicates, null clinics, reversed dates, mixed labels
-- Grain: raw_appointment_extract has one row per extracted line (extract_row_id). appointment_id should be unique.
-- Checks (a row can fail more than one):
--   duplicate_copy        a second or later row for the same appointment_id (first = lowest extract_row_id)
--   null_clinic           clinic_id is missing
--   reversed_dates        visit_date earlier than booked_date
--   out_of_window_visit   visit_date outside the 2024-01-01 to 2025-12-31 extract window
--   nonstandard_status    status not in (completed, no_show, cancelled)
--   nonstandard_modality  modality not in (in_person, video, audio)
--   lead_days_mismatch    lead_days <> visit_date - booked_date (a cross-field consistency check)
-- Cleaning rules used for the "cleaned" columns: drop duplicate copies; map label variants to the standard codes;
--   fill a null clinic from the provider's home clinic (dim_provider); swap reversed dates;
--   quarantine (exclude) rows whose visit date is still outside the window.
-- fact_appointment is used only as the trusted source to grade the audit and the cleaning rules.
-- No-show rate = no-shows / (completed + no-shows); cancellations are excluded.
-- Data: shared/clinic.db (synthetic), raw_appointment_extract, dim_provider, dim_clinic, fact_appointment.

/* name: extract_profile */
SELECT
    COUNT(*) AS extract_rows,
    COUNT(DISTINCT appointment_id) AS distinct_appointments,
    COUNT(*) - COUNT(DISTINCT appointment_id) AS extra_rows_from_duplicates,
    COUNT(DISTINCT patient_id) AS distinct_patients,
    MIN(booked_date) AS min_booked_date,
    MAX(booked_date) AS max_booked_date,
    MIN(visit_date) AS min_visit_date,
    MAX(visit_date) AS max_visit_date,
    COUNT(DISTINCT status) AS distinct_status_labels,
    COUNT(DISTINCT modality) AS distinct_modality_labels
FROM raw_appointment_extract;

/* name: check_summary */
-- One row per check: rows flagged, share of the extract, and the action taken.
WITH f AS (
    SELECT
        r.*,
        CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END
            AS duplicate_copy,
        CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END AS null_clinic,
        CASE WHEN visit_date < booked_date THEN 1 ELSE 0 END AS reversed_dates,
        CASE WHEN visit_date NOT BETWEEN '2024-01-01' AND '2025-12-31' THEN 1 ELSE 0 END AS out_of_window_visit,
        CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END AS nonstandard_status,
        CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS nonstandard_modality,
        CASE WHEN lead_days <> CAST(julianday(visit_date) - julianday(booked_date) AS INTEGER) THEN 1 ELSE 0 END
            AS lead_days_mismatch
    FROM raw_appointment_extract AS r
),
s AS (
    SELECT 1 AS check_order, 'duplicate_copy' AS check_name, SUM(duplicate_copy) AS rows_flagged,
           'drop' AS action, 'keep the first row per appointment_id' AS rule FROM f
    UNION ALL SELECT 2, 'null_clinic', SUM(null_clinic),
           'repair', 'fill from the provider''s home clinic' FROM f
    UNION ALL SELECT 3, 'reversed_dates', SUM(reversed_dates),
           'repair', 'swap booked_date and visit_date' FROM f
    UNION ALL SELECT 4, 'out_of_window_visit', SUM(out_of_window_visit),
           'quarantine', 'exclude if still outside the window after the swap' FROM f
    UNION ALL SELECT 5, 'nonstandard_status', SUM(nonstandard_status),
           'repair', 'map to completed / no_show / cancelled' FROM f
    UNION ALL SELECT 6, 'nonstandard_modality', SUM(nonstandard_modality),
           'repair', 'map to in_person / video / audio' FROM f
    UNION ALL SELECT 7, 'lead_days_mismatch', SUM(lead_days_mismatch),
           'flag only', 'cross-field check; catches date defects' FROM f
    UNION ALL SELECT 8, 'any_check_1_to_6', SUM(MAX(duplicate_copy, null_clinic, reversed_dates, out_of_window_visit,
                                                  nonstandard_status, nonstandard_modality)),
           'summary', 'rows failing at least one of checks 1-6' FROM f
)
SELECT
    check_order,
    check_name,
    rows_flagged,
    ROUND(100.0 * rows_flagged / (SELECT COUNT(*) FROM raw_appointment_extract), 1) AS pct_of_rows,
    action,
    rule
FROM s
ORDER BY check_order;

/* name: defects_per_row */
-- How many checks each row fails (lead_days_mismatch excluded: it restates the date checks).
WITH f AS (
    SELECT
        CASE WHEN ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) > 1 THEN 1 ELSE 0 END
        + CASE WHEN clinic_id IS NULL THEN 1 ELSE 0 END
        + CASE WHEN visit_date < booked_date THEN 1 ELSE 0 END
        + CASE WHEN visit_date NOT BETWEEN '2024-01-01' AND '2025-12-31' THEN 1 ELSE 0 END
        + CASE WHEN status NOT IN ('completed', 'no_show', 'cancelled') THEN 1 ELSE 0 END
        + CASE WHEN modality NOT IN ('in_person', 'video', 'audio') THEN 1 ELSE 0 END AS defects
    FROM raw_appointment_extract
)
SELECT
    defects,
    COUNT(*) AS extract_rows,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_rows
FROM f
GROUP BY defects
ORDER BY defects;

/* name: duplicate_detail */
-- Duplicate appointment IDs: are the copies identical, or do they disagree on a field?
WITH g AS (
    SELECT
        appointment_id,
        COUNT(*) AS copies,
        COUNT(DISTINCT patient_id || '|' || provider_id || '|' || COALESCE(clinic_id, '<null>') || '|' ||
              booked_date || '|' || visit_date || '|' || visit_type || '|' || modality || '|' || status || '|' ||
              lead_days) AS distinct_versions,
        COUNT(DISTINCT COALESCE(clinic_id, '<null>')) AS clinic_versions,
        COUNT(DISTINCT booked_date || visit_date) AS date_versions,
        COUNT(DISTINCT status) AS status_versions,
        COUNT(DISTINCT modality) AS modality_versions
    FROM raw_appointment_extract
    GROUP BY appointment_id
    HAVING COUNT(*) > 1
)
SELECT
    CASE WHEN distinct_versions = 1 THEN 'identical copies' ELSE 'copies disagree' END AS duplicate_kind,
    COUNT(*) AS appointment_ids,
    SUM(copies) AS extract_rows,
    SUM(copies - 1) AS extra_rows,
    SUM(CASE WHEN clinic_versions > 1 THEN 1 ELSE 0 END) AS differ_on_clinic,
    SUM(CASE WHEN date_versions > 1 THEN 1 ELSE 0 END) AS differ_on_dates,
    SUM(CASE WHEN status_versions > 1 THEN 1 ELSE 0 END) AS differ_on_status,
    SUM(CASE WHEN modality_versions > 1 THEN 1 ELSE 0 END) AS differ_on_modality
FROM g
GROUP BY 1
ORDER BY 1 DESC;

/* name: label_map */
-- Every status and modality label in the extract and the standard code it maps to.
SELECT
    'status' AS field,
    status AS raw_label,
    CASE lower(replace(replace(status, '-', '_'), ' ', '_'))
        WHEN 'completed' THEN 'completed'
        WHEN 'no_show' THEN 'no_show'
        WHEN 'noshow' THEN 'no_show'
        WHEN 'cancelled' THEN 'cancelled'
        WHEN 'canceled' THEN 'cancelled'
    END AS standard_label,
    CASE WHEN status IN ('completed', 'no_show', 'cancelled') THEN 0 ELSE 1 END AS is_variant,
    COUNT(*) AS extract_rows
FROM raw_appointment_extract
GROUP BY status
UNION ALL
SELECT
    'modality',
    modality,
    CASE lower(replace(replace(modality, '-', '_'), ' ', '_'))
        WHEN 'in_person' THEN 'in_person'
        WHEN 'video' THEN 'video'
        WHEN 'audio' THEN 'audio'
        WHEN 'audio_only' THEN 'audio'
    END,
    CASE WHEN modality IN ('in_person', 'video', 'audio') THEN 0 ELSE 1 END,
    COUNT(*)
FROM raw_appointment_extract
GROUP BY modality
ORDER BY field DESC, standard_label, is_variant, raw_label;

/* name: null_clinic_recovery */
-- Null clinic rows, filled from the provider's home clinic. Is the provider-to-clinic rule safe?
SELECT
    p.clinic_id AS recovered_clinic_id,
    c.clinic_name,
    COUNT(*) AS null_clinic_rows,
    (SELECT ROUND(100.0 * SUM(CASE WHEN r2.clinic_id = p2.clinic_id THEN 1 ELSE 0 END) / COUNT(*), 1)
       FROM raw_appointment_extract AS r2
       JOIN dim_provider AS p2 ON p2.provider_id = r2.provider_id
      WHERE r2.clinic_id IS NOT NULL) AS rule_agreement_on_nonnull_rows_pct
FROM raw_appointment_extract AS r
LEFT JOIN dim_provider AS p ON p.provider_id = r.provider_id
LEFT JOIN dim_clinic AS c ON c.clinic_id = p.clinic_id
WHERE r.clinic_id IS NULL
GROUP BY 1, 2
ORDER BY 1;

/* name: source_reconciliation */
-- Grade the audit against the trusted source table: per field, how many deduplicated extract rows disagree
-- with fact_appointment before and after the cleaning rules?
WITH d AS (
    SELECT *
    FROM (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) AS rn
          FROM raw_appointment_extract AS r)
    WHERE rn = 1
),
c AS (
    SELECT
        d.appointment_id,
        d.clinic_id AS raw_clinic_id,
        d.booked_date AS raw_booked_date,
        d.visit_date AS raw_visit_date,
        d.status AS raw_status,
        d.modality AS raw_modality,
        COALESCE(d.clinic_id, p.clinic_id) AS clean_clinic_id,
        CASE WHEN d.visit_date < d.booked_date THEN d.visit_date ELSE d.booked_date END AS clean_booked_date,
        CASE WHEN d.visit_date < d.booked_date THEN d.booked_date ELSE d.visit_date END AS clean_visit_date,
        CASE lower(replace(replace(d.status, '-', '_'), ' ', '_'))
            WHEN 'noshow' THEN 'no_show' WHEN 'canceled' THEN 'cancelled'
            ELSE lower(replace(replace(d.status, '-', '_'), ' ', '_')) END AS clean_status,
        CASE lower(replace(replace(d.modality, '-', '_'), ' ', '_'))
            WHEN 'audio_only' THEN 'audio'
            ELSE lower(replace(replace(d.modality, '-', '_'), ' ', '_')) END AS clean_modality
    FROM d
    LEFT JOIN dim_provider AS p ON p.provider_id = d.provider_id
),
j AS (
    SELECT c.*, s.clinic_id AS src_clinic_id, s.booked_date AS src_booked_date, s.visit_date AS src_visit_date,
           s.status AS src_status, s.modality AS src_modality,
           CASE WHEN c.clean_visit_date BETWEEN '2024-01-01' AND '2025-12-31' THEN 0 ELSE 1 END AS quarantined
    FROM c
    JOIN fact_appointment AS s ON s.appointment_id = c.appointment_id
)
SELECT 'clinic_id' AS field,
       SUM(raw_clinic_id IS NOT src_clinic_id) AS mismatches_raw,
       SUM(CASE WHEN quarantined = 0 THEN clean_clinic_id IS NOT src_clinic_id ELSE 0 END) AS mismatches_after_cleaning,
       SUM(quarantined) AS quarantined_rows
FROM j
UNION ALL
SELECT 'booked_date', SUM(raw_booked_date <> src_booked_date),
       SUM(CASE WHEN quarantined = 0 THEN clean_booked_date <> src_booked_date ELSE 0 END), SUM(quarantined) FROM j
UNION ALL
SELECT 'visit_date', SUM(raw_visit_date <> src_visit_date),
       SUM(CASE WHEN quarantined = 0 THEN clean_visit_date <> src_visit_date ELSE 0 END), SUM(quarantined) FROM j
UNION ALL
SELECT 'status', SUM(raw_status <> src_status),
       SUM(CASE WHEN quarantined = 0 THEN clean_status <> src_status ELSE 0 END), SUM(quarantined) FROM j
UNION ALL
SELECT 'modality', SUM(raw_modality <> src_modality),
       SUM(CASE WHEN quarantined = 0 THEN clean_modality <> src_modality ELSE 0 END), SUM(quarantined) FROM j
UNION ALL
SELECT 'any field', SUM(raw_clinic_id IS NOT src_clinic_id OR raw_booked_date <> src_booked_date
                        OR raw_visit_date <> src_visit_date OR raw_status <> src_status OR raw_modality <> src_modality),
       SUM(CASE WHEN quarantined = 0 THEN (clean_clinic_id IS NOT src_clinic_id OR clean_booked_date <> src_booked_date
                        OR clean_visit_date <> src_visit_date OR clean_status <> src_status
                        OR clean_modality <> src_modality) ELSE 0 END),
       SUM(quarantined) FROM j;

/* name: quarantine_review */
-- The rows still outside the window after the date swap. Their lead_days field was not damaged, so
-- booked_date + lead_days proposes a visit date; the source table says whether that proposal is right.
WITH d AS (
    SELECT *
    FROM (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) AS rn
          FROM raw_appointment_extract AS r)
    WHERE rn = 1
),
c AS (
    SELECT
        appointment_id,
        lead_days,
        CASE WHEN visit_date < booked_date THEN visit_date ELSE booked_date END AS booked_date,
        CASE WHEN visit_date < booked_date THEN booked_date ELSE visit_date END AS visit_date
    FROM d
),
q AS (
    SELECT c.*, date(c.booked_date, '+' || c.lead_days || ' days') AS proposed_visit_date
    FROM c
    WHERE c.visit_date NOT BETWEEN '2024-01-01' AND '2025-12-31'
)
SELECT
    q.visit_date AS raw_visit_date,
    COUNT(*) AS quarantined_rows,
    MIN(q.booked_date) AS min_booked_date,
    MAX(q.booked_date) AS max_booked_date,
    SUM(q.proposed_visit_date BETWEEN '2024-01-01' AND '2025-12-31') AS proposal_in_window,
    SUM(q.proposed_visit_date = s.visit_date) AS proposal_matches_source
FROM q
JOIN fact_appointment AS s ON s.appointment_id = q.appointment_id
GROUP BY q.visit_date;

/* name: kpi_impact */
-- The same KPIs computed four ways: straight off the raw extract (exact-match filters, duplicates kept),
-- after the cleaning rules (quarantined rows excluded), after also rebuilding quarantined visit dates from
-- lead_days, and from the trusted source for the same appointment IDs.
WITH d AS (
    SELECT *
    FROM (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY appointment_id ORDER BY extract_row_id) AS rn
          FROM raw_appointment_extract AS r)
    WHERE rn = 1
),
c AS (
    SELECT
        d.appointment_id,
        COALESCE(d.clinic_id, p.clinic_id) AS clinic_id,
        CASE WHEN d.visit_date < d.booked_date THEN d.visit_date ELSE d.booked_date END AS booked_date,
        CASE WHEN d.visit_date < d.booked_date THEN d.booked_date ELSE d.visit_date END AS visit_date,
        d.lead_days,
        CASE lower(replace(replace(d.status, '-', '_'), ' ', '_'))
            WHEN 'noshow' THEN 'no_show' WHEN 'canceled' THEN 'cancelled'
            ELSE lower(replace(replace(d.status, '-', '_'), ' ', '_')) END AS status,
        CASE lower(replace(replace(d.modality, '-', '_'), ' ', '_'))
            WHEN 'audio_only' THEN 'audio'
            ELSE lower(replace(replace(d.modality, '-', '_'), ' ', '_')) END AS modality
    FROM d
    LEFT JOIN dim_provider AS p ON p.provider_id = d.provider_id
),
clean AS (
    SELECT * FROM c WHERE visit_date BETWEEN '2024-01-01' AND '2025-12-31'
),
repaired AS (
    -- Optional extra rule: rebuild a quarantined visit date as booked_date + lead_days.
    SELECT appointment_id, clinic_id, booked_date,
           CASE WHEN visit_date BETWEEN '2024-01-01' AND '2025-12-31' THEN visit_date
                ELSE date(booked_date, '+' || lead_days || ' days') END AS visit_date,
           lead_days, status, modality
    FROM c
),
src AS (
    SELECT s.* FROM fact_appointment AS s
    WHERE s.appointment_id IN (SELECT appointment_id FROM raw_appointment_extract)
),
v AS (
    SELECT 1 AS version_order, 'raw extract' AS version,
           COUNT(*) AS rows_used,
           SUM(status IN ('completed', 'no_show')) AS eligible_visits,
           SUM(status = 'no_show') AS no_shows,
           SUM(status = 'completed' AND modality = 'in_person') AS completed_in_person,
           SUM(status = 'completed' AND modality IN ('video', 'audio')) AS completed_virtual,
           SUM(clinic_id IS NULL) AS rows_without_clinic,
           COUNT(DISTINCT substr(visit_date, 1, 7)) AS visit_months
    FROM raw_appointment_extract
    UNION ALL
    SELECT 2, 'cleaned extract', COUNT(*), SUM(status IN ('completed', 'no_show')), SUM(status = 'no_show'),
           SUM(status = 'completed' AND modality = 'in_person'), SUM(status = 'completed' AND modality IN ('video', 'audio')),
           SUM(clinic_id IS NULL), COUNT(DISTINCT substr(visit_date, 1, 7))
    FROM clean
    UNION ALL
    SELECT 3, 'cleaned + lead-day repair', COUNT(*), SUM(status IN ('completed', 'no_show')), SUM(status = 'no_show'),
           SUM(status = 'completed' AND modality = 'in_person'), SUM(status = 'completed' AND modality IN ('video', 'audio')),
           SUM(clinic_id IS NULL), COUNT(DISTINCT substr(visit_date, 1, 7))
    FROM repaired
    UNION ALL
    SELECT 4, 'trusted source', COUNT(*), SUM(status IN ('completed', 'no_show')), SUM(status = 'no_show'),
           SUM(status = 'completed' AND modality = 'in_person'), SUM(status = 'completed' AND modality IN ('video', 'audio')),
           SUM(clinic_id IS NULL), COUNT(DISTINCT substr(visit_date, 1, 7))
    FROM src
)
SELECT
    version_order,
    version,
    rows_used,
    eligible_visits,
    no_shows,
    ROUND(100.0 * no_shows / eligible_visits, 1) AS no_show_rate_pct,
    completed_in_person,
    completed_virtual,
    ROUND(100.0 * completed_virtual / (completed_in_person + completed_virtual), 1) AS virtual_share_pct,
    rows_without_clinic,
    visit_months
FROM v
ORDER BY version_order;
