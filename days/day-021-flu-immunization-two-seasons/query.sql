-- Day 021: Influenza immunization rate among eligible patients, two seasons (CMS-style logic, not an official CMS spec)
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Denominator = patients with is_denominator = 1 for measure_id 'influenza_immunization' in the season.
--     Here every patient is in the denominator (8,000 per season).
--   Numerator = denominator patients with is_numerator = 1 (immunized in the season).
--   Rate = numerator / denominator.
--   as_of_date = the immunization date for numerator rows; for patients not immunized it is the season's
--     evaluation end date (2025-03-31 for 2024-25, 2025-12-31 for 2025-26).
--   Seasons are not the same length in this data: 2024-25 runs Sep 2024 - Mar 2025, 2025-26 only Sep - Dec 2025.
--     Same-point comparisons use Sep 1 - Dec 31 of each season.
-- Wilson 95% intervals are computed in the notebook from the counts below.
-- Every named block repeats the CTE it needs so it can run on its own.

/* name: data_check */
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'influenza_immunization'
)
SELECT
  (SELECT COUNT(*) FROM f) AS flu_rows,
  (SELECT COUNT(*) FROM f WHERE measure_period = '2024-25') AS rows_2024_25,
  (SELECT COUNT(*) FROM f WHERE measure_period = '2025-26') AS rows_2025_26,
  (SELECT COUNT(*) FROM (SELECT measure_period, patient_id FROM f GROUP BY 1, 2 HAVING COUNT(*) > 1)) AS duplicate_patient_seasons,
  (SELECT COUNT(*) FROM f WHERE is_denominator <> 1) AS rows_not_in_denominator,
  (SELECT COUNT(*) FROM f WHERE is_numerator NOT IN (0, 1)) AS bad_numerator_flags,
  (SELECT COUNT(*) FROM f WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = f.patient_id)) AS rows_without_patient,
  (SELECT COUNT(DISTINCT patient_id) FROM f WHERE measure_period = '2024-25') AS patients_2024_25,
  (SELECT COUNT(DISTINCT patient_id) FROM f WHERE measure_period = '2025-26') AS patients_2025_26,
  (SELECT MIN(as_of_date) FROM f WHERE measure_period = '2024-25' AND is_numerator = 1) AS first_shot_2024_25,
  (SELECT MAX(as_of_date) FROM f WHERE measure_period = '2024-25' AND is_numerator = 1) AS last_shot_2024_25,
  (SELECT MIN(as_of_date) FROM f WHERE measure_period = '2025-26' AND is_numerator = 1) AS first_shot_2025_26,
  (SELECT MAX(as_of_date) FROM f WHERE measure_period = '2025-26' AND is_numerator = 1) AS last_shot_2025_26,
  (SELECT COUNT(DISTINCT as_of_date) FROM f WHERE measure_period = '2024-25' AND is_numerator = 0) AS not_immunized_dates_2024_25,
  (SELECT MIN(as_of_date) FROM f WHERE measure_period = '2024-25' AND is_numerator = 0) AS not_immunized_date_2024_25,
  (SELECT MIN(as_of_date) FROM f WHERE measure_period = '2025-26' AND is_numerator = 0) AS not_immunized_date_2025_26;

/* name: by_season */
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'influenza_immunization' AND is_denominator = 1
)
SELECT measure_period AS season,
       COUNT(*) AS denominator,
       SUM(is_numerator) AS numerator,
       COUNT(*) - SUM(is_numerator) AS not_immunized,
       ROUND(100.0 * SUM(is_numerator) / COUNT(*), 1) AS immunization_rate_pct
FROM f
GROUP BY measure_period
ORDER BY measure_period;

/* name: same_point_dec31 */
-- Immunizations recorded from Sep 1 to Dec 31 of each season, over the full season denominator.
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'influenza_immunization' AND is_denominator = 1
),
d AS (
  SELECT measure_period, COUNT(*) AS denominator FROM f GROUP BY measure_period
)
SELECT f.measure_period AS season,
       d.denominator,
       SUM(CASE WHEN f.is_numerator = 1 AND f.as_of_date <= substr(f.measure_period, 1, 4) || '-12-31' THEN 1 ELSE 0 END) AS immunized_by_dec31,
       SUM(f.is_numerator) AS immunized_full_record,
       ROUND(100.0 * SUM(CASE WHEN f.is_numerator = 1 AND f.as_of_date <= substr(f.measure_period, 1, 4) || '-12-31' THEN 1 ELSE 0 END) / d.denominator, 1) AS rate_by_dec31_pct,
       ROUND(100.0 * SUM(f.is_numerator) / d.denominator, 1) AS rate_full_record_pct
FROM f JOIN d ON d.measure_period = f.measure_period
GROUP BY f.measure_period
ORDER BY f.measure_period;

/* name: monthly_cumulative */
-- Cumulative immunizations by month of season (month 1 = September), as a share of the denominator.
WITH f AS (
  SELECT *,
         (CAST(strftime('%Y', as_of_date) AS INTEGER) - CAST(substr(measure_period, 1, 4) AS INTEGER)) * 12
           + CAST(strftime('%m', as_of_date) AS INTEGER) - 9 + 1 AS season_month
  FROM fact_quality_event
  WHERE measure_id = 'influenza_immunization' AND is_denominator = 1
),
months AS (
  SELECT 1 AS season_month, 'Sep' AS month_name UNION ALL SELECT 2, 'Oct' UNION ALL SELECT 3, 'Nov'
  UNION ALL SELECT 4, 'Dec' UNION ALL SELECT 5, 'Jan' UNION ALL SELECT 6, 'Feb' UNION ALL SELECT 7, 'Mar'
),
seasons AS (SELECT DISTINCT measure_period FROM f),
grid AS (SELECT s.measure_period, m.season_month, m.month_name FROM seasons s CROSS JOIN months m)
SELECT g.measure_period AS season, g.season_month, g.month_name,
       (SELECT COUNT(*) FROM f WHERE f.measure_period = g.measure_period) AS denominator,
       (SELECT COUNT(*) FROM f WHERE f.measure_period = g.measure_period AND f.is_numerator = 1 AND f.season_month = g.season_month) AS immunized_in_month,
       (SELECT COUNT(*) FROM f WHERE f.measure_period = g.measure_period AND f.is_numerator = 1 AND f.season_month <= g.season_month) AS immunized_cumulative,
       ROUND(100.0 * (SELECT COUNT(*) FROM f WHERE f.measure_period = g.measure_period AND f.is_numerator = 1 AND f.season_month <= g.season_month)
             / (SELECT COUNT(*) FROM f WHERE f.measure_period = g.measure_period), 1) AS cumulative_rate_pct
FROM grid g
WHERE NOT (g.measure_period = '2025-26' AND g.season_month > 4)
ORDER BY g.measure_period, g.season_month;

/* name: by_age_band */
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.age_band
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'influenza_immunization' AND q.is_denominator = 1
)
SELECT age_band,
       SUM(measure_period = '2024-25') AS denominator_2024_25,
       SUM(CASE WHEN measure_period = '2024-25' THEN is_numerator ELSE 0 END) AS numerator_2024_25,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2024-25' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2024-25'), 1) AS rate_2024_25_pct,
       SUM(measure_period = '2025-26') AS denominator_2025_26,
       SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) AS numerator_2025_26,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2025-26'), 1) AS rate_2025_26_pct
FROM f
GROUP BY age_band
ORDER BY CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: by_clinic */
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.home_clinic_id
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'influenza_immunization' AND q.is_denominator = 1
)
SELECT f.home_clinic_id AS clinic_id, c.clinic_name, c.geography,
       SUM(measure_period = '2024-25') AS denominator_2024_25,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2024-25' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2024-25'), 1) AS rate_2024_25_pct,
       SUM(measure_period = '2025-26') AS denominator_2025_26,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2025-26'), 1) AS rate_2025_26_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2025-26') DESC) AS rank_2025_26
FROM f JOIN dim_clinic c ON c.clinic_id = f.home_clinic_id
GROUP BY f.home_clinic_id
ORDER BY rank_2025_26;

/* name: by_payer */
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.payer_id
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'influenza_immunization' AND q.is_denominator = 1
)
SELECT y.payer_name,
       SUM(measure_period = '2024-25') AS denominator_2024_25,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2024-25' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2024-25'), 1) AS rate_2024_25_pct,
       SUM(measure_period = '2025-26') AS denominator_2025_26,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2025-26'), 1) AS rate_2025_26_pct
FROM f JOIN dim_payer y ON y.payer_id = f.payer_id
GROUP BY y.payer_id
ORDER BY y.payer_name;

/* name: by_rurality */
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.rural_flag
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'influenza_immunization' AND q.is_denominator = 1
)
SELECT CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END AS patient_residence,
       SUM(measure_period = '2024-25') AS denominator_2024_25,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2024-25' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2024-25'), 1) AS rate_2024_25_pct,
       SUM(measure_period = '2025-26') AS denominator_2025_26,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2025-26' THEN is_numerator ELSE 0 END) / SUM(measure_period = '2025-26'), 1) AS rate_2025_26_pct
FROM f
GROUP BY rural_flag
ORDER BY rural_flag;

/* name: season_transitions */
-- Each patient's immunization pattern across the two seasons (patient self-join on patient_id).
WITH s1 AS (
  SELECT patient_id, is_numerator FROM fact_quality_event
  WHERE measure_id = 'influenza_immunization' AND measure_period = '2024-25' AND is_denominator = 1
),
s2 AS (
  SELECT patient_id, is_numerator FROM fact_quality_event
  WHERE measure_id = 'influenza_immunization' AND measure_period = '2025-26' AND is_denominator = 1
),
paired AS (
  SELECT s1.patient_id, s1.is_numerator AS n1, s2.is_numerator AS n2
  FROM s1 JOIN s2 ON s2.patient_id = s1.patient_id
),
cls AS (
  SELECT patient_id,
         CASE WHEN n1 = 1 AND n2 = 1 THEN 'Both seasons'
              WHEN n1 = 1 AND n2 = 0 THEN 'Only 2024-25'
              WHEN n1 = 0 AND n2 = 1 THEN 'Only 2025-26'
              ELSE 'Neither season' END AS pattern,
         CASE WHEN n1 = 1 AND n2 = 1 THEN 1 WHEN n1 = 1 THEN 2 WHEN n2 = 1 THEN 3 ELSE 4 END AS ord
  FROM paired
)
SELECT pattern,
       COUNT(*) AS patients,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM cls), 1) AS share_pct
FROM cls
GROUP BY pattern, ord
ORDER BY ord;

/* name: repeat_by_age */
-- Of patients immunized in 2024-25, the share immunized again in 2025-26, by age band.
WITH s1 AS (
  SELECT patient_id, is_numerator FROM fact_quality_event
  WHERE measure_id = 'influenza_immunization' AND measure_period = '2024-25' AND is_denominator = 1
),
s2 AS (
  SELECT patient_id, is_numerator FROM fact_quality_event
  WHERE measure_id = 'influenza_immunization' AND measure_period = '2025-26' AND is_denominator = 1
)
SELECT p.age_band,
       COUNT(*) AS patients,
       SUM(s1.is_numerator) AS immunized_2024_25,
       SUM(CASE WHEN s1.is_numerator = 1 AND s2.is_numerator = 1 THEN 1 ELSE 0 END) AS immunized_both,
       ROUND(100.0 * SUM(CASE WHEN s1.is_numerator = 1 AND s2.is_numerator = 1 THEN 1 ELSE 0 END) / SUM(s1.is_numerator), 1) AS repeat_rate_pct,
       SUM(CASE WHEN s1.is_numerator = 0 AND s2.is_numerator = 0 THEN 1 ELSE 0 END) AS immunized_neither,
       ROUND(100.0 * SUM(CASE WHEN s1.is_numerator = 0 AND s2.is_numerator = 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS neither_share_pct
FROM s1
JOIN s2 ON s2.patient_id = s1.patient_id
JOIN dim_patient p ON p.patient_id = s1.patient_id
GROUP BY p.age_band
ORDER BY CASE p.age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: gap_to_targets */
-- Extra immunizations needed to reach 60% overall and, for each age band, to reach 60% in 2025-26.
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.age_band
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'influenza_immunization' AND q.measure_period = '2025-26' AND q.is_denominator = 1
)
SELECT 'All patients' AS age_band, 0 AS sort_key, COUNT(*) AS denominator, SUM(is_numerator) AS numerator,
       ROUND(100.0 * SUM(is_numerator) / COUNT(*), 1) AS rate_pct,
       MAX(0, CAST(0.60 * COUNT(*) + 0.999999 AS INTEGER) - SUM(is_numerator)) AS extra_needed_for_60pct
FROM f
UNION ALL
SELECT age_band, CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END, COUNT(*), SUM(is_numerator),
       ROUND(100.0 * SUM(is_numerator) / COUNT(*), 1),
       MAX(0, CAST(0.60 * COUNT(*) + 0.999999 AS INTEGER) - SUM(is_numerator))
FROM f
GROUP BY age_band
ORDER BY sort_key;
