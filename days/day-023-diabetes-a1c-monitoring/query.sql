-- Day 023: Diabetes A1C monitoring: share of patients with diabetes who have a result in the calendar year
-- (HEDIS/CMS-style logic for a portfolio exercise, not an official HEDIS or CMS measure specification.)
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Denominator = patients with is_denominator = 1 for measure_id 'diabetes_a1c_tested' in the calendar year
--     (measure_period '2024' or '2025'). In this data that is every patient with dim_patient.has_diabetes = 1.
--   Numerator = denominator patients with is_numerator = 1 (at least one A1C result in the year).
--   Monitoring rate = numerator / denominator.
--   result_value = the A1C result (%) for tested patients; NULL when there is no result.
--   as_of_date = the result date for tested patients. For untested patients it is a placeholder date, not used.
--   Poor control (HEDIS-style) = latest A1C above 9.0% OR no A1C result in the year. Controlled = below 8.0%.
--   Missed opportunity = an untested patient who still had at least one completed visit (any clinic) that year.
--   Target = an illustrative internal goal of 85%, not a published benchmark.
--   Segments use dim_patient attributes: home clinic, age band, payer, rural_flag, sex.
-- Wilson 95% intervals are computed in the notebook from the counts below.
-- Every named block repeats the CTE it needs so it can run on its own.

/* name: data_check */
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested'
)
SELECT
  (SELECT COUNT(*) FROM f) AS a1c_rows,
  (SELECT COUNT(*) FROM f WHERE measure_period = '2024') AS rows_2024,
  (SELECT COUNT(*) FROM f WHERE measure_period = '2025') AS rows_2025,
  (SELECT COUNT(*) FROM dim_patient WHERE has_diabetes = 1) AS patients_with_diabetes,
  (SELECT COUNT(*) FROM dim_patient) AS all_patients,
  (SELECT COUNT(*) FROM (SELECT measure_period, patient_id FROM f GROUP BY 1, 2 HAVING COUNT(*) > 1)) AS duplicate_patient_years,
  (SELECT COUNT(*) FROM f WHERE is_denominator <> 1) AS rows_not_in_denominator,
  (SELECT COUNT(*) FROM f WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = f.patient_id)) AS rows_without_patient,
  (SELECT COUNT(*) FROM f JOIN dim_patient p ON p.patient_id = f.patient_id WHERE p.has_diabetes <> 1) AS rows_patient_without_diabetes_flag,
  (SELECT COUNT(*) FROM dim_patient p, (SELECT '2024' AS y UNION ALL SELECT '2025') yrs
     WHERE p.has_diabetes = 1
       AND NOT EXISTS (SELECT 1 FROM f WHERE f.patient_id = p.patient_id AND f.measure_period = yrs.y)) AS diabetes_patient_years_missing,
  (SELECT COUNT(*) FROM f WHERE is_numerator = 1 AND result_value IS NULL) AS tested_without_value,
  (SELECT COUNT(*) FROM f WHERE is_numerator = 0 AND result_value IS NOT NULL) AS untested_with_value,
  (SELECT COUNT(*) FROM f WHERE is_numerator = 1 AND substr(as_of_date, 1, 4) <> measure_period) AS results_outside_year,
  (SELECT MIN(result_value) FROM f WHERE is_numerator = 1) AS min_a1c,
  (SELECT MAX(result_value) FROM f WHERE is_numerator = 1) AS max_a1c,
  (SELECT MIN(as_of_date) FROM f WHERE is_numerator = 1 AND measure_period = '2025') AS first_result_2025,
  (SELECT MAX(as_of_date) FROM f WHERE is_numerator = 1 AND measure_period = '2025') AS last_result_2025;

/* name: by_year */
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
)
SELECT measure_period AS year,
       COUNT(*) AS denominator,
       SUM(is_numerator) AS tested,
       COUNT(*) - SUM(is_numerator) AS not_tested,
       ROUND(100.0 * SUM(is_numerator) / COUNT(*), 1) AS monitoring_rate_pct
FROM f
GROUP BY measure_period
ORDER BY measure_period;

/* name: year_transitions */
-- Pair each patient's 2024 and 2025 rows.
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
),
pairs AS (
  SELECT a.patient_id, a.is_numerator AS t2024, b.is_numerator AS t2025
  FROM f a JOIN f b ON b.patient_id = a.patient_id AND a.measure_period = '2024' AND b.measure_period = '2025'
),
lab AS (
  SELECT CASE WHEN t2024 = 1 AND t2025 = 1 THEN 'Tested both years'
              WHEN t2024 = 1 AND t2025 = 0 THEN 'Tested 2024 only'
              WHEN t2024 = 0 AND t2025 = 1 THEN 'Tested 2025 only'
              ELSE 'Tested neither year' END AS pattern,
         CASE WHEN t2024 = 1 AND t2025 = 1 THEN 1 WHEN t2024 = 1 THEN 2 WHEN t2025 = 1 THEN 3 ELSE 4 END AS sort_order
  FROM pairs
)
SELECT pattern, COUNT(*) AS patients,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM pairs), 1) AS share_pct
FROM lab
GROUP BY pattern, sort_order
ORDER BY sort_order;

/* name: missed_opportunities */
-- Untested patients split by whether they had a completed visit (any clinic) in the same calendar year.
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
),
vis AS (
  SELECT patient_id, substr(visit_date, 1, 4) AS year,
         COUNT(*) AS completed_visits,
         SUM(CASE WHEN visit_type = 'chronic_followup' THEN 1 ELSE 0 END) AS chronic_followups
  FROM fact_appointment
  WHERE status = 'completed'
  GROUP BY patient_id, substr(visit_date, 1, 4)
)
SELECT f.measure_period AS year,
       COUNT(*) - SUM(f.is_numerator) AS not_tested,
       SUM(CASE WHEN f.is_numerator = 0 AND v.completed_visits > 0 THEN 1 ELSE 0 END) AS not_tested_with_visit,
       SUM(CASE WHEN f.is_numerator = 0 AND v.chronic_followups > 0 THEN 1 ELSE 0 END) AS not_tested_with_chronic_followup,
       SUM(CASE WHEN f.is_numerator = 0 AND v.completed_visits IS NULL THEN 1 ELSE 0 END) AS not_tested_no_visit,
       SUM(CASE WHEN f.is_numerator = 0 THEN COALESCE(v.completed_visits, 0) ELSE 0 END) AS visits_by_untested,
       ROUND(100.0 * SUM(CASE WHEN f.is_numerator = 0 AND v.completed_visits > 0 THEN 1 ELSE 0 END)
             / (COUNT(*) - SUM(f.is_numerator)), 1) AS pct_untested_with_visit,
       ROUND(100.0 * SUM(CASE WHEN f.is_numerator = 1 AND v.completed_visits > 0 THEN 1 ELSE 0 END)
             / SUM(f.is_numerator), 1) AS pct_tested_with_visit
FROM f
LEFT JOIN vis v ON v.patient_id = f.patient_id AND v.year = f.measure_period
GROUP BY f.measure_period
ORDER BY f.measure_period;

/* name: by_clinic */
WITH f AS (
  SELECT q.*, p.home_clinic_id
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'diabetes_a1c_tested' AND q.is_denominator = 1
),
vis AS (
  SELECT DISTINCT patient_id FROM fact_appointment
  WHERE status = 'completed' AND substr(visit_date, 1, 4) = '2025'
),
c AS (
  SELECT home_clinic_id AS clinic_id,
         SUM(CASE WHEN measure_period = '2025' THEN 1 ELSE 0 END) AS denominator_2025,
         SUM(CASE WHEN measure_period = '2024' THEN is_numerator ELSE 0 END) AS tested_2024,
         SUM(CASE WHEN measure_period = '2025' THEN is_numerator ELSE 0 END) AS tested_2025,
         ROUND(100.0 * SUM(CASE WHEN measure_period = '2024' THEN is_numerator ELSE 0 END)
               / SUM(CASE WHEN measure_period = '2024' THEN 1 ELSE 0 END), 1) AS rate_2024_pct,
         ROUND(100.0 * SUM(CASE WHEN measure_period = '2025' THEN is_numerator ELSE 0 END)
               / SUM(CASE WHEN measure_period = '2025' THEN 1 ELSE 0 END), 1) AS rate_2025_pct,
         SUM(CASE WHEN measure_period = '2025' AND is_numerator = 0 THEN 1 ELSE 0 END) AS not_tested_2025,
         SUM(CASE WHEN measure_period = '2025' AND is_numerator = 0
                   AND patient_id IN (SELECT patient_id FROM vis) THEN 1 ELSE 0 END) AS not_tested_with_visit_2025
  FROM f
  GROUP BY home_clinic_id
)
SELECT c.clinic_id, d.clinic_name, d.geography, c.denominator_2025,
       c.tested_2024, c.rate_2024_pct, c.tested_2025, c.rate_2025_pct,
       ROUND(c.rate_2025_pct - c.rate_2024_pct, 1) AS change_pts,
       c.not_tested_2025, c.not_tested_with_visit_2025,
       RANK() OVER (ORDER BY c.rate_2025_pct DESC) AS rank_2025
FROM c JOIN dim_clinic d ON d.clinic_id = c.clinic_id
ORDER BY c.clinic_id;

/* name: by_segment */
-- Long format: one row per dimension and segment, both years.
WITH f AS (
  SELECT q.measure_period, q.is_numerator, p.age_band, p.sex, p.rural_flag, py.payer_name
  FROM fact_quality_event q
  JOIN dim_patient p ON p.patient_id = q.patient_id
  JOIN dim_payer py ON py.payer_id = p.payer_id
  WHERE q.measure_id = 'diabetes_a1c_tested' AND q.is_denominator = 1
),
seg AS (
  SELECT 'Age band' AS dimension, 1 AS dim_order, age_band AS segment,
         CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3
                       WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END AS seg_order,
         measure_period, is_numerator FROM f
  UNION ALL
  SELECT 'Payer', 2, payer_name,
         CASE payer_name WHEN 'Medicare FFS' THEN 1 WHEN 'Medicaid' THEN 2 WHEN 'Summit PPO' THEN 3
                         WHEN 'Birch HMO' THEN 4 ELSE 5 END,
         measure_period, is_numerator FROM f
  UNION ALL
  SELECT 'Residence', 3, CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END,
         CASE WHEN rural_flag = 1 THEN 2 ELSE 1 END, measure_period, is_numerator FROM f
  UNION ALL
  SELECT 'Sex', 4, CASE sex WHEN 'F' THEN 'Female' ELSE 'Male' END,
         CASE sex WHEN 'F' THEN 1 ELSE 2 END, measure_period, is_numerator FROM f
)
SELECT dimension, segment,
       SUM(CASE WHEN measure_period = '2025' THEN 1 ELSE 0 END) AS denominator,
       SUM(CASE WHEN measure_period = '2024' THEN is_numerator ELSE 0 END) AS tested_2024,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2024' THEN is_numerator ELSE 0 END)
             / SUM(CASE WHEN measure_period = '2024' THEN 1 ELSE 0 END), 1) AS rate_2024_pct,
       SUM(CASE WHEN measure_period = '2025' THEN is_numerator ELSE 0 END) AS tested_2025,
       ROUND(100.0 * SUM(CASE WHEN measure_period = '2025' THEN is_numerator ELSE 0 END)
             / SUM(CASE WHEN measure_period = '2025' THEN 1 ELSE 0 END), 1) AS rate_2025_pct,
       SUM(CASE WHEN measure_period = '2025' AND is_numerator = 0 THEN 1 ELSE 0 END) AS not_tested_2025
FROM seg
GROUP BY dimension, dim_order, segment, seg_order
ORDER BY dim_order, seg_order;

/* name: result_bands */
-- Every denominator patient in one band: tested patients by A1C result, plus the untested.
WITH f AS (
  SELECT measure_period,
         CASE WHEN is_numerator = 0 THEN 'No result'
              WHEN result_value < 7.0 THEN 'Below 7.0%'
              WHEN result_value < 8.0 THEN '7.0%-7.9%'
              WHEN result_value <= 9.0 THEN '8.0%-9.0%'
              ELSE 'Above 9.0%' END AS a1c_band,
         CASE WHEN is_numerator = 0 THEN 5
              WHEN result_value < 7.0 THEN 1
              WHEN result_value < 8.0 THEN 2
              WHEN result_value <= 9.0 THEN 3 ELSE 4 END AS band_order
  FROM fact_quality_event
  WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
)
SELECT measure_period AS year, a1c_band, COUNT(*) AS patients,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY measure_period), 1) AS share_of_denominator_pct
FROM f
GROUP BY measure_period, a1c_band, band_order
ORDER BY measure_period, band_order;

/* name: poor_control */
-- HEDIS-style poor control: A1C above 9.0% or no result. How much of it is a testing gap?
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
)
SELECT measure_period AS year,
       COUNT(*) AS denominator,
       SUM(CASE WHEN is_numerator = 1 AND result_value < 8.0 THEN 1 ELSE 0 END) AS controlled_below_8,
       SUM(CASE WHEN is_numerator = 1 AND result_value > 9.0 THEN 1 ELSE 0 END) AS tested_above_9,
       SUM(CASE WHEN is_numerator = 0 THEN 1 ELSE 0 END) AS no_result,
       SUM(CASE WHEN is_numerator = 0 OR result_value > 9.0 THEN 1 ELSE 0 END) AS poor_control_or_missing,
       ROUND(100.0 * SUM(CASE WHEN is_numerator = 1 AND result_value < 8.0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS controlled_pct,
       ROUND(100.0 * SUM(CASE WHEN is_numerator = 0 OR result_value > 9.0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS poor_control_pct,
       ROUND(100.0 * SUM(CASE WHEN is_numerator = 1 AND result_value > 9.0 THEN 1 ELSE 0 END) / SUM(is_numerator), 1) AS above_9_among_tested_pct,
       ROUND(100.0 * SUM(CASE WHEN is_numerator = 0 THEN 1 ELSE 0 END)
             / SUM(CASE WHEN is_numerator = 0 OR result_value > 9.0 THEN 1 ELSE 0 END), 1) AS missing_share_of_poor_control_pct
FROM f
GROUP BY measure_period
ORDER BY measure_period;

/* name: cumulative_by_month */
-- Share of the year's denominator with a result by the end of each month.
WITH f AS (
  SELECT * FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1
),
months AS (
  SELECT 1 AS m, 'Jan' AS month_name UNION ALL SELECT 2, 'Feb' UNION ALL SELECT 3, 'Mar' UNION ALL SELECT 4, 'Apr'
  UNION ALL SELECT 5, 'May' UNION ALL SELECT 6, 'Jun' UNION ALL SELECT 7, 'Jul' UNION ALL SELECT 8, 'Aug'
  UNION ALL SELECT 9, 'Sep' UNION ALL SELECT 10, 'Oct' UNION ALL SELECT 11, 'Nov' UNION ALL SELECT 12, 'Dec'
),
yrs AS (
  SELECT measure_period AS year, COUNT(*) AS denominator FROM f GROUP BY measure_period
),
monthly AS (
  SELECT measure_period AS year, CAST(strftime('%m', as_of_date) AS INTEGER) AS m, COUNT(*) AS tested_in_month
  FROM f WHERE is_numerator = 1
  GROUP BY 1, 2
)
SELECT y.year, mo.m AS month_num, mo.month_name,
       COALESCE(mt.tested_in_month, 0) AS tested_in_month,
       SUM(COALESCE(mt.tested_in_month, 0)) OVER (PARTITION BY y.year ORDER BY mo.m) AS cumulative_tested,
       ROUND(100.0 * SUM(COALESCE(mt.tested_in_month, 0)) OVER (PARTITION BY y.year ORDER BY mo.m) / y.denominator, 1) AS cumulative_rate_pct
FROM yrs y
CROSS JOIN months mo
LEFT JOIN monthly mt ON mt.year = y.year AND mt.m = mo.m
ORDER BY y.year, mo.m;

/* name: gap_to_target */
-- 2025: extra tested patients needed to reach an illustrative 85% goal, against the missed opportunities.
WITH f AS (
  SELECT q.*, p.home_clinic_id
  FROM fact_quality_event q JOIN dim_patient p ON p.patient_id = q.patient_id
  WHERE q.measure_id = 'diabetes_a1c_tested' AND q.is_denominator = 1 AND q.measure_period = '2025'
),
vis AS (
  SELECT DISTINCT patient_id FROM fact_appointment
  WHERE status = 'completed' AND substr(visit_date, 1, 4) = '2025'
),
g AS (
  SELECT home_clinic_id AS grp, 2 AS sort_order, COUNT(*) AS denominator, SUM(is_numerator) AS tested,
         SUM(CASE WHEN is_numerator = 0 AND patient_id IN (SELECT patient_id FROM vis) THEN 1 ELSE 0 END) AS missed_with_visit
  FROM f GROUP BY home_clinic_id
  UNION ALL
  SELECT 'All clinics', 1, COUNT(*), SUM(is_numerator),
         SUM(CASE WHEN is_numerator = 0 AND patient_id IN (SELECT patient_id FROM vis) THEN 1 ELSE 0 END)
  FROM f
)
SELECT grp AS clinic, denominator, tested,
       ROUND(100.0 * tested / denominator, 1) AS rate_pct,
       MAX(0, CAST(0.85 * denominator AS INTEGER) + (0.85 * denominator > CAST(0.85 * denominator AS INTEGER)) - tested) AS extra_needed_for_85pct,
       missed_with_visit,
       ROUND(100.0 * (tested + missed_with_visit) / denominator, 1) AS rate_if_missed_visits_tested_pct
FROM g
ORDER BY sort_order, grp;
