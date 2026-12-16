-- Day 027: Days from inpatient discharge to first primary-care follow-up, by condition and disposition
-- Data: shared/clinic.db (synthetic Amber Ridge Health, Jan 2024-Dec 2025). Data end = 2025-12-31.
--
-- Rules used throughout:
--   * Eligible stays = discharged alive and not transferred out (disposition not in 'expired', 'transfer').
--   * A follow-up is a COMPLETED appointment for the same patient with visit_date AFTER the discharge date.
--     No-shows and cancellations are scheduled contacts, not follow-ups. Same-day completed visits are counted
--     separately (no visit times, so we cannot tell whether they happened after discharge).
--   * All appointments in this database are at the six primary-care clinics (C01-C06).
--   * Days to first follow-up = visit_date - discharge_date (1 = the day after discharge).
--   * observed_days = days from discharge to 2025-12-31 (right-censoring limit).
--   * Window rates (7/14/30/60/90 days) only count stays with observed_days >= window (full window inside the data).
--   * Kaplan-Meier curves treat stays with no completed follow-up as censored at observed_days.

/* name: cohort_flow */
WITH stay_flags AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        s.discharge_date,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        CASE WHEN s.discharge_disposition IN ('expired', 'transfer') THEN 0 ELSE 1 END AS eligible
    FROM fact_inpatient_stay s
)
SELECT 1 AS step_order, 'All inpatient stays' AS step, COUNT(*) AS stays,
       0 AS change_from_previous
FROM stay_flags
UNION ALL
SELECT 2, 'Minus expired (died in hospital)',
       COUNT(*) - SUM(discharge_disposition = 'expired'), -SUM(discharge_disposition = 'expired')
FROM stay_flags
UNION ALL
SELECT 3, 'Minus transferred out (eligible stays)',
       SUM(eligible), -SUM(discharge_disposition = 'transfer')
FROM stay_flags
UNION ALL
SELECT 4, 'Eligible with full 7-day window', SUM(eligible AND observed_days >= 7),
       SUM(eligible AND observed_days >= 7) - SUM(eligible)
FROM stay_flags
UNION ALL
SELECT 5, 'Eligible with full 14-day window', SUM(eligible AND observed_days >= 14),
       SUM(eligible AND observed_days >= 14) - SUM(eligible)
FROM stay_flags
UNION ALL
SELECT 6, 'Eligible with full 30-day window', SUM(eligible AND observed_days >= 30),
       SUM(eligible AND observed_days >= 30) - SUM(eligible)
FROM stay_flags
UNION ALL
SELECT 7, 'Eligible with full 60-day window', SUM(eligible AND observed_days >= 60),
       SUM(eligible AND observed_days >= 60) - SUM(eligible)
FROM stay_flags
UNION ALL
SELECT 8, 'Eligible with full 90-day window', SUM(eligible AND observed_days >= 90),
       SUM(eligible AND observed_days >= 90) - SUM(eligible)
FROM stay_flags
ORDER BY step_order;

/* name: stay_level */
-- One row per inpatient stay with days to the first completed follow-up and to the first scheduled appointment.
WITH fu AS (
    SELECT
        s.stay_id,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS days_to_completed,
        MIN(CASE WHEN a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS days_to_any_scheduled,
        SUM(CASE WHEN a.status = 'completed' AND a.visit_date = s.discharge_date THEN 1 ELSE 0 END) AS same_day_completed
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
)
SELECT
    s.stay_id,
    s.patient_id,
    p.home_clinic_id,
    s.discharge_date,
    s.principal_condition,
    s.discharge_disposition,
    CASE WHEN s.discharge_disposition IN ('expired', 'transfer') THEN 0 ELSE 1 END AS eligible,
    CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
    fu.days_to_completed,
    fu.days_to_any_scheduled,
    COALESCE(fu.same_day_completed, 0) AS same_day_completed
FROM fact_inpatient_stay s
JOIN dim_patient p ON p.patient_id = s.patient_id
JOIN fu ON fu.stay_id = s.stay_id
ORDER BY s.stay_id;

/* name: window_rates */
-- Completed follow-up within each window, among eligible stays whose full window is inside the data.
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done,
        MIN(CASE WHEN a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_any
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT * FROM fu WHERE discharge_disposition NOT IN ('expired', 'transfer')
),
w(window_days) AS (VALUES (7), (14), (30), (60), (90))
SELECT
    w.window_days,
    COUNT(*) AS eligible_stays,
    SUM(e.observed_days >= w.window_days) AS stays_full_window,
    SUM(e.observed_days >= w.window_days AND e.d_done <= w.window_days) AS completed_within,
    ROUND(100.0 * SUM(e.observed_days >= w.window_days AND e.d_done <= w.window_days)
          / SUM(e.observed_days >= w.window_days), 1) AS completed_within_pct,
    SUM(e.observed_days >= w.window_days AND e.d_any <= w.window_days) AS any_scheduled_within,
    ROUND(100.0 * SUM(e.observed_days >= w.window_days AND e.d_any <= w.window_days)
          / SUM(e.observed_days >= w.window_days), 1) AS any_scheduled_within_pct,
    SUM(e.observed_days >= w.window_days AND e.d_any <= w.window_days
        AND (e.d_done IS NULL OR e.d_done > w.window_days)) AS scheduled_not_completed_within,
    -- naive version: every eligible stay in the denominator, including those censored by the data end
    ROUND(100.0 * SUM(e.d_done <= w.window_days) / COUNT(*), 1) AS naive_pct_all_eligible
FROM w CROSS JOIN e
GROUP BY w.window_days
ORDER BY w.window_days;

/* name: by_disposition */
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done,
        MIN(CASE WHEN a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_any,
        SUM(CASE WHEN a.visit_date > s.discharge_date THEN 1 ELSE 0 END) AS later_appointments
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
)
SELECT
    discharge_disposition,
    CASE WHEN discharge_disposition IN ('expired', 'transfer') THEN 0 ELSE 1 END AS in_denominator,
    COUNT(*) AS stays,
    SUM(observed_days >= 14) AS stays_14d,
    SUM(observed_days >= 14 AND d_done <= 14) AS completed_14d,
    ROUND(100.0 * SUM(observed_days >= 14 AND d_done <= 14) / SUM(observed_days >= 14), 1) AS completed_14d_pct,
    SUM(observed_days >= 30) AS stays_30d,
    SUM(observed_days >= 30 AND d_done <= 30) AS completed_30d,
    ROUND(100.0 * SUM(observed_days >= 30 AND d_done <= 30) / SUM(observed_days >= 30), 1) AS completed_30d_pct,
    SUM(observed_days >= 30 AND d_any <= 30) AS any_scheduled_30d,
    SUM(d_done IS NOT NULL) AS any_completed_followup_observed,
    SUM(later_appointments > 0) AS any_later_appointment
FROM fu
GROUP BY discharge_disposition
ORDER BY in_denominator DESC, stays DESC;

/* name: by_condition */
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        s.principal_condition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done,
        MIN(CASE WHEN a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_any
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT * FROM fu WHERE discharge_disposition NOT IN ('expired', 'transfer')
)
SELECT
    principal_condition,
    COUNT(*) AS eligible_stays,
    SUM(observed_days >= 7) AS stays_7d,
    SUM(observed_days >= 7 AND d_done <= 7) AS completed_7d,
    ROUND(100.0 * SUM(observed_days >= 7 AND d_done <= 7) / SUM(observed_days >= 7), 1) AS completed_7d_pct,
    SUM(observed_days >= 14) AS stays_14d,
    SUM(observed_days >= 14 AND d_done <= 14) AS completed_14d,
    ROUND(100.0 * SUM(observed_days >= 14 AND d_done <= 14) / SUM(observed_days >= 14), 1) AS completed_14d_pct,
    SUM(observed_days >= 30) AS stays_30d,
    SUM(observed_days >= 30 AND d_done <= 30) AS completed_30d,
    ROUND(100.0 * SUM(observed_days >= 30 AND d_done <= 30) / SUM(observed_days >= 30), 1) AS completed_30d_pct,
    SUM(observed_days >= 30 AND d_any <= 30
        AND (d_done IS NULL OR d_done > 30)) AS scheduled_not_completed_30d,
    SUM(observed_days >= 90) AS stays_90d,
    SUM(observed_days >= 90 AND d_done <= 90) AS completed_90d,
    ROUND(100.0 * SUM(observed_days >= 90 AND d_done <= 90) / SUM(observed_days >= 90), 1) AS completed_90d_pct
FROM e
GROUP BY principal_condition
ORDER BY completed_30d_pct DESC, principal_condition;

/* name: condition_disposition */
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        s.principal_condition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT * FROM fu
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND observed_days >= 30
)
SELECT
    principal_condition,
    SUM(discharge_disposition = 'home') AS home_stays,
    SUM(discharge_disposition = 'home' AND d_done <= 30) AS home_30d,
    ROUND(100.0 * SUM(discharge_disposition = 'home' AND d_done <= 30)
          / NULLIF(SUM(discharge_disposition = 'home'), 0), 1) AS home_30d_pct,
    SUM(discharge_disposition = 'home_with_services') AS hhs_stays,
    SUM(discharge_disposition = 'home_with_services' AND d_done <= 30) AS hhs_30d,
    ROUND(100.0 * SUM(discharge_disposition = 'home_with_services' AND d_done <= 30)
          / NULLIF(SUM(discharge_disposition = 'home_with_services'), 0), 1) AS hhs_30d_pct,
    SUM(discharge_disposition = 'snf') AS snf_stays,
    SUM(discharge_disposition = 'snf' AND d_done <= 30) AS snf_30d,
    ROUND(100.0 * SUM(discharge_disposition = 'snf' AND d_done <= 30)
          / NULLIF(SUM(discharge_disposition = 'snf'), 0), 1) AS snf_30d_pct,
    COUNT(*) AS stays_30d,
    ROUND(100.0 * SUM(d_done <= 30) / COUNT(*), 1) AS all_30d_pct
FROM e
GROUP BY principal_condition
ORDER BY all_30d_pct DESC, principal_condition;

/* name: by_home_clinic */
WITH fu AS (
    SELECT
        s.stay_id,
        s.patient_id,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT fu.*, p.home_clinic_id FROM fu
    JOIN dim_patient p ON p.patient_id = fu.patient_id
    WHERE discharge_disposition NOT IN ('expired', 'transfer')
)
SELECT
    e.home_clinic_id,
    c.clinic_name,
    c.geography,
    COUNT(*) AS eligible_stays,
    SUM(observed_days >= 14) AS stays_14d,
    SUM(observed_days >= 14 AND d_done <= 14) AS completed_14d,
    ROUND(100.0 * SUM(observed_days >= 14 AND d_done <= 14) / SUM(observed_days >= 14), 1) AS completed_14d_pct,
    SUM(observed_days >= 30) AS stays_30d,
    SUM(observed_days >= 30 AND d_done <= 30) AS completed_30d,
    ROUND(100.0 * SUM(observed_days >= 30 AND d_done <= 30) / SUM(observed_days >= 30), 1) AS completed_30d_pct,
    SUM(observed_days >= 90) AS stays_90d,
    SUM(observed_days >= 90 AND d_done <= 90) AS completed_90d,
    ROUND(100.0 * SUM(observed_days >= 90 AND d_done <= 90) / SUM(observed_days >= 90), 1) AS completed_90d_pct
FROM e
JOIN dim_clinic c ON c.clinic_id = e.home_clinic_id
GROUP BY e.home_clinic_id, c.clinic_name, c.geography
ORDER BY completed_30d_pct DESC;

/* name: timing_distribution */
-- Days to first completed follow-up, bucketed, eligible stays with a full 90-day window.
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT * FROM fu
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND observed_days >= 90
),
b AS (
    SELECT
        CASE
            WHEN d_done BETWEEN 1 AND 7 THEN 1
            WHEN d_done BETWEEN 8 AND 14 THEN 2
            WHEN d_done BETWEEN 15 AND 30 THEN 3
            WHEN d_done BETWEEN 31 AND 60 THEN 4
            WHEN d_done BETWEEN 61 AND 90 THEN 5
            WHEN d_done > 90 THEN 6
            ELSE 7
        END AS bucket_order
    FROM e
),
labels(bucket_order, bucket) AS (
    VALUES (1, '1-7 days'), (2, '8-14 days'), (3, '15-30 days'), (4, '31-60 days'),
           (5, '61-90 days'), (6, 'After 90 days'), (7, 'No completed follow-up observed')
)
SELECT
    l.bucket_order,
    l.bucket,
    COUNT(b.bucket_order) AS stays,
    ROUND(100.0 * COUNT(b.bucket_order) / (SELECT COUNT(*) FROM e), 1) AS share_pct,
    ROUND(100.0 * SUM(COUNT(b.bucket_order)) OVER (ORDER BY l.bucket_order) / (SELECT COUNT(*) FROM e), 1) AS cumulative_share_pct
FROM labels l
LEFT JOIN b ON b.bucket_order = l.bucket_order
GROUP BY l.bucket_order, l.bucket
ORDER BY l.bucket_order;

/* name: first_scheduled_outcome */
-- Outcome of the first appointment scheduled after discharge (any status), eligible stays.
WITH first_after AS (
    SELECT
        s.stay_id,
        a.status,
        ROW_NUMBER() OVER (PARTITION BY s.stay_id ORDER BY a.visit_date, a.appointment_id) AS rn
    FROM fact_inpatient_stay s
    JOIN fact_appointment a
      ON a.patient_id = s.patient_id AND a.visit_date > s.discharge_date
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
),
e AS (
    SELECT s.stay_id, f.status
    FROM fact_inpatient_stay s
    LEFT JOIN first_after f ON f.stay_id = s.stay_id AND f.rn = 1
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
)
SELECT
    COALESCE(status, 'no appointment after discharge') AS first_scheduled_status,
    COUNT(*) AS stays,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM e), 1) AS share_pct
FROM e
GROUP BY 1
ORDER BY stays DESC;

/* name: km_curve */
-- Kaplan-Meier cumulative share with a completed follow-up, by day since discharge and discharge disposition.
WITH RECURSIVE days(d) AS (
    SELECT 0 UNION ALL SELECT d + 1 FROM days WHERE d < 365
),
fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT
        discharge_disposition,
        MIN(COALESCE(d_done, 1000000), observed_days) AS t,
        CASE WHEN d_done IS NOT NULL AND d_done <= observed_days THEN 1 ELSE 0 END AS event
    FROM fu
    WHERE discharge_disposition NOT IN ('expired', 'transfer')
),
grp AS (
    SELECT 'All eligible' AS grp, t, event FROM e
    UNION ALL
    SELECT discharge_disposition, t, event FROM e
),
counts AS (
    SELECT
        g.grp,
        d.d,
        (SELECT COUNT(*) FROM grp x WHERE x.grp = g.grp) AS n,
        (SELECT COUNT(*) FROM grp x WHERE x.grp = g.grp AND x.t >= d.d) AS at_risk,
        (SELECT COUNT(*) FROM grp x WHERE x.grp = g.grp AND x.t = d.d AND x.event = 1) AS events,
        (SELECT COUNT(*) FROM grp x WHERE x.grp = g.grp AND x.t = d.d AND x.event = 0) AS censored
    FROM (SELECT DISTINCT grp FROM grp) g
    CROSS JOIN days d
),
surv AS (
    SELECT
        grp, d, n, at_risk, events, censored,
        EXP(SUM(LN(CASE WHEN at_risk > 0 THEN 1.0 - 1.0 * events / at_risk ELSE 1.0 END))
            OVER (PARTITION BY grp ORDER BY d ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)) AS survival
    FROM counts
)
SELECT
    grp AS disposition_group,
    d AS day,
    n AS stays,
    at_risk,
    events,
    censored,
    ROUND(100.0 * (1.0 - survival), 2) AS km_followed_up_pct
FROM surv
ORDER BY CASE grp WHEN 'All eligible' THEN 0 ELSE 1 END, grp, d;

/* name: km_median */
WITH RECURSIVE days(d) AS (
    SELECT 0 UNION ALL SELECT d + 1 FROM days WHERE d < 730
),
fu AS (
    SELECT
        s.stay_id,
        s.discharge_disposition,
        s.principal_condition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
e AS (
    SELECT
        discharge_disposition,
        principal_condition,
        MIN(COALESCE(d_done, 1000000), observed_days) AS t,
        CASE WHEN d_done IS NOT NULL AND d_done <= observed_days THEN 1 ELSE 0 END AS event,
        d_done
    FROM fu
    WHERE discharge_disposition NOT IN ('expired', 'transfer')
),
grp AS (
    SELECT 'all' AS grouping, 'All eligible' AS grp, t, event, d_done FROM e
    UNION ALL
    SELECT 'disposition', discharge_disposition, t, event, d_done FROM e
    UNION ALL
    SELECT 'condition', principal_condition, t, event, d_done FROM e
),
counts AS (
    SELECT
        g.grouping, g.grp, d.d,
        (SELECT COUNT(*) FROM grp x WHERE x.grouping = g.grouping AND x.grp = g.grp AND x.t >= d.d) AS at_risk,
        (SELECT COUNT(*) FROM grp x WHERE x.grouping = g.grouping AND x.grp = g.grp AND x.t = d.d AND x.event = 1) AS events
    FROM (SELECT DISTINCT grouping, grp FROM grp) g
    CROSS JOIN days d
),
surv AS (
    SELECT
        grouping, grp, d,
        1.0 - EXP(SUM(LN(CASE WHEN at_risk > 0 THEN 1.0 - 1.0 * events / at_risk ELSE 1.0 END))
            OVER (PARTITION BY grouping, grp ORDER BY d ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)) AS cif
    FROM counts
),
median AS (
    SELECT grouping, grp, MIN(d) AS km_median_days
    FROM surv WHERE cif >= 0.5
    GROUP BY grouping, grp
),
obs AS (
    SELECT
        grouping, grp,
        COUNT(*) AS stays,
        SUM(event) AS followed_up,
        -- median among stays that were observed to have a follow-up (ignores censoring; biased low)
        NULL AS dummy
    FROM grp GROUP BY grouping, grp
)
SELECT
    m.grouping,
    m.grp AS group_name,
    o.stays,
    o.followed_up,
    m.km_median_days,
    ROUND(100.0 * (SELECT cif FROM surv s WHERE s.grouping = m.grouping AND s.grp = m.grp AND s.d = 30), 1) AS km_30d_pct,
    ROUND(100.0 * (SELECT cif FROM surv s WHERE s.grouping = m.grouping AND s.grp = m.grp AND s.d = 90), 1) AS km_90d_pct
FROM median m
JOIN obs o ON o.grouping = m.grouping AND o.grp = m.grp
ORDER BY CASE m.grouping WHEN 'all' THEN 0 WHEN 'disposition' THEN 1 ELSE 2 END, m.km_median_days;

/* name: readmission_overlap */
-- Eligible stays with a full 30-day window: was the patient readmitted within 30 days, and did a completed
-- primary-care follow-up happen before that readmission?
WITH fu AS (
    SELECT
        s.stay_id,
        s.patient_id,
        s.discharge_date,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
),
rd AS (
    SELECT
        s.stay_id,
        MIN(CAST(julianday(n.admission_date) - julianday(s.discharge_date) AS INTEGER)) AS d_readmit
    FROM fact_inpatient_stay s
    JOIN fact_inpatient_stay n
      ON n.patient_id = s.patient_id AND n.stay_id <> s.stay_id
     AND n.admission_date >= s.discharge_date
    GROUP BY s.stay_id
),
e AS (
    SELECT fu.*, rd.d_readmit
    FROM fu LEFT JOIN rd ON rd.stay_id = fu.stay_id
    WHERE fu.discharge_disposition NOT IN ('expired', 'transfer') AND fu.observed_days >= 30
)
SELECT
    CASE WHEN d_readmit <= 30 THEN 'Readmitted within 30 days' ELSE 'Not readmitted within 30 days' END AS readmission_group,
    COUNT(*) AS stays,
    SUM(d_done <= 30) AS completed_followup_30d,
    ROUND(100.0 * SUM(d_done <= 30) / COUNT(*), 1) AS completed_followup_30d_pct,
    SUM(CASE WHEN d_readmit <= 30 THEN d_done IS NOT NULL AND d_done < d_readmit ELSE 0 END) AS followup_before_readmission,
    SUM(CASE WHEN d_readmit <= 30 THEN NOT (d_done IS NOT NULL AND d_done < d_readmit) ELSE 0 END) AS no_followup_before_readmission
FROM e
GROUP BY 1
ORDER BY 1 DESC;

/* name: quarterly_trend */
WITH fu AS (
    SELECT
        s.stay_id,
        s.discharge_date,
        s.discharge_disposition,
        CAST(julianday('2025-12-31') - julianday(s.discharge_date) AS INTEGER) AS observed_days,
        MIN(CASE WHEN a.status = 'completed' AND a.visit_date > s.discharge_date
                 THEN CAST(julianday(a.visit_date) - julianday(s.discharge_date) AS INTEGER) END) AS d_done
    FROM fact_inpatient_stay s
    LEFT JOIN fact_appointment a ON a.patient_id = s.patient_id
    GROUP BY s.stay_id
)
SELECT
    substr(discharge_date, 1, 4) || ' Q' || ((CAST(substr(discharge_date, 6, 2) AS INTEGER) + 2) / 3) AS discharge_quarter,
    COUNT(*) AS stays_30d,
    SUM(d_done <= 30) AS completed_30d,
    ROUND(100.0 * SUM(d_done <= 30) / COUNT(*), 1) AS completed_30d_pct
FROM fu
WHERE discharge_disposition NOT IN ('expired', 'transfer') AND observed_days >= 30
GROUP BY 1
ORDER BY 1;
