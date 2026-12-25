-- Day 031: Inpatient length of stay by principal condition and discharge disposition, with long-stay outliers
-- Data: shared/clinic.db (synthetic Amber Ridge Health, one hospital, admissions Jan 2024-Dec 2025).
--
-- Rules:
--   * One row of fact_inpatient_stay = one stay. LOS = los_days (checked against discharge - admission).
--   * All stays are kept, including transfers and in-hospital deaths; disposition is shown separately.
--   * Median = middle value (average of the two middle values for an even count).
--   * P90 = nearest-rank 90th percentile within the principal condition.
--   * Long-stay outlier = LOS strictly above the condition's P90.
--   * Flat rule (for comparison only) = LOS of 7 days or more, whatever the condition.

/* name: data_check */
SELECT COUNT(*) AS stays,
       COUNT(DISTINCT patient_id) AS patients,
       COUNT(DISTINCT principal_condition) AS conditions,
       SUM(principal_condition IS NULL OR discharge_disposition IS NULL OR los_days IS NULL) AS missing_values,
       SUM(los_days <> CAST(julianday(discharge_date) - julianday(admission_date) AS INTEGER)) AS los_date_mismatches,
       MIN(los_days) AS min_los, MAX(los_days) AS max_los,
       SUM(los_days) AS bed_days,
       ROUND(AVG(los_days), 2) AS mean_los,
       MIN(admission_date) AS first_admission, MAX(discharge_date) AS last_discharge
FROM fact_inpatient_stay;

/* name: by_condition */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT principal_condition,
       COUNT(*) AS stays,
       SUM(los_days) AS bed_days,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_stays_pct,
       ROUND(100.0 * SUM(los_days) / SUM(SUM(los_days)) OVER (), 1) AS share_of_bed_days_pct,
       ROUND(AVG(los_days), 2) AS mean_los,
       MAX(median_los) AS median_los,
       MAX(p90_los) AS p90_los,
       MAX(los_days) AS max_los
FROM flagged
GROUP BY principal_condition
ORDER BY mean_los DESC;

/* name: long_stay_by_condition */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT principal_condition,
       MAX(p90_los) AS p90_los,
       COUNT(*) AS stays,
       SUM(long_stay) AS long_stays,
       ROUND(100.0 * SUM(long_stay) / COUNT(*), 1) AS long_stay_pct,
       SUM(long_stay * los_days) AS long_stay_bed_days,
       SUM(long_stay * (los_days - p90_los)) AS days_above_p90,
       SUM(flat_7_day) AS flat_7_day_stays,
       ROUND(100.0 * SUM(flat_7_day) / COUNT(*), 1) AS flat_7_day_pct
FROM flagged
GROUP BY principal_condition
ORDER BY flat_7_day_pct DESC, principal_condition;

/* name: long_stay_total */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT COUNT(*) AS stays,
       SUM(long_stay) AS long_stays,
       ROUND(100.0 * SUM(long_stay) / COUNT(*), 1) AS long_stay_pct,
       SUM(long_stay * los_days) AS long_stay_bed_days,
       ROUND(100.0 * SUM(long_stay * los_days) / SUM(los_days), 1) AS long_stay_share_of_bed_days_pct,
       SUM(long_stay * (los_days - p90_los)) AS days_above_p90,
       SUM(flat_7_day) AS flat_7_day_stays,
       SUM(flat_7_day AND principal_condition = 'sepsis') AS flat_7_day_sepsis_stays,
       SUM(long_stay AND principal_condition = 'sepsis') AS long_stay_sepsis_stays,
       SUM(long_stay AND flat_7_day) AS flagged_by_both,
       SUM(long_stay AND NOT flat_7_day) AS condition_rule_only,
       SUM(flat_7_day AND NOT long_stay) AS flat_rule_only
FROM flagged;

/* name: by_disposition */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT discharge_disposition,
       COUNT(*) AS stays,
       SUM(los_days) AS bed_days,
       ROUND(AVG(los_days), 2) AS mean_los,
       ROUND(AVG(mean_los), 2) AS expected_los_for_condition_mix,
       ROUND(AVG(los_days - mean_los), 2) AS difference_days,
       SUM(long_stay) AS long_stays,
       ROUND(100.0 * SUM(long_stay) / COUNT(*), 1) AS long_stay_pct
FROM flagged
GROUP BY discharge_disposition
ORDER BY stays DESC;

/* name: condition_by_disposition */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT principal_condition, discharge_disposition,
       COUNT(*) AS stays,
       ROUND(AVG(los_days), 2) AS mean_los,
       SUM(long_stay) AS long_stays
FROM flagged
GROUP BY principal_condition, discharge_disposition
ORDER BY principal_condition, discharge_disposition;

/* name: by_year */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT principal_condition,
       SUM(admission_date < '2025-01-01') AS stays_2024,
       ROUND(AVG(CASE WHEN admission_date < '2025-01-01' THEN los_days END), 2) AS mean_los_2024,
       SUM(admission_date >= '2025-01-01') AS stays_2025,
       ROUND(AVG(CASE WHEN admission_date >= '2025-01-01' THEN los_days END), 2) AS mean_los_2025
FROM flagged
GROUP BY principal_condition
ORDER BY principal_condition;

/* name: los_distribution */
SELECT principal_condition, los_days, COUNT(*) AS stays
FROM fact_inpatient_stay
GROUP BY principal_condition, los_days
ORDER BY principal_condition, los_days;

/* name: long_stay_worklist */
WITH ranked AS (
    SELECT stay_id, patient_id, principal_condition, discharge_disposition, admission_date, discharge_date, los_days,
           ROW_NUMBER() OVER (PARTITION BY principal_condition ORDER BY los_days, stay_id) AS rn,
           COUNT(*)     OVER (PARTITION BY principal_condition) AS n
    FROM fact_inpatient_stay
),
bench AS (
    SELECT principal_condition,
           AVG(los_days) AS mean_los,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN los_days END) AS median_los,
           MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN los_days END) AS p90_los
    FROM ranked
    GROUP BY principal_condition
),
flagged AS (
    SELECT r.*, b.mean_los, b.median_los, b.p90_los,
           CASE WHEN r.los_days > b.p90_los THEN 1 ELSE 0 END AS long_stay,
           CASE WHEN r.los_days >= 7 THEN 1 ELSE 0 END AS flat_7_day
    FROM ranked r
    JOIN bench b ON b.principal_condition = r.principal_condition
)
SELECT stay_id, principal_condition, discharge_disposition, admission_date, discharge_date,
       los_days, p90_los, los_days - p90_los AS days_above_p90
FROM flagged
WHERE long_stay = 1
ORDER BY days_above_p90 DESC, los_days DESC, stay_id;
