-- Day 017: Patient retention: return primary-care visit within 12 months of an index visit
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Primary-care visit = a row of fact_appointment at a dim_clinic site with site_type 'primary_care'.
--   Index visit = each patient's first completed primary-care visit in calendar 2024 (ties broken by
--     appointment_id). Using 2024 only means every index visit has a full 365-day follow-up window
--     inside the data (which ends 2025-12-31).
--   Returned = at least one completed primary-care visit 1 to 365 days after the index date, at any clinic.
--     Same-day second visits do not count as a return.
--   Non-returners split into 'booked_not_kept' (had a follow-up appointment in the window but every one
--     was a no-show or cancellation) and 'not_rebooked' (no appointment of any status in the window).
-- Every named block below repeats the same cohort CTE so it can run on its own.

/* name: cohort_check */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
)
SELECT
  (SELECT COUNT(*) FROM fact_appointment) AS appointments,
  (SELECT COUNT(*) FROM fact_appointment a LEFT JOIN dim_clinic c ON c.clinic_id = a.clinic_id
     WHERE c.clinic_id IS NULL OR c.site_type <> 'primary_care') AS non_primary_care_appts,
  (SELECT COUNT(*) FROM fact_appointment WHERE status = 'completed') AS completed_visits,
  (SELECT COUNT(DISTINCT patient_id) FROM fact_appointment WHERE status = 'completed') AS patients_with_completed_visit,
  (SELECT COUNT(*) FROM idx) AS index_patients,
  (SELECT COUNT(*) FROM (SELECT appointment_id FROM fact_appointment GROUP BY appointment_id HAVING COUNT(*) > 1)) AS duplicate_appointment_ids,
  (SELECT COUNT(*) FROM fact_appointment a WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = a.patient_id)) AS orphan_patient_ids,
  (SELECT COUNT(*) FROM fact_appointment WHERE visit_date < booked_date) AS visit_before_booking,
  (SELECT COUNT(*) FROM fact_appointment WHERE visit_date NOT BETWEEN '2024-01-01' AND '2025-12-31') AS out_of_window,
  (SELECT COUNT(DISTINCT a.patient_id) FROM idx i JOIN pc_appt a
     ON a.patient_id = i.patient_id AND a.visit_date = i.visit_date
     AND a.appointment_id <> i.appointment_id AND a.status = 'completed') AS same_day_second_visit_patients,
  (SELECT MAX(date(visit_date, '+365 days')) FROM idx) AS last_window_end;

/* name: overall */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
),
ranked AS (
  SELECT days_to_return,
         ROW_NUMBER() OVER (ORDER BY days_to_return) AS rn,
         COUNT(*) OVER () AS n
  FROM cls WHERE returned = 1
),
med AS (
  SELECT
    AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN days_to_return END) AS median_days_to_return,
    MIN(CASE WHEN rn >= 0.25 * n THEN days_to_return END) AS p25_days_to_return,
    MIN(CASE WHEN rn >= 0.75 * n THEN days_to_return END) AS p75_days_to_return
  FROM ranked
),
late AS (
  SELECT COUNT(DISTINCT c.patient_id) AS returned_after_12m
  FROM cls c
  JOIN pc_appt a ON a.patient_id = c.patient_id
  WHERE c.returned = 0 AND a.status = 'completed' AND a.visit_date > date(c.visit_date, '+365 days')
),
first_ret AS (
  SELECT c.patient_id, c.clinic_id AS index_clinic, a.clinic_id AS return_clinic,
         ROW_NUMBER() OVER (PARTITION BY c.patient_id ORDER BY a.visit_date, a.appointment_id) AS rn
  FROM cls c
  JOIN pc_appt a ON a.patient_id = c.patient_id
  WHERE c.returned = 1 AND a.status = 'completed'
    AND a.visit_date > c.visit_date AND a.visit_date <= date(c.visit_date, '+365 days')
)
SELECT
  COUNT(*) AS index_patients,
  SUM(returned) AS returned_12m,
  ROUND(100.0 * SUM(returned) / COUNT(*), 1) AS return_rate_pct,
  COUNT(*) - SUM(returned) AS not_returned,
  ROUND(100.0 * (COUNT(*) - SUM(returned)) / COUNT(*), 1) AS not_returned_pct,
  SUM(outcome = 'booked_not_kept') AS booked_not_kept,
  SUM(outcome = 'not_rebooked') AS not_rebooked,
  ROUND(100.0 * SUM(outcome = 'booked_not_kept') / (COUNT(*) - SUM(returned)), 1) AS booked_not_kept_share_of_lost_pct,
  (SELECT median_days_to_return FROM med) AS median_days_to_return,
  (SELECT p25_days_to_return FROM med) AS p25_days_to_return,
  (SELECT p75_days_to_return FROM med) AS p75_days_to_return,
  (SELECT returned_after_12m FROM late) AS returned_after_12m,
  COUNT(*) - SUM(returned) - (SELECT returned_after_12m FROM late) AS not_back_by_end_2025,
  (SELECT ROUND(100.0 * SUM(index_clinic = return_clinic) / COUNT(*), 1) FROM first_ret WHERE rn = 1) AS first_return_same_clinic_pct,
  ROUND(1.0 * SUM(fu_completed) / SUM(returned), 2) AS completed_fu_visits_per_returner
FROM cls;

/* name: return_curve */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
),
marks(days) AS (VALUES (30), (60), (90), (120), (180), (270), (365))
SELECT m.days,
       SUM(CASE WHEN c.days_to_return <= m.days THEN 1 ELSE 0 END) AS returned_by_day,
       COUNT(*) AS index_patients,
       ROUND(100.0 * SUM(CASE WHEN c.days_to_return <= m.days THEN 1 ELSE 0 END) / COUNT(*), 1) AS cumulative_return_pct
FROM marks m CROSS JOIN cls c
GROUP BY m.days
ORDER BY m.days;

/* name: by_clinic */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
),
fu_clinic AS (
  SELECT c.clinic_id,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS fu_kept_or_missed,
         COUNT(f.status) AS fu_appts
  FROM cls c LEFT JOIN fu f ON f.patient_id = c.patient_id
  GROUP BY c.clinic_id
),
g AS (
  SELECT c.clinic_id, d.clinic_name, d.geography,
         COUNT(*) AS index_patients,
         SUM(returned) AS returned,
         SUM(outcome = 'booked_not_kept') AS booked_not_kept,
         SUM(outcome = 'not_rebooked') AS not_rebooked
  FROM cls c JOIN dim_clinic d ON d.clinic_id = c.clinic_id
  GROUP BY c.clinic_id, d.clinic_name, d.geography
)
SELECT g.clinic_id, g.clinic_name, g.geography, g.index_patients, g.returned,
       ROUND(100.0 * g.returned / g.index_patients, 1) AS return_rate_pct,
       g.booked_not_kept,
       ROUND(100.0 * g.booked_not_kept / g.index_patients, 1) AS booked_not_kept_pct,
       g.not_rebooked,
       ROUND(100.0 * g.not_rebooked / g.index_patients, 1) AS not_rebooked_pct,
       ROUND(100.0 * fc.fu_no_shows / fc.fu_kept_or_missed, 1) AS fu_no_show_rate_pct,
       ROUND(1.0 * fc.fu_appts / g.index_patients, 2) AS fu_appts_per_patient,
       ROUND(100.0 * (g.index_patients - g.returned) / SUM(g.index_patients - g.returned) OVER (), 1) AS share_of_network_lost_pct,
       RANK() OVER (ORDER BY 1.0 * g.returned / g.index_patients DESC) AS return_rank
FROM g JOIN fu_clinic fc ON fc.clinic_id = g.clinic_id
ORDER BY g.clinic_id;

/* name: by_segment */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
),
seg AS (
  SELECT 'index_visit_type' AS dimension, visit_type AS segment, returned FROM cls
  UNION ALL SELECT 'index_modality', modality, returned FROM cls
  UNION ALL SELECT 'clinic_geography', d.geography, returned FROM cls c JOIN dim_clinic d ON d.clinic_id = c.clinic_id
  UNION ALL SELECT 'patient_rural', CASE p.rural_flag WHEN 1 THEN 'rural' ELSE 'non_rural' END, returned
            FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id
  UNION ALL SELECT 'age_band', p.age_band, returned FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id
  UNION ALL SELECT 'payer_type', y.payer_type, returned
            FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id JOIN dim_payer y ON y.payer_id = p.payer_id
  UNION ALL SELECT 'index_quarter', '2024-Q' || ((CAST(strftime('%m', visit_date) AS INTEGER) + 2) / 3), returned FROM cls
)
SELECT dimension, segment, COUNT(*) AS index_patients, SUM(returned) AS returned,
       ROUND(100.0 * SUM(returned) / COUNT(*), 1) AS return_rate_pct
FROM seg
GROUP BY dimension, segment
ORDER BY dimension, segment;

/* name: geography_by_rurality */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
idx AS (
  SELECT appointment_id, patient_id, clinic_id, visit_date, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY visit_date, appointment_id) AS rn
    FROM pc_appt a
    WHERE a.status = 'completed' AND a.visit_date BETWEEN '2024-01-01' AND '2024-12-31'
  )
  WHERE rn = 1
),
fu AS (
  SELECT i.patient_id, a.clinic_id, a.status,
         CAST(julianday(a.visit_date) - julianday(i.visit_date) AS INTEGER) AS gap_days
  FROM idx i
  JOIN pc_appt a ON a.patient_id = i.patient_id
  WHERE a.visit_date > i.visit_date
    AND a.visit_date <= date(i.visit_date, '+365 days')
),
outcome AS (
  SELECT i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date,
         MAX(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS returned,
         MIN(CASE WHEN f.status = 'completed' THEN f.gap_days END) AS days_to_return,
         MAX(CASE WHEN f.status IN ('no_show', 'cancelled') THEN 1 ELSE 0 END) AS had_missed,
         COUNT(f.status) AS fu_appts,
         SUM(CASE WHEN f.status = 'no_show' THEN 1 ELSE 0 END) AS fu_no_shows,
         SUM(CASE WHEN f.status = 'completed' THEN 1 ELSE 0 END) AS fu_completed
  FROM idx i
  LEFT JOIN fu f ON f.patient_id = i.patient_id
  GROUP BY i.patient_id, i.clinic_id, i.visit_type, i.modality, i.visit_date
),
cls AS (
  SELECT o.*,
         CASE WHEN returned = 1 THEN 'returned'
              WHEN had_missed = 1 THEN 'booked_not_kept'
              ELSE 'not_rebooked' END AS outcome
  FROM outcome o
)
SELECT d.geography AS clinic_geography,
       CASE p.rural_flag WHEN 1 THEN 'rural' ELSE 'non_rural' END AS patient_rurality,
       COUNT(*) AS index_patients, SUM(returned) AS returned,
       ROUND(100.0 * SUM(returned) / COUNT(*), 1) AS return_rate_pct,
       ROUND(1.0 * SUM(fu_appts) / COUNT(*), 2) AS fu_appts_per_patient
FROM cls c
JOIN dim_clinic d ON d.clinic_id = c.clinic_id
JOIN dim_patient p ON p.patient_id = c.patient_id
GROUP BY d.geography, p.rural_flag
ORDER BY d.geography, p.rural_flag;
