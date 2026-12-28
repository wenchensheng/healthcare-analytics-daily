-- Day 035: chronic-condition multimorbidity burden
-- Chronic-condition count = number of the four condition flags on dim_patient
-- (diabetes, hypertension, heart failure, COPD) that equal 1. Range 0-3.
-- Window: all synthetic activity in 2024-2025.
-- Patient-level use is built once in a CTE of grouped joins (no correlated subqueries).

/* name: data_check */
SELECT (SELECT COUNT(*) FROM dim_patient) AS patients,
       (SELECT COUNT(*) FROM fact_appointment) AS appointments,
       (SELECT SUM(status = 'completed') FROM fact_appointment) AS completed_visits,
       (SELECT SUM(status = 'no_show') FROM fact_appointment) AS no_shows,
       (SELECT SUM(status = 'cancelled') FROM fact_appointment) AS cancelled,
       (SELECT COUNT(*) FROM fact_inpatient_stay) AS inpatient_stays,
       (SELECT COUNT(DISTINCT patient_id) FROM fact_inpatient_stay) AS patients_with_stay,
       (SELECT COUNT(*) FROM fact_appointment a LEFT JOIN dim_patient p ON p.patient_id = a.patient_id
         WHERE p.patient_id IS NULL) AS appts_unmatched_patient,
       (SELECT COUNT(*) FROM fact_inpatient_stay s LEFT JOIN dim_patient p ON p.patient_id = s.patient_id
         WHERE p.patient_id IS NULL) AS stays_unmatched_patient,
       (SELECT COUNT(*) FROM dim_patient
         WHERE has_diabetes NOT IN (0, 1) OR has_hypertension NOT IN (0, 1)
            OR has_heart_failure NOT IN (0, 1) OR has_copd NOT IN (0, 1)
            OR has_diabetes IS NULL OR has_hypertension IS NULL
            OR has_heart_failure IS NULL OR has_copd IS NULL) AS bad_condition_flags,
       (SELECT MAX(has_diabetes + has_hypertension + has_heart_failure + has_copd) FROM dim_patient) AS max_condition_count,
       (SELECT COUNT(*) FROM dim_patient p
         WHERE p.patient_id NOT IN (SELECT patient_id FROM fact_appointment)) AS patients_without_appointment;

/* name: patient_level */
-- One row per patient: condition count plus outpatient and inpatient use.
WITH appt AS (
    SELECT patient_id,
           SUM(status = 'completed') AS completed_visits,
           SUM(status = 'no_show') AS no_shows,
           SUM(status = 'cancelled') AS cancelled,
           SUM(status = 'completed' AND visit_type = 'chronic_followup') AS chronic_followup_completed
    FROM fact_appointment
    GROUP BY patient_id
),
stay AS (
    SELECT patient_id,
           COUNT(*) AS stays,
           SUM(los_days) AS bed_days
    FROM fact_inpatient_stay
    GROUP BY patient_id
)
SELECT p.patient_id,
       p.age_band,
       p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS condition_count,
       COALESCE(a.completed_visits, 0) AS completed_visits,
       COALESCE(a.no_shows, 0) AS no_shows,
       COALESCE(a.cancelled, 0) AS cancelled,
       COALESCE(a.chronic_followup_completed, 0) AS chronic_followup_completed,
       COALESCE(s.stays, 0) AS inpatient_stays,
       COALESCE(s.bed_days, 0) AS bed_days
FROM dim_patient p
LEFT JOIN appt a ON a.patient_id = p.patient_id
LEFT JOIN stay s ON s.patient_id = p.patient_id
ORDER BY p.patient_id;

/* name: by_condition_count */
WITH appt AS (
    SELECT patient_id,
           SUM(status = 'completed') AS completed_visits,
           SUM(status = 'no_show') AS no_shows,
           SUM(status = 'cancelled') AS cancelled,
           SUM(status = 'completed' AND visit_type = 'chronic_followup') AS chronic_fu
    FROM fact_appointment
    GROUP BY patient_id
),
stay AS (
    SELECT patient_id, COUNT(*) AS stays, SUM(los_days) AS bed_days
    FROM fact_inpatient_stay
    GROUP BY patient_id
),
pl AS (
    SELECT p.patient_id,
           p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS cc,
           COALESCE(a.completed_visits, 0) AS completed_visits,
           COALESCE(a.no_shows, 0) AS no_shows,
           COALESCE(a.cancelled, 0) AS cancelled,
           COALESCE(a.chronic_fu, 0) AS chronic_fu,
           COALESCE(s.stays, 0) AS stays,
           COALESCE(s.bed_days, 0) AS bed_days
    FROM dim_patient p
    LEFT JOIN appt a ON a.patient_id = p.patient_id
    LEFT JOIN stay s ON s.patient_id = p.patient_id
)
SELECT cc AS condition_count,
       COUNT(*) AS patients,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_patients_pct,
       SUM(completed_visits) AS completed_visits,
       ROUND(100.0 * SUM(completed_visits) / SUM(SUM(completed_visits)) OVER (), 1) AS share_of_completed_pct,
       ROUND(1.0 * SUM(completed_visits) / COUNT(*), 2) AS completed_per_patient,
       ROUND(1.0 * SUM(completed_visits + no_shows + cancelled) / COUNT(*), 2) AS scheduled_per_patient,
       ROUND(100.0 * SUM(no_shows) / SUM(completed_visits + no_shows), 1) AS no_show_rate_pct,
       ROUND(100.0 * SUM(chronic_fu) / SUM(completed_visits), 1) AS chronic_followup_share_pct,
       SUM(stays > 0) AS patients_admitted,
       ROUND(100.0 * SUM(stays > 0) / COUNT(*), 1) AS admission_rate_pct,
       SUM(stays) AS inpatient_stays,
       ROUND(100.0 * SUM(stays) / SUM(SUM(stays)) OVER (), 1) AS share_of_stays_pct,
       ROUND(100.0 * SUM(stays) / COUNT(*), 1) AS stays_per_100_patients,
       SUM(stays >= 2) AS patients_2plus_stays,
       ROUND(100.0 * SUM(stays >= 2) / COUNT(*), 1) AS repeat_stay_rate_pct,
       SUM(bed_days) AS bed_days,
       ROUND(100.0 * SUM(bed_days) / SUM(SUM(bed_days)) OVER (), 1) AS share_of_bed_days_pct,
       ROUND(100.0 * SUM(bed_days) / COUNT(*), 1) AS bed_days_per_100_patients
FROM pl
GROUP BY cc
ORDER BY cc;

/* name: multimorbidity_summary */
-- Patients with 2 or more of the four conditions vs patients with 0 or 1.
WITH appt AS (
    SELECT patient_id, SUM(status = 'completed') AS completed_visits
    FROM fact_appointment
    GROUP BY patient_id
),
stay AS (
    SELECT patient_id, COUNT(*) AS stays, SUM(los_days) AS bed_days
    FROM fact_inpatient_stay
    GROUP BY patient_id
),
pl AS (
    SELECT CASE WHEN p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd >= 2
                THEN '2+ conditions' ELSE '0-1 conditions' END AS grp,
           COALESCE(a.completed_visits, 0) AS completed_visits,
           COALESCE(s.stays, 0) AS stays,
           COALESCE(s.bed_days, 0) AS bed_days
    FROM dim_patient p
    LEFT JOIN appt a ON a.patient_id = p.patient_id
    LEFT JOIN stay s ON s.patient_id = p.patient_id
)
SELECT grp,
       COUNT(*) AS patients,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_patients_pct,
       SUM(completed_visits) AS completed_visits,
       ROUND(100.0 * SUM(completed_visits) / SUM(SUM(completed_visits)) OVER (), 1) AS share_of_completed_pct,
       ROUND(1.0 * SUM(completed_visits) / COUNT(*), 2) AS completed_per_patient,
       SUM(stays > 0) AS patients_admitted,
       ROUND(100.0 * SUM(stays > 0) / COUNT(*), 1) AS admission_rate_pct,
       SUM(stays) AS inpatient_stays,
       ROUND(100.0 * SUM(stays) / SUM(SUM(stays)) OVER (), 1) AS share_of_stays_pct,
       SUM(bed_days) AS bed_days,
       ROUND(100.0 * SUM(bed_days) / SUM(SUM(bed_days)) OVER (), 1) AS share_of_bed_days_pct
FROM pl
GROUP BY grp
ORDER BY grp DESC;

/* name: by_age_and_count */
-- Age check: condition counts rise with age, and so does admission risk.
WITH appt AS (
    SELECT patient_id, SUM(status = 'completed') AS completed_visits
    FROM fact_appointment
    GROUP BY patient_id
),
stay AS (
    SELECT patient_id, COUNT(*) AS stays
    FROM fact_inpatient_stay
    GROUP BY patient_id
),
pl AS (
    SELECT p.age_band,
           p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS cc,
           COALESCE(a.completed_visits, 0) AS completed_visits,
           COALESCE(s.stays, 0) AS stays
    FROM dim_patient p
    LEFT JOIN appt a ON a.patient_id = p.patient_id
    LEFT JOIN stay s ON s.patient_id = p.patient_id
)
SELECT age_band,
       cc AS condition_count,
       COUNT(*) AS patients,
       ROUND(1.0 * SUM(completed_visits) / COUNT(*), 2) AS completed_per_patient,
       SUM(stays > 0) AS patients_admitted,
       ROUND(100.0 * SUM(stays > 0) / COUNT(*), 1) AS admission_rate_pct
FROM pl
GROUP BY age_band, cc
ORDER BY CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3
                       WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END, cc;

/* name: by_condition_combination */
-- Which conditions sit behind each count.
WITH appt AS (
    SELECT patient_id, SUM(status = 'completed') AS completed_visits
    FROM fact_appointment
    GROUP BY patient_id
),
stay AS (
    SELECT patient_id, COUNT(*) AS stays
    FROM fact_inpatient_stay
    GROUP BY patient_id
),
pl AS (
    SELECT p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS cc,
           CASE
             WHEN p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd = 0 THEN 'none'
             ELSE RTRIM(
               CASE WHEN p.has_diabetes = 1 THEN 'diabetes + ' ELSE '' END ||
               CASE WHEN p.has_hypertension = 1 THEN 'hypertension + ' ELSE '' END ||
               CASE WHEN p.has_heart_failure = 1 THEN 'heart failure + ' ELSE '' END ||
               CASE WHEN p.has_copd = 1 THEN 'COPD + ' ELSE '' END, ' +')
           END AS conditions,
           COALESCE(a.completed_visits, 0) AS completed_visits,
           COALESCE(s.stays, 0) AS stays
    FROM dim_patient p
    LEFT JOIN appt a ON a.patient_id = p.patient_id
    LEFT JOIN stay s ON s.patient_id = p.patient_id
)
SELECT cc AS condition_count,
       conditions,
       COUNT(*) AS patients,
       ROUND(1.0 * SUM(completed_visits) / COUNT(*), 2) AS completed_per_patient,
       SUM(stays > 0) AS patients_admitted,
       ROUND(100.0 * SUM(stays > 0) / COUNT(*), 1) AS admission_rate_pct,
       SUM(stays) AS inpatient_stays,
       ROUND(100.0 * SUM(stays) / COUNT(*), 1) AS stays_per_100_patients
FROM pl
GROUP BY cc, conditions
ORDER BY cc, patients DESC;
