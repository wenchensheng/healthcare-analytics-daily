-- Day 030: Year-in-review executive brief: eight KPIs, one chart pack, three recommended actions
-- Data: shared/clinic.db (synthetic Amber Ridge Health, Jan 2024-Dec 2025). KPI definitions reuse earlier days.
--
-- Eight KPIs (2024 vs 2025):
--   1. No-show rate                 = no-shows / (completed + no-show) appointments            (Day 001), lower is better
--   2. Virtual share of visits      = video + audio completed visits / completed visits         (Day 019), context only
--   3. Claim denial rate            = denied / (paid + denied) claims by service year           (Day 006), lower is better
--   4. 30-day readmission rate      = index stays with any admission within 30 days of discharge (Day 008), lower is better
--   5. ED left without being seen   = lwbs visits / ED visits by arrival year                  (Day 010), lower is better
--   6. Late or missed doses         = late + missed / scheduled doses by scheduled year         (Day 013), lower is better
--   7. Diabetes A1C monitoring      = patients with diabetes with an A1C result / denominator   (Day 023), higher is better
--   8. Flu immunization (by Dec 31) = immunized by Dec 31 of the season's first year / denominator (Day 021), higher is better
--      The 2025-26 flu season is only recorded through December, so both seasons are compared at Dec 31.
-- Year assignment: visit/service/discharge/arrival/scheduled date year; A1C by measure year; flu by season.

/* name: kpi_components */
WITH appt AS (
    SELECT substr(visit_date, 1, 4) AS yr,
           SUM(status IN ('completed', 'no_show')) AS eligible,
           SUM(status = 'no_show') AS no_shows,
           SUM(status = 'completed') AS completed,
           SUM(status = 'completed' AND modality IN ('video', 'audio')) AS virtual
    FROM fact_appointment GROUP BY 1
),
clm AS (
    SELECT substr(service_date, 1, 4) AS yr,
           SUM(claim_status IN ('paid', 'denied')) AS adjudicated,
           SUM(claim_status = 'denied') AS denied
    FROM fact_claim GROUP BY 1
),
idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, substr(s.discharge_date, 1, 4) AS yr
    FROM fact_inpatient_stay s
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
readm AS (
    SELECT i.yr, i.stay_id,
           MAX(CASE WHEN n.stay_id IS NOT NULL THEN 1 ELSE 0 END) AS readmitted
    FROM idx i
    LEFT JOIN fact_inpatient_stay n
      ON n.patient_id = i.patient_id AND n.stay_id <> i.stay_id
     AND n.admission_date >= i.discharge_date
     AND n.admission_date <= date(i.discharge_date, '+30 days')
    GROUP BY i.stay_id
),
rd AS (
    SELECT yr, COUNT(*) AS index_stays, SUM(readmitted) AS readmitted FROM readm GROUP BY yr
),
ed AS (
    SELECT substr(arrival_ts, 1, 4) AS yr, COUNT(*) AS ed_visits, SUM(disposition = 'lwbs') AS lwbs
    FROM fact_ed_visit GROUP BY 1
),
med AS (
    SELECT substr(scheduled_at, 1, 4) AS yr, COUNT(*) AS doses,
           SUM(admin_status IN ('late', 'missed')) AS late_missed
    FROM fact_medication_admin GROUP BY 1
),
a1c AS (
    SELECT measure_period AS yr, SUM(is_denominator) AS dm_patients, SUM(is_numerator) AS a1c_tested
    FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' GROUP BY 1
),
flu AS (
    SELECT CASE measure_period WHEN '2024-25' THEN '2024' ELSE '2025' END AS yr,
           SUM(is_denominator) AS flu_denominator,
           SUM(is_numerator = 1 AND as_of_date <= CASE measure_period WHEN '2024-25' THEN '2024-12-31' ELSE '2025-12-31' END) AS flu_by_dec31
    FROM fact_quality_event WHERE measure_id = 'influenza_immunization' GROUP BY 1
)
SELECT
    appt.yr AS year,
    appt.eligible AS appt_eligible, appt.no_shows, appt.completed AS appt_completed, appt.virtual AS appt_virtual,
    clm.adjudicated, clm.denied,
    rd.index_stays, rd.readmitted,
    ed.ed_visits, ed.lwbs,
    med.doses, med.late_missed,
    a1c.dm_patients, a1c.a1c_tested,
    flu.flu_denominator, flu.flu_by_dec31
FROM appt
JOIN clm ON clm.yr = appt.yr
JOIN rd ON rd.yr = appt.yr
JOIN ed ON ed.yr = appt.yr
JOIN med ON med.yr = appt.yr
JOIN a1c ON a1c.yr = appt.yr
JOIN flu ON flu.yr = appt.yr
ORDER BY year;

/* name: kpi_scorecard */
WITH appt AS (
    SELECT substr(visit_date, 1, 4) AS yr,
           SUM(status IN ('completed', 'no_show')) AS eligible,
           SUM(status = 'no_show') AS no_shows,
           SUM(status = 'completed') AS completed,
           SUM(status = 'completed' AND modality IN ('video', 'audio')) AS virtual
    FROM fact_appointment GROUP BY 1
),
clm AS (
    SELECT substr(service_date, 1, 4) AS yr,
           SUM(claim_status IN ('paid', 'denied')) AS adjudicated,
           SUM(claim_status = 'denied') AS denied
    FROM fact_claim GROUP BY 1
),
idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, substr(s.discharge_date, 1, 4) AS yr
    FROM fact_inpatient_stay s
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
readm AS (
    SELECT i.yr, i.stay_id,
           MAX(CASE WHEN n.stay_id IS NOT NULL THEN 1 ELSE 0 END) AS readmitted
    FROM idx i
    LEFT JOIN fact_inpatient_stay n
      ON n.patient_id = i.patient_id AND n.stay_id <> i.stay_id
     AND n.admission_date >= i.discharge_date
     AND n.admission_date <= date(i.discharge_date, '+30 days')
    GROUP BY i.stay_id
),
rd AS (SELECT yr, COUNT(*) AS index_stays, SUM(readmitted) AS readmitted FROM readm GROUP BY yr),
ed AS (
    SELECT substr(arrival_ts, 1, 4) AS yr, COUNT(*) AS ed_visits, SUM(disposition = 'lwbs') AS lwbs
    FROM fact_ed_visit GROUP BY 1
),
med AS (
    SELECT substr(scheduled_at, 1, 4) AS yr, COUNT(*) AS doses,
           SUM(admin_status IN ('late', 'missed')) AS late_missed
    FROM fact_medication_admin GROUP BY 1
),
a1c AS (
    SELECT measure_period AS yr, SUM(is_denominator) AS dm_patients, SUM(is_numerator) AS a1c_tested
    FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested' GROUP BY 1
),
flu AS (
    SELECT CASE measure_period WHEN '2024-25' THEN '2024' ELSE '2025' END AS yr,
           SUM(is_denominator) AS flu_denominator,
           SUM(is_numerator = 1 AND as_of_date <= CASE measure_period WHEN '2024-25' THEN '2024-12-31' ELSE '2025-12-31' END) AS flu_by_dec31
    FROM fact_quality_event WHERE measure_id = 'influenza_immunization' GROUP BY 1
),
k AS (
    SELECT 1 AS kpi_order, 'No-show rate' AS kpi, 'Access' AS area, 'lower' AS better_direction,
           a24.no_shows AS num_2024, a24.eligible AS den_2024, a25.no_shows AS num_2025, a25.eligible AS den_2025
    FROM appt a24, appt a25 WHERE a24.yr = '2024' AND a25.yr = '2025'
    UNION ALL
    SELECT 2, 'Virtual share of completed visits', 'Access', 'context',
           a24.virtual, a24.completed, a25.virtual, a25.completed
    FROM appt a24, appt a25 WHERE a24.yr = '2024' AND a25.yr = '2025'
    UNION ALL
    SELECT 3, 'Claim denial rate', 'Revenue cycle', 'lower',
           c24.denied, c24.adjudicated, c25.denied, c25.adjudicated
    FROM clm c24, clm c25 WHERE c24.yr = '2024' AND c25.yr = '2025'
    UNION ALL
    SELECT 4, '30-day readmission rate', 'Inpatient quality', 'lower',
           r24.readmitted, r24.index_stays, r25.readmitted, r25.index_stays
    FROM rd r24, rd r25 WHERE r24.yr = '2024' AND r25.yr = '2025'
    UNION ALL
    SELECT 5, 'ED left without being seen', 'ED', 'lower',
           e24.lwbs, e24.ed_visits, e25.lwbs, e25.ed_visits
    FROM ed e24, ed e25 WHERE e24.yr = '2024' AND e25.yr = '2025'
    UNION ALL
    SELECT 6, 'Late or missed medication doses', 'Inpatient pharmacy', 'lower',
           m24.late_missed, m24.doses, m25.late_missed, m25.doses
    FROM med m24, med m25 WHERE m24.yr = '2024' AND m25.yr = '2025'
    UNION ALL
    SELECT 7, 'Diabetes A1C monitoring', 'Quality measure', 'higher',
           d24.a1c_tested, d24.dm_patients, d25.a1c_tested, d25.dm_patients
    FROM a1c d24, a1c d25 WHERE d24.yr = '2024' AND d25.yr = '2025'
    UNION ALL
    SELECT 8, 'Flu immunization by Dec 31', 'Quality measure', 'higher',
           f24.flu_by_dec31, f24.flu_denominator, f25.flu_by_dec31, f25.flu_denominator
    FROM flu f24, flu f25 WHERE f24.yr = '2024' AND f25.yr = '2025'
),
rates AS (
    SELECT *,
           ROUND(100.0 * num_2024 / den_2024, 1) AS value_2024,
           ROUND(100.0 * num_2025 / den_2025, 1) AS value_2025
    FROM k
)
SELECT
    kpi_order, kpi, area, better_direction,
    num_2024, den_2024, value_2024,
    num_2025, den_2025, value_2025,
    ROUND(value_2025 - value_2024, 1) AS change_pp,
    CASE
        WHEN better_direction = 'context' THEN 'Context'
        WHEN ABS(value_2025 - value_2024) < 0.5 THEN 'Flat'
        WHEN (better_direction = 'lower' AND value_2025 < value_2024)
          OR (better_direction = 'higher' AND value_2025 > value_2024) THEN 'Improved'
        ELSE 'Worsened'
    END AS direction
FROM rates
ORDER BY kpi_order;

/* name: clinic_no_show */
-- Where the no-show improvement came from: clinic no-show rate by year.
SELECT
    a.clinic_id,
    c.clinic_name,
    c.geography,
    SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2024' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_2024,
    ROUND(100.0 * SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2024' AND a.status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2024' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 1) AS no_show_2024_pct,
    SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2025' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_2025,
    ROUND(100.0 * SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2025' AND a.status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2025' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 1) AS no_show_2025_pct,
    ROUND(100.0 * SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2025' AND a.status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2025' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END)
        - 100.0 * SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2024' AND a.status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(a.visit_date, 1, 4) = '2024' AND a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 1) AS change_pp
FROM fact_appointment a
JOIN dim_clinic c ON c.clinic_id = a.clinic_id
GROUP BY a.clinic_id, c.clinic_name, c.geography
ORDER BY no_show_2025_pct DESC;

/* name: shift_late_missed */
-- Day 013 finding by year: late or missed doses by shift (night 23:00-06:59).
WITH d AS (
    SELECT substr(scheduled_at, 1, 4) AS yr,
           CASE WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', scheduled_at) AS INTEGER) < 7 THEN 'Night'
                WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) < 15 THEN 'Day'
                ELSE 'Evening' END AS shift,
           admin_status
    FROM fact_medication_admin
)
SELECT
    shift,
    SUM(yr = '2024') AS doses_2024,
    ROUND(100.0 * SUM(yr = '2024' AND admin_status IN ('late', 'missed')) / SUM(yr = '2024'), 1) AS late_missed_2024_pct,
    SUM(yr = '2025') AS doses_2025,
    ROUND(100.0 * SUM(yr = '2025' AND admin_status IN ('late', 'missed')) / SUM(yr = '2025'), 1) AS late_missed_2025_pct
FROM d
GROUP BY shift
ORDER BY CASE shift WHEN 'Day' THEN 1 WHEN 'Evening' THEN 2 ELSE 3 END;

/* name: denial_by_payer */
SELECT
    c.payer_id,
    p.payer_name,
    SUM(c.claim_status IN ('paid', 'denied')) AS adjudicated,
    SUM(c.claim_status = 'denied') AS denied,
    ROUND(100.0 * SUM(c.claim_status = 'denied') / SUM(c.claim_status IN ('paid', 'denied')), 1) AS denial_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN substr(c.service_date, 1, 4) = '2024' AND c.claim_status = 'denied' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(c.service_date, 1, 4) = '2024' AND c.claim_status IN ('paid', 'denied') THEN 1 ELSE 0 END), 1) AS denial_2024_pct,
    ROUND(100.0 * SUM(CASE WHEN substr(c.service_date, 1, 4) = '2025' AND c.claim_status = 'denied' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN substr(c.service_date, 1, 4) = '2025' AND c.claim_status IN ('paid', 'denied') THEN 1 ELSE 0 END), 1) AS denial_2025_pct
FROM fact_claim c
JOIN dim_payer p ON p.payer_id = c.payer_id
GROUP BY c.payer_id, p.payer_name
ORDER BY denial_rate_pct DESC;

/* name: a1c_missed_opportunities */
-- Day 023 finding: patients with diabetes and no A1C result, and how many of them had a completed visit that year.
WITH dm AS (
    SELECT patient_id, measure_period AS yr, is_numerator
    FROM fact_quality_event WHERE measure_id = 'diabetes_a1c_tested'
),
seen AS (
    SELECT patient_id, substr(visit_date, 1, 4) AS yr
    FROM fact_appointment WHERE status = 'completed'
    GROUP BY patient_id, yr
)
SELECT
    dm.yr AS year,
    COUNT(*) AS dm_patients,
    SUM(dm.is_numerator = 0) AS not_tested,
    SUM(dm.is_numerator = 0 AND s.patient_id IS NOT NULL) AS not_tested_with_visit,
    ROUND(100.0 * SUM(dm.is_numerator = 0 AND s.patient_id IS NOT NULL) / SUM(dm.is_numerator = 0), 1) AS not_tested_with_visit_pct
FROM dm
LEFT JOIN seen s ON s.patient_id = dm.patient_id AND s.yr = dm.yr
GROUP BY dm.yr
ORDER BY year;
