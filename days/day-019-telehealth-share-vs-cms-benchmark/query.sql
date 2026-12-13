-- Day 019: Telehealth share at Amber Ridge versus a CMS national Medicare telehealth benchmark
-- (Clinic tables are generic synthetic inventions, not Epic's schema. The CMS figures are public aggregate data.)
-- Definitions:
--   Telehealth (virtual) visit = a completed appointment with modality 'video' or 'audio'.
--   Visit share = virtual completed visits / completed visits.
--   Patient share = patients with at least one virtual completed visit in the period / patients with at least one
--     completed visit in the period. This is the closest match to the CMS measure, which counts beneficiaries.
--   CMS benchmark = public CMS Medicare Telehealth Trends, national: beneficiaries with at least one telehealth
--     service / beneficiaries with at least one telehealth-eligible service, in the period.
-- The CMS rows used here are copied into the cms CTE from shared/public/cms_medicare_telehealth_national.csv;
-- the notebook checks that the two match.
-- Every named block repeats the CTEs it needs so it can run on its own.

/* name: data_check */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT
  (SELECT COUNT(*) FROM fact_appointment) AS appointments,
  (SELECT COUNT(*) FROM visits) AS completed_visits,
  (SELECT COUNT(*) FROM fact_appointment WHERE modality NOT IN ('in_person', 'video', 'audio')) AS unexpected_modality,
  (SELECT COUNT(*) FROM fact_appointment a WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = a.patient_id)) AS appts_without_patient,
  (SELECT COUNT(DISTINCT patient_id) FROM visits) AS patients_with_completed_visit,
  (SELECT MIN(visit_date) FROM visits) AS first_visit_date,
  (SELECT MAX(visit_date) FROM visits) AS last_visit_date,
  (SELECT COUNT(*) FROM visits WHERE year = 2024) AS completed_2024,
  (SELECT COUNT(*) FROM visits WHERE year = 2025) AS completed_2025;

/* name: ar_by_year */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
py AS (
  SELECT CAST(year AS TEXT) AS year, COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits GROUP BY year
)
SELECT year, completed_visits, virtual_visits,
       ROUND(100.0 * virtual_visits / completed_visits, 1) AS visit_share_pct,
       patients, patients_virtual,
       ROUND(100.0 * patients_virtual / patients, 1) AS patient_share_pct
FROM py
UNION ALL
SELECT 'Both years', COUNT(*), SUM(is_virtual),
       ROUND(100.0 * SUM(is_virtual) / COUNT(*), 1),
       COUNT(DISTINCT patient_id), COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END),
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) / COUNT(DISTINCT patient_id), 1)
FROM visits
ORDER BY 1;

/* name: cms_national */
WITH cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
)
SELECT period, period_type, eligible_users, telehealth_users,
       ROUND(100.0 * telehealth_users / eligible_users, 1) AS cms_telehealth_pct
FROM cms
WHERE dimension = 'all'
ORDER BY year, quarter_num;

/* name: quarterly_comparison */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
),
aq AS (
  SELECT quarter, COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits GROUP BY quarter
)
SELECT aq.quarter,
       aq.completed_visits, aq.virtual_visits,
       ROUND(100.0 * aq.virtual_visits / aq.completed_visits, 1) AS ar_visit_share_pct,
       aq.patients, aq.patients_virtual,
       ROUND(100.0 * aq.patients_virtual / aq.patients, 1) AS ar_patient_share_pct,
       ROUND(100.0 * c.telehealth_users / c.eligible_users, 1) AS cms_quarterly_pct,
       ROUND(100.0 * aq.patients_virtual / aq.patients - 100.0 * c.telehealth_users / c.eligible_users, 1) AS patient_share_minus_cms_pts
FROM aq
JOIN cms c ON c.period = aq.quarter AND c.dimension = 'all'
ORDER BY aq.quarter;

/* name: annual_comparison */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
),
ay AS (
  SELECT year, COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits GROUP BY year
)
SELECT CAST(ay.year AS TEXT) AS year,
       ROUND(100.0 * ay.virtual_visits / ay.completed_visits, 1) AS ar_visit_share_pct,
       ROUND(100.0 * ay.patients_virtual / ay.patients, 1) AS ar_patient_share_pct,
       ROUND(100.0 * c.telehealth_users / c.eligible_users, 1) AS cms_annual_pct,
       ROUND(100.0 * ay.patients_virtual / ay.patients - 100.0 * c.telehealth_users / c.eligible_users, 1) AS patient_share_minus_cms_pts,
       ROUND((100.0 * ay.patients_virtual / ay.patients) / (100.0 * c.telehealth_users / c.eligible_users), 2) AS patient_share_over_cms
FROM ay
JOIN cms c ON c.year = ay.year AND c.period_type = 'annual' AND c.dimension = 'all'
ORDER BY ay.year;

/* name: medicare_patients_by_year */
-- Amber Ridge patients whose payer is Medicare fee-for-service, the group closest to the CMS population.
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
),
my AS (
  SELECT year, COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits WHERE payer_id = 'MEDCR' GROUP BY year
)
SELECT CAST(my.year AS TEXT) AS year, my.completed_visits, my.virtual_visits,
       ROUND(100.0 * my.virtual_visits / my.completed_visits, 1) AS visit_share_pct,
       my.patients, my.patients_virtual,
       ROUND(100.0 * my.patients_virtual / my.patients, 1) AS patient_share_pct,
       ROUND(100.0 * c.telehealth_users / c.eligible_users, 1) AS cms_annual_pct
FROM my
JOIN cms c ON c.year = my.year AND c.period_type = 'annual' AND c.dimension = 'all'
ORDER BY my.year;

/* name: by_payer_year */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT CAST(v.year AS TEXT) AS year, y.payer_name, y.payer_type,
       COUNT(*) AS completed_visits,
       ROUND(100.0 * SUM(v.is_virtual) / COUNT(*), 1) AS visit_share_pct,
       COUNT(DISTINCT v.patient_id) AS patients,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN v.is_virtual = 1 THEN v.patient_id END) / COUNT(DISTINCT v.patient_id), 1) AS patient_share_pct
FROM visits v
JOIN dim_payer y ON y.payer_id = v.payer_id
GROUP BY v.year, y.payer_id
ORDER BY v.year, y.payer_name;

/* name: by_clinic_year */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
)
SELECT CAST(v.year AS TEXT) AS year, v.clinic_id, c.clinic_name, c.geography,
       COUNT(*) AS completed_visits, SUM(v.is_virtual) AS virtual_visits,
       ROUND(100.0 * SUM(v.is_virtual) / COUNT(*), 1) AS visit_share_pct,
       COUNT(DISTINCT v.patient_id) AS patients,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN v.is_virtual = 1 THEN v.patient_id END) / COUNT(DISTINCT v.patient_id), 1) AS patient_share_pct,
       RANK() OVER (PARTITION BY v.year ORDER BY 1.0 * SUM(v.is_virtual) / COUNT(*) DESC) AS visit_share_rank
FROM visits v
JOIN dim_clinic c ON c.clinic_id = v.clinic_id
GROUP BY v.year, v.clinic_id
ORDER BY v.year, visit_share_rank;

/* name: age_comparison_annual */
-- Amber Ridge age bands mapped to the CMS age bands (65-74, 75+, and under 65).
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
),
aa AS (
  SELECT year,
         CASE WHEN age_band IN ('65-74') THEN '65-74' WHEN age_band = '75+' THEN '75+' ELSE 'Under 65' END AS age_group,
         COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits GROUP BY 1, 2
),
ca AS (
  SELECT year,
         CASE segment WHEN '0-64' THEN 'Under 65' WHEN '65-74' THEN '65-74' ELSE '75+' END AS age_group,
         SUM(eligible_users) AS eligible_users, SUM(telehealth_users) AS telehealth_users
  FROM cms WHERE dimension = 'age' AND period_type = 'annual'
  GROUP BY 1, 2
)
SELECT CAST(aa.year AS TEXT) AS year, aa.age_group, aa.completed_visits,
       ROUND(100.0 * aa.virtual_visits / aa.completed_visits, 1) AS ar_visit_share_pct,
       aa.patients,
       ROUND(100.0 * aa.patients_virtual / aa.patients, 1) AS ar_patient_share_pct,
       ROUND(100.0 * ca.telehealth_users / ca.eligible_users, 1) AS cms_annual_pct
FROM aa JOIN ca ON ca.year = aa.year AND ca.age_group = aa.age_group
ORDER BY aa.year, CASE aa.age_group WHEN 'Under 65' THEN 1 WHEN '65-74' THEN 2 ELSE 3 END;

/* name: rurality_comparison_annual */
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
cms AS (
  -- Public CMS Medicare Telehealth Trends, national rows (see shared/public/README.md).
  SELECT column1 AS period, column2 AS period_type, column3 AS year, column4 AS quarter_num,
         column5 AS dimension, column6 AS segment, column7 AS eligible_users, column8 AS telehealth_users
  FROM (VALUES
    ('2024', 'annual', 2024, 0, 'age', '0-64', 2558317, 926718),
    ('2024', 'annual', 2024, 0, 'age', '65-74', 12654791, 2901475),
    ('2024', 'annual', 2024, 0, 'age', '75-84', 8693273, 2091628),
    ('2024', 'annual', 2024, 0, 'age', '85 and over', 3452351, 828544),
    ('2024', 'annual', 2024, 0, 'all', 'All', 27358732, 6748365),
    ('2024', 'annual', 2024, 0, 'rurality', 'Rural', 6221580, 1183957),
    ('2024', 'annual', 2024, 0, 'rurality', 'Urban', 21079779, 5555176),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '0-64', 1884134, 502724),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '65-74', 9244921, 1208878),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '75-84', 7358398, 891377),
    ('2024-Q1', 'quarter', 2024, 1, 'age', '85 and over', 3010116, 355505),
    ('2024-Q1', 'quarter', 2024, 1, 'all', 'All', 21497569, 2958484),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Rural', 4761932, 497273),
    ('2024-Q1', 'quarter', 2024, 1, 'rurality', 'Urban', 16695297, 2457665),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '0-64', 1874538, 476675),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '65-74', 9597103, 1148093),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '75-84', 7421708, 819664),
    ('2024-Q2', 'quarter', 2024, 2, 'age', '85 and over', 2949848, 318435),
    ('2024-Q2', 'quarter', 2024, 2, 'all', 'All', 21843197, 2762867),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Rural', 4882082, 460032),
    ('2024-Q2', 'quarter', 2024, 2, 'rurality', 'Urban', 16920295, 2299411),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '0-64', 1864368, 479648),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '65-74', 9732002, 1219798),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '75-84', 7296190, 848914),
    ('2024-Q3', 'quarter', 2024, 3, 'age', '85 and over', 2835329, 320220),
    ('2024-Q3', 'quarter', 2024, 3, 'all', 'All', 21727889, 2868580),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Rural', 4855397, 473961),
    ('2024-Q3', 'quarter', 2024, 3, 'rurality', 'Urban', 16832447, 2391098),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '0-64', 1844148, 482510),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '65-74', 9994970, 1253778),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '75-84', 7259850, 847360),
    ('2024-Q4', 'quarter', 2024, 4, 'age', '85 and over', 2743003, 315260),
    ('2024-Q4', 'quarter', 2024, 4, 'all', 'All', 21841971, 2898908),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Rural', 4870346, 488742),
    ('2024-Q4', 'quarter', 2024, 4, 'rurality', 'Urban', 16931848, 2406645),
    ('2025', 'annual', 2025, 0, 'age', '0-64', 2426589, 871325),
    ('2025', 'annual', 2025, 0, 'age', '65-74', 12700260, 2725872),
    ('2025', 'annual', 2025, 0, 'age', '75-84', 8922778, 2006850),
    ('2025', 'annual', 2025, 0, 'age', '85 and over', 3475045, 796088),
    ('2025', 'annual', 2025, 0, 'all', 'All', 27524672, 6400135),
    ('2025', 'annual', 2025, 0, 'rurality', 'Rural', 6442885, 1187794),
    ('2025', 'annual', 2025, 0, 'rurality', 'Urban', 21041955, 5205504),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '0-64', 1758447, 477122),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '65-74', 9241769, 1197841),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '75-84', 7541454, 898849),
    ('2025-Q1', 'quarter', 2025, 1, 'age', '85 and over', 3024809, 352652),
    ('2025-Q1', 'quarter', 2025, 1, 'all', 'All', 21566479, 2926464),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Rural', 4917055, 525695),
    ('2025-Q1', 'quarter', 2025, 1, 'rurality', 'Urban', 16621518, 2397775),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '0-64', 1765128, 459273),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '65-74', 9617656, 1148983),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '75-84', 7625735, 839528),
    ('2025-Q2', 'quarter', 2025, 2, 'age', '85 and over', 2972972, 323521),
    ('2025-Q2', 'quarter', 2025, 2, 'all', 'All', 21981491, 2771305),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Rural', 5058771, 490659),
    ('2025-Q2', 'quarter', 2025, 2, 'rurality', 'Urban', 16894493, 2277841),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '0-64', 1774712, 467426),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '65-74', 9794136, 1199766),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '75-84', 7507248, 851880),
    ('2025-Q3', 'quarter', 2025, 3, 'age', '85 and over', 2862477, 320188),
    ('2025-Q3', 'quarter', 2025, 3, 'all', 'All', 21938573, 2839260),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Rural', 5045589, 496827),
    ('2025-Q3', 'quarter', 2025, 3, 'rurality', 'Urban', 16865366, 2339657),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '0-64', 1769237, 429882),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '65-74', 10049845, 1010345),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '75-84', 7459183, 679530),
    ('2025-Q4', 'quarter', 2025, 4, 'age', '85 and over', 2765573, 251320),
    ('2025-Q4', 'quarter', 2025, 4, 'all', 'All', 22043838, 2371077),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Rural', 5051322, 426242),
    ('2025-Q4', 'quarter', 2025, 4, 'rurality', 'Urban', 16965472, 1942567)
  )
),
ar AS (
  SELECT year, CASE WHEN rural_flag = 1 THEN 'Rural' ELSE 'Urban' END AS rurality,
         COUNT(*) AS completed_visits, SUM(is_virtual) AS virtual_visits,
         COUNT(DISTINCT patient_id) AS patients,
         COUNT(DISTINCT CASE WHEN is_virtual = 1 THEN patient_id END) AS patients_virtual
  FROM visits GROUP BY 1, 2
)
SELECT CAST(ar.year AS TEXT) AS year, ar.rurality, ar.completed_visits,
       ROUND(100.0 * ar.virtual_visits / ar.completed_visits, 1) AS ar_visit_share_pct,
       ar.patients,
       ROUND(100.0 * ar.patients_virtual / ar.patients, 1) AS ar_patient_share_pct,
       ROUND(100.0 * c.telehealth_users / c.eligible_users, 1) AS cms_annual_pct
FROM ar
JOIN cms c ON c.year = ar.year AND c.period_type = 'annual' AND c.dimension = 'rurality' AND c.segment = ar.rurality
ORDER BY ar.year, ar.rurality;

/* name: virtual_visits_per_user */
-- How many virtual visits a telehealth-using patient has in a year: explains why the patient share is
-- higher than the visit share.
WITH visits AS (
  SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date,
         CAST(strftime('%Y', a.visit_date) AS INTEGER) AS year,
         strftime('%Y', a.visit_date) || '-Q' || ((CAST(strftime('%m', a.visit_date) AS INTEGER) + 2) / 3) AS quarter,
         CASE WHEN a.modality IN ('video', 'audio') THEN 1 ELSE 0 END AS is_virtual,
         p.age_band, p.rural_flag, p.payer_id
  FROM fact_appointment a
  JOIN dim_patient p ON p.patient_id = a.patient_id
  WHERE a.status = 'completed'
),
pu AS (
  SELECT year, patient_id, COUNT(*) AS visits, SUM(is_virtual) AS virtual_visits
  FROM visits GROUP BY year, patient_id
)
SELECT CAST(year AS TEXT) AS year,
       COUNT(*) AS patients,
       SUM(CASE WHEN virtual_visits > 0 THEN 1 ELSE 0 END) AS patients_virtual,
       ROUND(1.0 * SUM(visits) / COUNT(*), 2) AS visits_per_patient,
       ROUND(1.0 * SUM(virtual_visits) / SUM(CASE WHEN virtual_visits > 0 THEN 1 ELSE 0 END), 2) AS virtual_visits_per_user,
       SUM(CASE WHEN virtual_visits > 0 AND virtual_visits = visits THEN 1 ELSE 0 END) AS patients_virtual_only,
       ROUND(100.0 * SUM(CASE WHEN virtual_visits > 0 AND virtual_visits = visits THEN 1 ELSE 0 END)
             / SUM(CASE WHEN virtual_visits > 0 THEN 1 ELSE 0 END), 1) AS virtual_only_share_of_users_pct
FROM pu
GROUP BY year
ORDER BY year;
