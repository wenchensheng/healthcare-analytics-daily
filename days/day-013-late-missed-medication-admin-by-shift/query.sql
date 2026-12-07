-- Day 013: Late and missed medication administration rate by night vs day shift
-- (Willow-style inpatient pharmacy operations question; the tables are generic inventions, not Epic's schema.)
-- Definitions:
--   One row of fact_medication_admin = one scheduled dose. admin_status is given, late (>60 minutes after
--     the scheduled time), missed, or refused (patient declined).
--   Late-or-missed rate = (late + missed) / all scheduled doses. Refusals stay in the denominator but are not
--     counted as failures, because a refusal is the patient's choice, not a nursing timeliness problem.
--   Shift is assigned from the hour of scheduled_at (local clock time as stored):
--     8-hour scheme: day 07-14, evening 15-22, night 23-06 (i.e. 23:00-06:59).
--     12-hour scheme (for comparison): day 07-18, night 19-06.
--   Daytime reference = day + evening (07:00-22:59). Excess night doses = night late-or-missed doses minus
--     what the daytime rate would have produced on the same number of night doses.
--   Medians use window functions (SQLite has no PERCENTILE); p90 is nearest-rank.
-- Data: shared/clinic.db (synthetic), fact_medication_admin joined to fact_medication_order.
--   One fictional hospital, doses scheduled 2024-01-01 to 2025-12-31.

/* name: cohort_check */
SELECT
    COUNT(*) AS scheduled_doses,
    COUNT(DISTINCT a.med_order_id) AS orders_with_doses,
    COUNT(DISTINCT a.stay_id) AS stays,
    COUNT(DISTINCT o.facility_id) AS facilities,
    MIN(date(a.scheduled_at)) AS first_scheduled_date,
    MAX(date(a.scheduled_at)) AS last_scheduled_date,
    SUM(CASE WHEN a.admin_status = 'given' THEN 1 ELSE 0 END) AS given_doses,
    SUM(CASE WHEN a.admin_status = 'late' THEN 1 ELSE 0 END) AS late_doses,
    SUM(CASE WHEN a.admin_status = 'missed' THEN 1 ELSE 0 END) AS missed_doses,
    SUM(CASE WHEN a.admin_status = 'refused' THEN 1 ELSE 0 END) AS refused_doses,
    ROUND(100.0 * SUM(CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END) / COUNT(*), 1) AS late_or_missed_pct,
    SUM(CASE WHEN o.med_order_id IS NULL THEN 1 ELSE 0 END) AS doses_without_order,
    SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS doses_on_cancelled_orders,
    SUM(CASE WHEN a.admin_status IN ('given', 'late') AND a.administered_at IS NULL THEN 1 ELSE 0 END) AS given_without_time,
    SUM(CASE WHEN a.admin_status IN ('missed', 'refused') AND a.administered_at IS NOT NULL THEN 1 ELSE 0 END) AS missed_with_time,
    SUM(CASE WHEN a.administered_at IS NOT NULL
              AND a.minutes_from_schedule <> CAST(ROUND((julianday(a.administered_at) - julianday(a.scheduled_at)) * 1440) AS INTEGER)
             THEN 1 ELSE 0 END) AS minutes_mismatch,
    SUM(CASE WHEN a.admin_status = 'late' AND a.minutes_from_schedule <= 60 THEN 1 ELSE 0 END) AS late_within_60,
    SUM(CASE WHEN a.admin_status = 'given' AND a.minutes_from_schedule > 60 THEN 1 ELSE 0 END) AS given_after_60
FROM fact_medication_admin AS a
LEFT JOIN fact_medication_order AS o ON o.med_order_id = a.med_order_id;

/* name: hourly */
WITH d AS (
    SELECT CAST(strftime('%H', scheduled_at) AS INTEGER) AS hour, admin_status
    FROM fact_medication_admin
)
SELECT hour,
       CASE WHEN hour >= 23 OR hour < 7 THEN 'night' WHEN hour < 15 THEN 'day' ELSE 'evening' END AS shift_8h,
       CASE WHEN hour >= 7 AND hour < 19 THEN 'day' ELSE 'night' END AS shift_12h,
       COUNT(*) AS doses,
       SUM(CASE WHEN admin_status = 'late' THEN 1 ELSE 0 END) AS late,
       SUM(CASE WHEN admin_status = 'missed' THEN 1 ELSE 0 END) AS missed,
       SUM(CASE WHEN admin_status = 'refused' THEN 1 ELSE 0 END) AS refused,
       ROUND(100.0 * SUM(CASE WHEN admin_status IN ('late', 'missed') THEN 1 ELSE 0 END) / COUNT(*), 1) AS late_or_missed_pct,
       ROUND(100.0 * SUM(CASE WHEN admin_status = 'missed' THEN 1 ELSE 0 END) / COUNT(*), 1) AS missed_pct
FROM d
GROUP BY hour
ORDER BY hour;

/* name: shift_summary */
-- 8-hour shifts, with the night gap measured against the daytime (day + evening) rate.
WITH d AS (
    SELECT CASE WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', scheduled_at) AS INTEGER) < 7 THEN 'night'
                WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) < 15 THEN 'day'
                ELSE 'evening' END AS shift,
           admin_status
    FROM fact_medication_admin
),
s AS (
    SELECT shift,
           CASE shift WHEN 'day' THEN 1 WHEN 'evening' THEN 2 ELSE 3 END AS shift_order,
           COUNT(*) AS doses,
           SUM(CASE WHEN admin_status = 'given' THEN 1 ELSE 0 END) AS given_on_time,
           SUM(CASE WHEN admin_status = 'late' THEN 1 ELSE 0 END) AS late,
           SUM(CASE WHEN admin_status = 'missed' THEN 1 ELSE 0 END) AS missed,
           SUM(CASE WHEN admin_status = 'refused' THEN 1 ELSE 0 END) AS refused
    FROM d GROUP BY shift
),
ref AS (
    SELECT 1.0 * SUM(late + missed) / SUM(doses) AS daytime_rate,
           1.0 * SUM(late) / SUM(doses) AS daytime_late_rate,
           1.0 * SUM(missed) / SUM(doses) AS daytime_missed_rate
    FROM s WHERE shift <> 'night'
)
SELECT s.shift_order, s.shift,
       CASE s.shift WHEN 'day' THEN '07:00-14:59' WHEN 'evening' THEN '15:00-22:59' ELSE '23:00-06:59' END AS hours,
       s.doses, s.given_on_time, s.late, s.missed, s.refused,
       s.late + s.missed AS late_or_missed,
       ROUND(100.0 * s.late / s.doses, 1) AS late_pct,
       ROUND(100.0 * s.missed / s.doses, 1) AS missed_pct,
       ROUND(100.0 * s.refused / s.doses, 1) AS refused_pct,
       ROUND(100.0 * (s.late + s.missed) / s.doses, 1) AS late_or_missed_pct,
       ROUND(100.0 * s.doses / SUM(s.doses) OVER (), 1) AS share_of_doses_pct,
       ROUND(100.0 * (s.late + s.missed) / SUM(s.late + s.missed) OVER (), 1) AS share_of_late_or_missed_pct,
       ROUND((1.0 * (s.late + s.missed) / s.doses) / r.daytime_rate, 2) AS ratio_vs_daytime,
       ROUND((1.0 * s.missed / s.doses) / r.daytime_missed_rate, 2) AS missed_ratio_vs_daytime,
       ROUND((s.late + s.missed) - s.doses * r.daytime_rate, 1) AS excess_vs_daytime_rate
FROM s CROSS JOIN ref AS r
ORDER BY s.shift_order;

/* name: shift_definitions */
-- Same doses, two ways to draw the shift line. A 12-hour split mixes 19:00-22:59 (normal) into "night".
WITH d AS (
    SELECT CAST(strftime('%H', scheduled_at) AS INTEGER) AS hour,
           CASE WHEN admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS failed
    FROM fact_medication_admin
),
labeled AS (
    SELECT '8-hour' AS scheme, 1 AS scheme_order,
           CASE WHEN hour >= 23 OR hour < 7 THEN 'night' WHEN hour < 15 THEN 'day' ELSE 'evening' END AS shift,
           CASE WHEN hour >= 23 OR hour < 7 THEN '23:00-06:59' WHEN hour < 15 THEN '07:00-14:59' ELSE '15:00-22:59' END AS hours,
           failed
    FROM d
    UNION ALL
    SELECT '12-hour', 2,
           CASE WHEN hour >= 7 AND hour < 19 THEN 'day' ELSE 'night' END,
           CASE WHEN hour >= 7 AND hour < 19 THEN '07:00-18:59' ELSE '19:00-06:59' END,
           failed
    FROM d
)
SELECT scheme_order, scheme, shift, hours,
       COUNT(*) AS doses,
       SUM(failed) AS late_or_missed,
       ROUND(100.0 * SUM(failed) / COUNT(*), 1) AS late_or_missed_pct,
       ROUND(1.0 * SUM(failed) / COUNT(*)
             / (1.0 * SUM(SUM(CASE WHEN shift = 'day' THEN failed ELSE 0 END)) OVER (PARTITION BY scheme)
                / SUM(SUM(CASE WHEN shift = 'day' THEN 1 ELSE 0 END)) OVER (PARTITION BY scheme)), 2) AS ratio_vs_day
FROM labeled
GROUP BY scheme_order, scheme, shift, hours
ORDER BY scheme_order, MIN(CASE shift WHEN 'day' THEN 1 WHEN 'evening' THEN 2 ELSE 3 END);

/* name: night_gap_by_segment */
-- Is the night gap a drug-mix or calendar effect? Repeat the night vs daytime comparison inside segments.
WITH d AS (
    SELECT CASE WHEN CAST(strftime('%H', a.scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', a.scheduled_at) AS INTEGER) < 7 THEN 1 ELSE 0 END AS is_night,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS failed,
           o.is_high_alert, o.route,
           CASE WHEN strftime('%w', a.scheduled_at) IN ('0', '6') THEN 1 ELSE 0 END AS is_weekend,
           strftime('%Y', a.scheduled_at) AS yr
    FROM fact_medication_admin AS a
    JOIN fact_medication_order AS o ON o.med_order_id = a.med_order_id
),
seg AS (
    SELECT 1 AS segment_order, 'All doses' AS segment, is_night, failed FROM d
    UNION ALL SELECT 2, 'High-alert drugs', is_night, failed FROM d WHERE is_high_alert = 1
    UNION ALL SELECT 3, 'Other drugs', is_night, failed FROM d WHERE is_high_alert = 0
    UNION ALL SELECT 4, 'IV route', is_night, failed FROM d WHERE route = 'IV'
    UNION ALL SELECT 5, 'Oral route', is_night, failed FROM d WHERE route = 'PO'
    UNION ALL SELECT 6, 'Weekday (Mon-Fri)', is_night, failed FROM d WHERE is_weekend = 0
    UNION ALL SELECT 7, 'Weekend (Sat-Sun)', is_night, failed FROM d WHERE is_weekend = 1
    UNION ALL SELECT 8, '2024', is_night, failed FROM d WHERE yr = '2024'
    UNION ALL SELECT 9, '2025', is_night, failed FROM d WHERE yr = '2025'
)
SELECT segment_order, segment,
       SUM(1 - is_night) AS daytime_doses,
       SUM(is_night) AS night_doses,
       SUM(CASE WHEN is_night = 0 THEN failed ELSE 0 END) AS daytime_late_or_missed,
       SUM(CASE WHEN is_night = 1 THEN failed ELSE 0 END) AS night_late_or_missed,
       ROUND(100.0 * SUM(CASE WHEN is_night = 0 THEN failed ELSE 0 END) / SUM(1 - is_night), 1) AS daytime_pct,
       ROUND(100.0 * SUM(CASE WHEN is_night = 1 THEN failed ELSE 0 END) / SUM(is_night), 1) AS night_pct,
       ROUND(100.0 * SUM(CASE WHEN is_night = 1 THEN failed ELSE 0 END) / SUM(is_night)
             - 100.0 * SUM(CASE WHEN is_night = 0 THEN failed ELSE 0 END) / SUM(1 - is_night), 1) AS gap_points,
       ROUND((1.0 * SUM(CASE WHEN is_night = 1 THEN failed ELSE 0 END) / SUM(is_night))
             / (1.0 * SUM(CASE WHEN is_night = 0 THEN failed ELSE 0 END) / SUM(1 - is_night)), 2) AS night_ratio
FROM seg
GROUP BY segment_order, segment
ORDER BY segment_order;

/* name: night_by_drug_class */
WITH d AS (
    SELECT o.drug_class, o.is_high_alert,
           CASE WHEN CAST(strftime('%H', a.scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', a.scheduled_at) AS INTEGER) < 7 THEN 1 ELSE 0 END AS is_night,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS failed
    FROM fact_medication_admin AS a
    JOIN fact_medication_order AS o ON o.med_order_id = a.med_order_id
),
c AS (
    SELECT drug_class,
           MAX(is_high_alert) AS has_high_alert_products,
           SUM(is_night) AS night_doses,
           SUM(CASE WHEN is_night = 1 THEN failed ELSE 0 END) AS night_late_or_missed,
           SUM(1 - is_night) AS daytime_doses,
           SUM(CASE WHEN is_night = 0 THEN failed ELSE 0 END) AS daytime_late_or_missed
    FROM d GROUP BY drug_class
)
SELECT drug_class, has_high_alert_products, night_doses, night_late_or_missed,
       ROUND(100.0 * night_late_or_missed / night_doses, 1) AS night_pct,
       ROUND(100.0 * daytime_late_or_missed / daytime_doses, 1) AS daytime_pct,
       ROUND(100.0 * night_late_or_missed / night_doses - 100.0 * daytime_late_or_missed / daytime_doses, 1) AS gap_points,
       RANK() OVER (ORDER BY 1.0 * night_late_or_missed / night_doses DESC) AS night_rank
FROM c
ORDER BY night_rank, drug_class;

/* name: late_minutes */
-- How late are the late doses? (late doses only, minutes after the scheduled time)
WITH l AS (
    SELECT CASE WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', scheduled_at) AS INTEGER) < 7 THEN 'night'
                WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) < 15 THEN 'day'
                ELSE 'evening' END AS shift,
           minutes_from_schedule AS m
    FROM fact_medication_admin
    WHERE admin_status = 'late'
),
r AS (
    SELECT shift, m,
           ROW_NUMBER() OVER (PARTITION BY shift ORDER BY m) AS rn,
           COUNT(*) OVER (PARTITION BY shift) AS n
    FROM l
)
SELECT CASE shift WHEN 'day' THEN 1 WHEN 'evening' THEN 2 ELSE 3 END AS shift_order,
       shift,
       MAX(n) AS late_doses,
       AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN m END) AS median_minutes_late,
       MAX(CASE WHEN rn = (9 * n + 9) / 10 THEN m END) AS p90_minutes_late,
       ROUND(AVG(m), 1) AS mean_minutes_late,
       ROUND(100.0 * SUM(CASE WHEN m > 120 THEN 1 ELSE 0 END) / COUNT(*), 1) AS over_120_pct
FROM r
GROUP BY shift
ORDER BY shift_order;

/* name: weekly_burden */
-- What the night gap means per week: doses scheduled, late or missed, and the excess over the daytime rate.
WITH d AS (
    SELECT CASE WHEN CAST(strftime('%H', scheduled_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', scheduled_at) AS INTEGER) < 7 THEN 1 ELSE 0 END AS is_night,
           CASE WHEN admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS failed,
           CASE WHEN admin_status = 'missed' THEN 1 ELSE 0 END AS missed
    FROM fact_medication_admin
),
t AS (
    SELECT SUM(is_night) AS night_doses,
           SUM(is_night * failed) AS night_failed,
           SUM(is_night * missed) AS night_missed,
           1.0 * SUM((1 - is_night) * failed) / SUM(1 - is_night) AS day_rate,
           1.0 * SUM((1 - is_night) * missed) / SUM(1 - is_night) AS day_missed_rate,
           (julianday('2025-12-31') - julianday('2024-01-01') + 1) / 7.0 AS weeks
    FROM d
)
SELECT ROUND(weeks, 1) AS weeks,
       ROUND(night_doses / weeks, 1) AS night_doses_per_week,
       ROUND(night_failed / weeks, 1) AS night_late_or_missed_per_week,
       ROUND(night_doses * day_rate / weeks, 1) AS expected_at_daytime_rate_per_week,
       ROUND((night_failed - night_doses * day_rate) / weeks, 1) AS excess_per_week,
       ROUND(night_failed - night_doses * day_rate, 0) AS excess_two_years,
       ROUND(night_missed - night_doses * day_missed_rate, 0) AS excess_missed_two_years
FROM t;
