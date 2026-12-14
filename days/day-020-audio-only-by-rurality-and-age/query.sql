-- Day 020: Audio-only use and in-person versus virtual mix by rurality and age band
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Completed visits only (cancelled and no-show visits are not delivered care).
--   Virtual = modality 'video' or 'audio'. Virtual share = virtual / completed.
--   Audio share of virtual = audio / (video + audio): how virtual care is delivered.
--   Rural = dim_patient.rural_flag = 1 (where the patient lives), not the clinic's geography.
-- Wilson 95% intervals are computed in the notebook from the counts below.
-- Every named block repeats the CTE it needs so it can run on its own.

/* name: data_check */
SELECT
  (SELECT COUNT(*) FROM fact_appointment) AS appointments,
  (SELECT COUNT(*) FROM fact_appointment WHERE status = 'completed') AS completed_visits,
  (SELECT COUNT(*) FROM fact_appointment WHERE modality NOT IN ('in_person', 'video', 'audio')) AS unexpected_modality,
  (SELECT COUNT(*) FROM fact_appointment a WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = a.patient_id)) AS appts_without_patient,
  (SELECT COUNT(*) FROM dim_patient WHERE rural_flag NOT IN (0, 1) OR rural_flag IS NULL) AS patients_bad_rural_flag,
  (SELECT COUNT(*) FROM dim_patient WHERE rural_flag = 1) AS rural_patients,
  (SELECT COUNT(*) FROM dim_patient WHERE rural_flag = 0) AS urban_patients,
  (SELECT COUNT(DISTINCT age_band) FROM dim_patient) AS age_bands;

/* name: overall */
WITH v AS (
  SELECT a.modality FROM fact_appointment a WHERE a.status = 'completed'
)
SELECT COUNT(*) AS completed_visits,
       SUM(modality = 'in_person') AS in_person,
       SUM(modality = 'video') AS video,
       SUM(modality = 'audio') AS audio,
       SUM(modality IN ('video', 'audio')) AS virtual,
       ROUND(100.0 * SUM(modality = 'in_person') / COUNT(*), 1) AS in_person_pct,
       ROUND(100.0 * SUM(modality = 'video') / COUNT(*), 1) AS video_pct,
       ROUND(100.0 * SUM(modality = 'audio') / COUNT(*), 1) AS audio_pct,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct
FROM v;

/* name: by_rurality */
WITH v AS (
  SELECT a.modality, p.rural_flag, a.patient_id
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END AS patient_residence,
       COUNT(*) AS completed_visits,
       SUM(modality = 'in_person') AS in_person,
       SUM(modality = 'video') AS video,
       SUM(modality = 'audio') AS audio,
       SUM(modality IN ('video', 'audio')) AS virtual,
       ROUND(100.0 * SUM(modality = 'in_person') / COUNT(*), 1) AS in_person_pct,
       ROUND(100.0 * SUM(modality = 'video') / COUNT(*), 1) AS video_pct,
       ROUND(100.0 * SUM(modality = 'audio') / COUNT(*), 1) AS audio_pct,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct,
       COUNT(DISTINCT patient_id) AS patients,
       COUNT(DISTINCT CASE WHEN modality = 'audio' THEN patient_id END) AS patients_with_audio_visit
FROM v
GROUP BY rural_flag
ORDER BY rural_flag;

/* name: by_age_band */
WITH v AS (
  SELECT a.modality, p.age_band
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT age_band,
       COUNT(*) AS completed_visits,
       SUM(modality = 'in_person') AS in_person,
       SUM(modality = 'video') AS video,
       SUM(modality = 'audio') AS audio,
       ROUND(100.0 * SUM(modality = 'in_person') / COUNT(*), 1) AS in_person_pct,
       ROUND(100.0 * SUM(modality = 'video') / COUNT(*), 1) AS video_pct,
       ROUND(100.0 * SUM(modality = 'audio') / COUNT(*), 1) AS audio_pct,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct
FROM v
GROUP BY age_band
ORDER BY CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: rurality_x_age */
WITH v AS (
  SELECT a.modality, p.age_band, p.rural_flag
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END AS patient_residence,
       age_band,
       COUNT(*) AS completed_visits,
       SUM(modality = 'in_person') AS in_person,
       SUM(modality = 'video') AS video,
       SUM(modality = 'audio') AS audio,
       SUM(modality IN ('video', 'audio')) AS virtual,
       ROUND(100.0 * SUM(modality = 'in_person') / COUNT(*), 1) AS in_person_pct,
       ROUND(100.0 * SUM(modality = 'video') / COUNT(*), 1) AS video_pct,
       ROUND(100.0 * SUM(modality = 'audio') / COUNT(*), 1) AS audio_pct,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct
FROM v
GROUP BY rural_flag, age_band
ORDER BY rural_flag, CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: by_clinic */
WITH v AS (
  SELECT a.modality, a.clinic_id, p.rural_flag
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT v.clinic_id, c.clinic_name, c.geography,
       COUNT(*) AS completed_visits,
       ROUND(100.0 * AVG(v.rural_flag), 1) AS rural_patient_visits_pct,
       ROUND(100.0 * SUM(v.modality = 'in_person') / COUNT(*), 1) AS in_person_pct,
       ROUND(100.0 * SUM(v.modality = 'video') / COUNT(*), 1) AS video_pct,
       ROUND(100.0 * SUM(v.modality = 'audio') / COUNT(*), 1) AS audio_pct,
       ROUND(100.0 * SUM(v.modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(v.modality = 'audio') / SUM(v.modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(v.modality = 'audio') / SUM(v.modality IN ('video', 'audio')) DESC) AS audio_share_rank
FROM v
JOIN dim_clinic c ON c.clinic_id = v.clinic_id
GROUP BY v.clinic_id
ORDER BY audio_share_rank;

/* name: by_year_rurality */
WITH v AS (
  SELECT a.modality, p.rural_flag, CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT year,
       CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END AS patient_residence,
       COUNT(*) AS completed_visits,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct
FROM v
GROUP BY year, rural_flag
ORDER BY rural_flag, year;

/* name: by_visit_type_rurality */
WITH v AS (
  SELECT a.modality, p.rural_flag, a.visit_type
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT visit_type,
       CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban / suburban' END AS patient_residence,
       COUNT(*) AS completed_visits,
       ROUND(100.0 * SUM(modality IN ('video', 'audio')) / COUNT(*), 1) AS virtual_pct,
       SUM(modality IN ('video', 'audio')) AS virtual,
       SUM(modality = 'audio') AS audio,
       ROUND(100.0 * SUM(modality = 'audio') / SUM(modality IN ('video', 'audio')), 1) AS audio_share_of_virtual_pct
FROM v
GROUP BY visit_type, rural_flag
ORDER BY visit_type, rural_flag;

/* name: audio_concentration */
-- Share of all audio-only visits that come from rural patients and from patients aged 75+.
WITH v AS (
  SELECT a.modality, p.rural_flag, p.age_band
  FROM fact_appointment a JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT SUM(modality = 'audio') AS audio_visits,
       SUM(modality = 'audio' AND rural_flag = 1) AS audio_visits_rural,
       ROUND(100.0 * SUM(modality = 'audio' AND rural_flag = 1) / SUM(modality = 'audio'), 1) AS rural_share_of_audio_pct,
       ROUND(100.0 * SUM(rural_flag = 1) / COUNT(*), 1) AS rural_share_of_completed_pct,
       SUM(modality = 'audio' AND age_band = '75+') AS audio_visits_75plus,
       ROUND(100.0 * SUM(modality = 'audio' AND age_band = '75+') / SUM(modality = 'audio'), 1) AS share_75plus_of_audio_pct,
       ROUND(100.0 * SUM(age_band = '75+') / COUNT(*), 1) AS share_75plus_of_completed_pct,
       SUM(modality = 'audio' AND (rural_flag = 1 OR age_band = '75+')) AS audio_visits_rural_or_75plus,
       ROUND(100.0 * SUM(modality = 'audio' AND (rural_flag = 1 OR age_band = '75+')) / SUM(modality = 'audio'), 1) AS rural_or_75plus_share_of_audio_pct,
       ROUND(100.0 * SUM(rural_flag = 1 OR age_band = '75+') / COUNT(*), 1) AS rural_or_75plus_share_of_completed_pct
FROM v;
