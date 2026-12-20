-- Day 025: Loose duplicate-patient check: same home clinic, age band, and tightly clustered visit dates
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Pair = two different patient IDs (patient_a < patient_b). All pairs = 8,000 x 7,999 / 2 = 31,996,000.
--   Block = patients sharing a home_clinic_id and an age_band (36 blocks).
--   Visit = any scheduled appointment row, whatever its status (completed, no_show, cancelled).
--   Same clinic = both appointments have the same appointment clinic_id (not necessarily the home clinic).
--   Loose match = the two patients each have a visit at the same clinic on dates at most 3 days apart.
--   Same-day clinic dates = distinct dates on which both patients have a visit at the same clinic.
--   Same-day provider dates = distinct dates on which both patients have a visit with the same provider.
--   Non-PHI profile = sex, payer, rural_flag and the four chronic-condition flags (diabetes, hypertension, heart failure, COPD).
--   Full non-PHI profile match = same sex, payer, rural_flag and all four condition flags.
--   Tight queue = full non-PHI profile match and >= 2 same-day same-clinic dates.
--   HIM review hours = pairs x 3 minutes / 60.
-- Performance: the +/-3-day window is built from an offsets(-3..3) CTE joined to a compact visit CTE
--   (one row per patient, clinic, date, provider, visit type and modality). SQLite builds an automatic
--   covering index on that CTE keyed by visit_date and clinic_id, so each date offset is an index lookup.
-- Every named block repeats the CTEs it needs so it can run on its own.

/* name: screening_funnel */
WITH offsets(k) AS (VALUES (-3),(-2),(-1),(0),(1),(2),(3)),
v AS (
  SELECT f.patient_id, f.clinic_id, f.visit_date, CAST(julianday(f.visit_date) AS INT) AS jd, f.provider_id, f.visit_type, f.modality,
         p.home_clinic_id AS home, p.age_band AS band, p.sex, p.payer_id, p.rural_flag,
         p.has_diabetes, p.has_hypertension, p.has_heart_failure, p.has_copd
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY f.patient_id, f.clinic_id, f.visit_date, f.provider_id, f.visit_type, f.modality
),
cand AS (
  SELECT a.patient_id AS pa, b.patient_id AS pb, a.clinic_id AS cl, a.jd AS jd, o.k AS k, a.provider_id AS pr,
         a.provider_id = b.provider_id AS same_prov,
         a.visit_type = b.visit_type AND a.modality = b.modality AS same_vtmod,
         (a.sex = b.sex AND a.payer_id = b.payer_id) AS sex_payer,
         (a.rural_flag = b.rural_flag AND a.has_diabetes = b.has_diabetes AND a.has_hypertension = b.has_hypertension
            AND a.has_heart_failure = b.has_heart_failure AND a.has_copd = b.has_copd) AS clinical
  FROM offsets o
  CROSS JOIN v a
  CROSS JOIN v b
  WHERE b.jd = a.jd + o.k AND a.clinic_id = b.clinic_id AND a.patient_id < b.patient_id
    AND a.home = b.home AND a.band = b.band
),
pairs AS (
  SELECT c.pa, c.pb,
         COUNT(DISTINCT CASE WHEN c.k = 0 THEN c.jd END) AS sd_clinic_dates,
         COUNT(DISTINCT CASE WHEN c.k = 0 AND c.same_prov THEN c.jd END) AS sd_prov_dates,
         MAX(CASE WHEN c.k = 0 AND c.same_prov AND c.same_vtmod THEN 1 ELSE 0 END) AS vtmod_match,
         MAX(c.sex_payer) AS sex_payer,
         MAX(c.clinical) AS clinical
  FROM cand c
  GROUP BY c.pa, c.pb
),
blocks AS (
  SELECT home_clinic_id, age_band, COUNT(*) AS n FROM dim_patient GROUP BY home_clinic_id, age_band
),
counts AS (
  SELECT 1 AS step_order, 'All patient pairs' AS step,
         (SELECT COUNT(*) FROM dim_patient) * ((SELECT COUNT(*) FROM dim_patient) - 1) / 2 AS pairs
  UNION ALL SELECT 2, 'Same home clinic + age band (blocking)', SUM(n * (n - 1) / 2) FROM blocks
  UNION ALL SELECT 3, 'Loose: >=1 visit within +/-3 days at same clinic', COUNT(*) FROM pairs
  UNION ALL SELECT 4, 'Same-day visit at same clinic', SUM(sd_clinic_dates >= 1) FROM pairs
  UNION ALL SELECT 5, 'Same-day visit with same provider', SUM(sd_prov_dates >= 1) FROM pairs
  UNION ALL SELECT 6, '+ exact sex and payer', SUM(sd_prov_dates >= 1 AND sex_payer) FROM pairs
  UNION ALL SELECT 7, '+ exact rural flag and 4 chronic-condition flags', SUM(sd_prov_dates >= 1 AND sex_payer AND clinical) FROM pairs
  UNION ALL SELECT 8, '+ same visit type and modality', SUM(sd_prov_dates >= 1 AND sex_payer AND clinical AND vtmod_match) FROM pairs
  UNION ALL SELECT 9, '>=2 same-day same-clinic dates + full non-PHI profile', SUM(sd_clinic_dates >= 2 AND sex_payer AND clinical) FROM pairs
  UNION ALL SELECT 10, '>=2 same-day same-provider dates + full non-PHI profile', SUM(sd_prov_dates >= 2 AND sex_payer AND clinical) FROM pairs
)
SELECT step_order, step, pairs,
       ROUND(100.0 * pairs / LAG(pairs) OVER (ORDER BY step_order), 2) AS pct_of_prior_step,
       ROUND(100.0 * pairs / (SELECT pairs FROM counts WHERE step_order = 3), 4) AS pct_of_loose_queue,
       ROUND(pairs * 3.0 / 60, 1) AS him_review_hours,
       ROUND(pairs * 3.0 / 60 / 8, 1) AS him_review_days_8h
FROM counts
ORDER BY step_order;

/* name: by_clinic */
WITH offsets(k) AS (VALUES (-3),(-2),(-1),(0),(1),(2),(3)),
v AS (
  SELECT f.patient_id, f.clinic_id, f.visit_date, CAST(julianday(f.visit_date) AS INT) AS jd, f.provider_id, f.visit_type, f.modality,
         p.home_clinic_id AS home, p.age_band AS band, p.sex, p.payer_id, p.rural_flag,
         p.has_diabetes, p.has_hypertension, p.has_heart_failure, p.has_copd
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY f.patient_id, f.clinic_id, f.visit_date, f.provider_id, f.visit_type, f.modality
),
cand AS (
  SELECT a.patient_id AS pa, b.patient_id AS pb, a.clinic_id AS cl, a.jd AS jd, o.k AS k, a.home AS clinic, a.provider_id AS pr,
         a.provider_id = b.provider_id AS same_prov,
         (a.sex = b.sex AND a.payer_id = b.payer_id) AS sex_payer,
         (a.rural_flag = b.rural_flag AND a.has_diabetes = b.has_diabetes AND a.has_hypertension = b.has_hypertension
            AND a.has_heart_failure = b.has_heart_failure AND a.has_copd = b.has_copd) AS clinical
  FROM offsets o
  CROSS JOIN v a
  CROSS JOIN v b
  WHERE b.jd = a.jd + o.k AND a.clinic_id = b.clinic_id AND a.patient_id < b.patient_id
    AND a.home = b.home AND a.band = b.band
),
pairs AS (
  SELECT c.pa, c.pb, c.clinic,
         COUNT(DISTINCT CASE WHEN c.k = 0 THEN c.jd END) AS sd_clinic_dates,
         COUNT(DISTINCT CASE WHEN c.k = 0 AND c.same_prov THEN c.jd END) AS sd_prov_dates,
         MAX(c.sex_payer) AS sex_payer,
         MAX(c.clinical) AS clinical
  FROM cand c
  GROUP BY c.pa, c.pb
),
pc AS (
  SELECT clinic,
         COUNT(*) AS loose_pairs_3d,
         SUM(sd_clinic_dates >= 1) AS same_day_clinic_pairs,
         SUM(sd_prov_dates >= 1) AS same_day_provider_pairs,
         SUM(sd_prov_dates >= 1 AND sex_payer AND clinical) AS full_profile_same_day_provider_pairs,
         SUM(sd_clinic_dates >= 2 AND sex_payer AND clinical) AS full_profile_2plus_same_day_clinic_pairs,
         SUM(sd_prov_dates >= 2 AND sex_payer AND clinical) AS full_profile_2plus_same_day_provider_pairs
  FROM pairs GROUP BY clinic
),
pts AS (
  SELECT home_clinic_id AS clinic, COUNT(*) AS patients, ROUND(100.0 * AVG(rural_flag), 1) AS rural_pct
  FROM dim_patient GROUP BY home_clinic_id
),
appts AS (
  SELECT p.home_clinic_id AS clinic, COUNT(*) AS total_appts
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY p.home_clinic_id
)
SELECT c.clinic_id, c.clinic_name, c.geography,
       pts.patients, appts.total_appts,
       ROUND(1.0 * appts.total_appts / pts.patients, 2) AS appts_per_patient,
       pts.rural_pct,
       pc.loose_pairs_3d, pc.same_day_clinic_pairs, pc.same_day_provider_pairs,
       pc.full_profile_same_day_provider_pairs,
       pc.full_profile_2plus_same_day_clinic_pairs,
       pc.full_profile_2plus_same_day_provider_pairs,
       ROUND(100.0 * pc.loose_pairs_3d / (SELECT SUM(loose_pairs_3d) FROM pc), 1) AS share_of_loose_pct,
       ROUND(100.0 * pc.full_profile_2plus_same_day_clinic_pairs / (SELECT SUM(full_profile_2plus_same_day_clinic_pairs) FROM pc), 1) AS share_of_tight_queue_pct,
       ROUND(100.0 * pc.full_profile_2plus_same_day_clinic_pairs / pc.loose_pairs_3d, 3) AS tight_per_loose_pct
FROM dim_clinic c
JOIN pts ON pts.clinic = c.clinic_id
JOIN appts ON appts.clinic = c.clinic_id
JOIN pc ON pc.clinic = c.clinic_id
ORDER BY c.clinic_id;

/* name: by_age_band */
WITH offsets(k) AS (VALUES (-3),(-2),(-1),(0),(1),(2),(3)),
v AS (
  SELECT f.patient_id, f.clinic_id, f.visit_date, CAST(julianday(f.visit_date) AS INT) AS jd, f.provider_id, f.visit_type, f.modality,
         p.home_clinic_id AS home, p.age_band AS band, p.sex, p.payer_id, p.rural_flag,
         p.has_diabetes, p.has_hypertension, p.has_heart_failure, p.has_copd
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY f.patient_id, f.clinic_id, f.visit_date, f.provider_id, f.visit_type, f.modality
),
cand AS (
  SELECT a.patient_id AS pa, b.patient_id AS pb, a.jd AS jd, o.k AS k, a.band AS band, a.provider_id AS pr,
         a.provider_id = b.provider_id AS same_prov,
         (a.sex = b.sex AND a.payer_id = b.payer_id) AS sex_payer,
         (a.rural_flag = b.rural_flag AND a.has_diabetes = b.has_diabetes AND a.has_hypertension = b.has_hypertension
            AND a.has_heart_failure = b.has_heart_failure AND a.has_copd = b.has_copd) AS clinical
  FROM offsets o
  CROSS JOIN v a
  CROSS JOIN v b
  WHERE b.jd = a.jd + o.k AND a.clinic_id = b.clinic_id AND a.patient_id < b.patient_id
    AND a.home = b.home AND a.band = b.band
),
pairs AS (
  SELECT c.pa, c.pb, c.band,
         COUNT(DISTINCT CASE WHEN c.k = 0 THEN c.jd END) AS sd_clinic_dates,
         COUNT(DISTINCT CASE WHEN c.k = 0 AND c.same_prov THEN c.jd END) AS sd_prov_dates,
         MAX(c.sex_payer) AS sex_payer,
         MAX(c.clinical) AS clinical
  FROM cand c
  GROUP BY c.pa, c.pb
),
pb AS (
  SELECT band,
         COUNT(*) AS loose_pairs_3d,
         SUM(sd_clinic_dates >= 1) AS same_day_clinic_pairs,
         SUM(sd_prov_dates >= 1) AS same_day_provider_pairs,
         SUM(sd_prov_dates >= 1 AND sex_payer) AS sex_payer_same_day_provider_pairs,
         SUM(sd_prov_dates >= 1 AND sex_payer AND clinical) AS full_profile_same_day_provider_pairs,
         SUM(sd_clinic_dates >= 2 AND sex_payer AND clinical) AS full_profile_2plus_same_day_clinic_pairs
  FROM pairs GROUP BY band
),
pts AS (
  SELECT age_band AS band, COUNT(*) AS patients,
         ROUND(100.0 * AVG(has_diabetes), 1) AS diabetes_pct,
         ROUND(100.0 * AVG(has_hypertension), 1) AS hypertension_pct
  FROM dim_patient GROUP BY age_band
)
SELECT pb.band AS age_band, pts.patients, pts.diabetes_pct, pts.hypertension_pct,
       pb.loose_pairs_3d, pb.same_day_clinic_pairs, pb.same_day_provider_pairs,
       pb.sex_payer_same_day_provider_pairs,
       pb.full_profile_same_day_provider_pairs,
       ROUND(100.0 * pb.full_profile_same_day_provider_pairs / pb.sex_payer_same_day_provider_pairs, 1) AS clinical_retain_pct,
       ROUND(100.0 - 100.0 * pb.full_profile_same_day_provider_pairs / pb.sex_payer_same_day_provider_pairs, 1) AS clinical_eliminated_pct,
       pb.full_profile_2plus_same_day_clinic_pairs
FROM pb JOIN pts ON pts.band = pb.band
ORDER BY CASE pb.band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: top_candidate_pairs */
WITH offsets(k) AS (VALUES (-3),(-2),(-1),(0),(1),(2),(3)),
v AS (
  SELECT f.patient_id, f.clinic_id, f.visit_date, CAST(julianday(f.visit_date) AS INT) AS jd, f.provider_id, f.visit_type, f.modality,
         p.home_clinic_id AS home, p.age_band AS band, p.sex, p.payer_id, p.rural_flag,
         p.has_diabetes, p.has_hypertension, p.has_heart_failure, p.has_copd
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY f.patient_id, f.clinic_id, f.visit_date, f.provider_id, f.visit_type, f.modality
),
cand AS (
  SELECT a.patient_id AS pa, b.patient_id AS pb, a.jd AS jd, o.k AS k, a.home AS clinic, a.band AS band, a.provider_id AS pr,
         a.provider_id = b.provider_id AS same_prov,
         a.visit_type = b.visit_type AND a.modality = b.modality AS same_vtmod,
         (a.sex = b.sex AND a.payer_id = b.payer_id) AS sex_payer,
         (a.rural_flag = b.rural_flag AND a.has_diabetes = b.has_diabetes AND a.has_hypertension = b.has_hypertension
            AND a.has_heart_failure = b.has_heart_failure AND a.has_copd = b.has_copd) AS clinical
  FROM offsets o
  CROSS JOIN v a
  CROSS JOIN v b
  WHERE b.jd = a.jd + o.k AND a.clinic_id = b.clinic_id AND a.patient_id < b.patient_id
    AND a.home = b.home AND a.band = b.band
),
pairs AS (
  SELECT c.pa, c.pb, c.clinic, c.band,
         COUNT(*) AS loose_matches,
         COUNT(DISTINCT CASE WHEN c.k = 0 THEN c.jd END) AS sd_clinic_dates,
         COUNT(DISTINCT CASE WHEN c.k = 0 AND c.same_prov THEN c.jd END) AS sd_prov_dates,
         MAX(CASE WHEN c.k = 0 AND c.same_prov AND c.same_vtmod THEN 1 ELSE 0 END) AS vtmod_match,
         MAX(c.sex_payer) AS sex_payer,
         MAX(c.clinical) AS clinical
  FROM cand c
  GROUP BY c.pa, c.pb
)
SELECT ROW_NUMBER() OVER (ORDER BY pr.sd_prov_dates DESC, pr.sd_clinic_dates DESC,
                                  (x.has_diabetes + x.has_hypertension + x.has_heart_failure + x.has_copd) DESC, pr.pa, pr.pb) AS rank,
       pr.pa AS patient_a, pr.pb AS patient_b, pr.clinic AS home_clinic_id, pr.band AS age_band,
       x.sex, x.payer_id, x.rural_flag,
       x.has_diabetes, x.has_hypertension, x.has_heart_failure, x.has_copd,
       x.has_diabetes + x.has_hypertension + x.has_heart_failure + x.has_copd AS n_conditions,
       pr.loose_matches,
       pr.sd_clinic_dates AS same_day_clinic_dates,
       pr.sd_prov_dates AS same_day_prov_dates,
       pr.vtmod_match AS same_visit_type_modality,
       CASE WHEN pr.sd_prov_dates >= 2 THEN 1 ELSE 0 END AS ge2_same_day_provider
FROM pairs pr
JOIN dim_patient x ON x.patient_id = pr.pa
WHERE pr.sd_clinic_dates >= 2 AND pr.sex_payer AND pr.clinical
ORDER BY rank;

/* name: block_size_summary */
WITH offsets(k) AS (VALUES (-3),(-2),(-1),(0),(1),(2),(3)),
v AS (
  SELECT f.patient_id, f.clinic_id, f.visit_date, CAST(julianday(f.visit_date) AS INT) AS jd, f.provider_id,
         p.home_clinic_id AS home, p.age_band AS band
  FROM fact_appointment f JOIN dim_patient p ON p.patient_id = f.patient_id
  GROUP BY f.patient_id, f.clinic_id, f.visit_date, f.provider_id, f.visit_type, f.modality
),
cand AS (
  SELECT a.patient_id AS pa, b.patient_id AS pb, a.home AS clinic, a.band AS band
  FROM offsets o
  CROSS JOIN v a
  CROSS JOIN v b
  WHERE b.jd = a.jd + o.k AND a.clinic_id = b.clinic_id AND a.patient_id < b.patient_id
    AND a.home = b.home AND a.band = b.band
),
loose AS (
  SELECT clinic, band, COUNT(*) AS loose_pairs_3d FROM (SELECT DISTINCT pa, pb, clinic, band FROM cand) GROUP BY clinic, band
),
blocks AS (
  SELECT p.home_clinic_id AS clinic, p.age_band AS band, COUNT(*) AS patients,
         COUNT(*) * (COUNT(*) - 1) / 2 AS block_pairs,
         (SELECT COUNT(*) FROM fact_appointment f JOIN dim_patient q ON q.patient_id = f.patient_id
           WHERE q.home_clinic_id = p.home_clinic_id AND q.age_band = p.age_band) AS appts
  FROM dim_patient p GROUP BY p.home_clinic_id, p.age_band
)
SELECT b.clinic AS home_clinic_id, b.band AS age_band, b.patients, b.appts,
       ROUND(1.0 * b.appts / b.patients, 2) AS appts_per_patient,
       b.block_pairs,
       COALESCE(l.loose_pairs_3d, 0) AS loose_pairs_3d,
       ROUND(100.0 * COALESCE(l.loose_pairs_3d, 0) / b.block_pairs, 1) AS loose_share_of_block_pct
FROM blocks b LEFT JOIN loose l ON l.clinic = b.clinic AND l.band = b.band
ORDER BY b.clinic, CASE b.band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;
