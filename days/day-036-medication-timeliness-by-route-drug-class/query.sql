-- Day 036: medication administration timeliness by route and drug class
-- One row of fact_medication_admin = one scheduled dose.
-- Late = given more than 60 minutes after schedule; missed = never given.
-- Refusals stay in the denominator and are not counted as late or missed.
-- Route comes from fact_medication_order; drug class and high-alert flag come from dim_drug.
-- Window: all synthetic activity in 2024-2025.

/* name: data_check */
SELECT (SELECT COUNT(*) FROM fact_medication_admin) AS doses,
       (SELECT COUNT(DISTINCT admin_id) FROM fact_medication_admin) AS distinct_doses,
       (SELECT COUNT(*) FROM fact_medication_order) AS orders,
       (SELECT COUNT(DISTINCT med_order_id) FROM fact_medication_order) AS distinct_orders,
       (SELECT COUNT(*) FROM dim_drug) AS drugs,
       (SELECT COUNT(DISTINCT drug_id) FROM dim_drug) AS distinct_drugs,
       (SELECT COUNT(*) FROM fact_medication_admin a
          LEFT JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
          WHERE o.med_order_id IS NULL) AS doses_unmatched_order,
       (SELECT COUNT(*) FROM fact_medication_admin a
          JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
          LEFT JOIN dim_drug d ON d.drug_id = o.drug_id
          WHERE d.drug_id IS NULL) AS doses_unmatched_drug,
       (SELECT COUNT(*) FROM fact_medication_order o
          JOIN dim_drug d ON d.drug_id = o.drug_id
          WHERE o.drug_class IS NOT d.drug_class OR o.is_high_alert IS NOT d.is_high_alert
             OR o.drug_name IS NOT d.drug_name) AS orders_disagree_with_drug,
       (SELECT COUNT(*) FROM fact_medication_admin a
          JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
          WHERE a.stay_id IS NOT o.stay_id OR a.patient_id IS NOT o.patient_id) AS doses_disagree_with_order,
       (SELECT COUNT(*) FROM fact_medication_admin a
          JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
          WHERE o.order_status = 'cancelled') AS doses_on_cancelled_orders,
       (SELECT COUNT(*) FROM fact_medication_admin a
          JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
          JOIN dim_drug d ON d.drug_id = o.drug_id
          WHERE o.route IS NULL OR o.route NOT IN ('IV', 'PO')
             OR d.is_high_alert IS NULL OR d.is_high_alert NOT IN (0, 1)
             OR a.admin_status IS NULL OR a.admin_status NOT IN ('given', 'late', 'missed', 'refused')) AS bad_labels,
       (SELECT COUNT(*) FROM fact_medication_admin
          WHERE NOT (
             (admin_status = 'given' AND minutes_from_schedule IS NOT NULL AND minutes_from_schedule <= 60)
          OR (admin_status = 'late' AND minutes_from_schedule IS NOT NULL AND minutes_from_schedule > 60)
          OR (admin_status IN ('missed', 'refused') AND administered_at IS NULL)
          )) AS status_mismatches,
       (SELECT COUNT(*) FROM fact_medication_admin a JOIN fact_medication_order o ON o.med_order_id = a.med_order_id JOIN dim_drug d ON d.drug_id = o.drug_id) AS joined_doses;

/* name: by_route_and_alert */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
),
grouped AS (
    SELECT 0 AS scheme, 'All' AS route, 'All' AS drug_group, admin_status, late_or_missed FROM doses
    UNION ALL
    SELECT 1, route, 'All', admin_status, late_or_missed FROM doses
    UNION ALL
    SELECT 2, 'All', drug_group, admin_status, late_or_missed FROM doses
    UNION ALL
    SELECT 3, route, drug_group, admin_status, late_or_missed FROM doses
)
SELECT scheme, route, drug_group,
       COUNT(*) AS doses,
       SUM(admin_status = 'given') AS on_time,
       SUM(admin_status = 'late') AS late,
       SUM(admin_status = 'missed') AS missed,
       SUM(admin_status = 'refused') AS refused,
       SUM(late_or_missed) AS late_or_missed,
       ROUND(100.0 * SUM(admin_status = 'late') / COUNT(*), 1) AS late_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / COUNT(*), 1) AS missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'refused') / COUNT(*), 1) AS refused_rate_pct,
       ROUND(100.0 * SUM(late_or_missed) / COUNT(*), 1) AS late_or_missed_rate_pct,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY scheme), 1) AS share_of_doses_pct,
       ROUND(100.0 * SUM(late_or_missed) / SUM(SUM(late_or_missed)) OVER (PARTITION BY scheme), 1) AS share_of_late_or_missed_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / SUM(SUM(admin_status = 'missed')) OVER (PARTITION BY scheme), 1) AS share_of_missed_pct,
       ROUND(100.0 * SUM(late_or_missed) / NULLIF(SUM(admin_status <> 'refused'), 0), 1) AS late_or_missed_excl_refused_pct
FROM grouped
GROUP BY scheme, route, drug_group
ORDER BY scheme, CASE route WHEN 'IV' THEN 1 WHEN 'Oral' THEN 2 ELSE 0 END,
         CASE drug_group WHEN 'High-alert' THEN 1 WHEN 'Standard' THEN 2 ELSE 0 END;

/* name: by_drug_class_and_route */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
SELECT drug_class, drug_group, route,
       COUNT(*) AS doses,
       SUM(admin_status = 'given') AS on_time,
       SUM(admin_status = 'late') AS late,
       SUM(admin_status = 'missed') AS missed,
       SUM(admin_status = 'refused') AS refused,
       SUM(late_or_missed) AS late_or_missed,
       ROUND(100.0 * SUM(admin_status = 'late') / COUNT(*), 1) AS late_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / COUNT(*), 1) AS missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'refused') / COUNT(*), 1) AS refused_rate_pct,
       ROUND(100.0 * SUM(late_or_missed) / COUNT(*), 1) AS late_or_missed_rate_pct,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_doses_pct,
       ROUND(100.0 * SUM(late_or_missed) / SUM(SUM(late_or_missed)) OVER (), 1) AS share_of_late_or_missed_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / SUM(SUM(admin_status = 'missed')) OVER (), 1) AS share_of_missed_pct
FROM doses
GROUP BY drug_class, drug_group, route
ORDER BY late_or_missed DESC, drug_class, drug_group, route;

/* name: high_alert_classes */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
SELECT drug_class, route,
       COUNT(*) AS doses,
       SUM(admin_status = 'given') AS on_time,
       SUM(admin_status = 'late') AS late,
       SUM(admin_status = 'missed') AS missed,
       SUM(admin_status = 'refused') AS refused,
       SUM(late_or_missed) AS late_or_missed,
       ROUND(100.0 * SUM(admin_status = 'late') / COUNT(*), 1) AS late_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / COUNT(*), 1) AS missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'refused') / COUNT(*), 1) AS refused_rate_pct,
       ROUND(100.0 * SUM(late_or_missed) / COUNT(*), 1) AS late_or_missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') /
             SUM(SUM(admin_status = 'missed')) OVER (), 1) AS share_of_high_alert_missed_pct,
       ROUND(100.0 * SUM(late_or_missed) /
             SUM(SUM(late_or_missed)) OVER (), 1) AS share_of_high_alert_late_or_missed_pct
FROM doses
WHERE drug_group = 'High-alert'
GROUP BY drug_class, route
ORDER BY missed DESC, drug_class, route;

/* name: within_drug_routes */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
, dual AS (
    SELECT drug_id
    FROM doses
    GROUP BY drug_id
    HAVING COUNT(DISTINCT route) = 2
),
g AS (
    SELECT d.drug_id, d.drug_name, d.drug_class, d.drug_group,
           SUM(d.route = 'IV') AS iv_doses,
           SUM(d.route = 'IV' AND d.late_or_missed = 1) AS iv_late_or_missed,
           SUM(d.route = 'Oral') AS oral_doses,
           SUM(d.route = 'Oral' AND d.late_or_missed = 1) AS oral_late_or_missed,
           COUNT(*) AS doses
    FROM doses d
    JOIN dual ON dual.drug_id = d.drug_id
    GROUP BY d.drug_id, d.drug_name, d.drug_class, d.drug_group
)
SELECT drug_id, drug_name, drug_class, drug_group,
       iv_doses, iv_late_or_missed,
       ROUND(100.0 * iv_late_or_missed / iv_doses, 1) AS iv_rate_pct,
       oral_doses, oral_late_or_missed,
       ROUND(100.0 * oral_late_or_missed / oral_doses, 1) AS oral_rate_pct,
       ROUND(100.0 * oral_late_or_missed / oral_doses - 100.0 * iv_late_or_missed / iv_doses, 1) AS oral_minus_iv_points,
       doses
FROM g
ORDER BY drug_class, drug_name;

/* name: same_drug_standardization */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
, dual AS (
    SELECT drug_id
    FROM doses
    GROUP BY drug_id
    HAVING COUNT(DISTINCT route) = 2
),
g AS (
    SELECT d.drug_id,
           SUM(d.route = 'IV') AS iv_doses,
           SUM(d.route = 'IV' AND d.late_or_missed = 1) AS iv_late_or_missed,
           SUM(d.route = 'Oral') AS oral_doses,
           SUM(d.route = 'Oral' AND d.late_or_missed = 1) AS oral_late_or_missed,
           COUNT(*) AS doses
    FROM doses d
    JOIN dual ON dual.drug_id = d.drug_id
    GROUP BY d.drug_id
)
SELECT COUNT(*) AS drugs,
       SUM(iv_doses) AS iv_doses,
       SUM(iv_late_or_missed) AS iv_late_or_missed,
       ROUND(100.0 * SUM(iv_late_or_missed) / SUM(iv_doses), 1) AS iv_rate_pct,
       ROUND(100.0 * SUM(1.0 * doses * iv_late_or_missed / iv_doses) / SUM(doses), 1) AS iv_standardized_rate_pct,
       SUM(oral_doses) AS oral_doses,
       SUM(oral_late_or_missed) AS oral_late_or_missed,
       ROUND(100.0 * SUM(oral_late_or_missed) / SUM(oral_doses), 1) AS oral_rate_pct,
       ROUND(100.0 * SUM(1.0 * doses * oral_late_or_missed / oral_doses) / SUM(doses), 1) AS oral_standardized_rate_pct,
       SUM(1.0 * oral_late_or_missed / oral_doses > 1.0 * iv_late_or_missed / iv_doses) AS drugs_oral_higher
FROM g;

/* name: by_year */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
SELECT strftime('%Y', scheduled_at) AS year, route, drug_group,
       COUNT(*) AS doses,
       SUM(admin_status = 'given') AS on_time,
       SUM(admin_status = 'late') AS late,
       SUM(admin_status = 'missed') AS missed,
       SUM(admin_status = 'refused') AS refused,
       SUM(late_or_missed) AS late_or_missed,
       ROUND(100.0 * SUM(admin_status = 'late') / COUNT(*), 1) AS late_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / COUNT(*), 1) AS missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'refused') / COUNT(*), 1) AS refused_rate_pct,
       ROUND(100.0 * SUM(late_or_missed) / COUNT(*), 1) AS late_or_missed_rate_pct
FROM doses
GROUP BY year, route, drug_group
ORDER BY year, CASE route WHEN 'IV' THEN 1 ELSE 2 END, CASE drug_group WHEN 'High-alert' THEN 1 ELSE 2 END;

/* name: by_dose_sequence */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
, sequenced AS (
    SELECT *,
           CASE WHEN ROW_NUMBER() OVER (PARTITION BY med_order_id ORDER BY scheduled_at, admin_id) = 1
                THEN 'First dose' ELSE 'Later dose' END AS dose_sequence
    FROM doses
)
SELECT route, drug_group, dose_sequence,
       COUNT(*) AS doses,
       SUM(admin_status = 'given') AS on_time,
       SUM(admin_status = 'late') AS late,
       SUM(admin_status = 'missed') AS missed,
       SUM(admin_status = 'refused') AS refused,
       SUM(late_or_missed) AS late_or_missed,
       ROUND(100.0 * SUM(admin_status = 'late') / COUNT(*), 1) AS late_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'missed') / COUNT(*), 1) AS missed_rate_pct,
       ROUND(100.0 * SUM(admin_status = 'refused') / COUNT(*), 1) AS refused_rate_pct,
       ROUND(100.0 * SUM(late_or_missed) / COUNT(*), 1) AS late_or_missed_rate_pct
FROM sequenced
GROUP BY route, drug_group, dose_sequence
ORDER BY CASE route WHEN 'IV' THEN 1 ELSE 2 END, CASE drug_group WHEN 'High-alert' THEN 1 ELSE 2 END, dose_sequence;

/* name: stay_exposure */
WITH doses AS (
    SELECT a.admin_id,
           a.med_order_id,
           a.stay_id,
           a.patient_id,
           a.scheduled_at,
           a.admin_status,
           CASE o.route WHEN 'IV' THEN 'IV' WHEN 'PO' THEN 'Oral' END AS route,
           CASE d.is_high_alert WHEN 1 THEN 'High-alert' WHEN 0 THEN 'Standard' END AS drug_group,
           d.drug_id,
           d.drug_name,
           d.drug_class,
           CASE WHEN a.admin_status IN ('late', 'missed') THEN 1 ELSE 0 END AS late_or_missed
    FROM fact_medication_admin a
    JOIN fact_medication_order o ON o.med_order_id = a.med_order_id
    JOIN dim_drug d ON d.drug_id = o.drug_id
)
, stay_grp AS (
    SELECT stay_id, route, drug_group,
           COUNT(*) AS doses,
           SUM(late_or_missed) AS late_or_missed,
           SUM(admin_status = 'missed') AS missed
    FROM doses
    GROUP BY stay_id, route, drug_group
    UNION ALL
    SELECT stay_id, 'All', 'High-alert',
           COUNT(*), SUM(late_or_missed), SUM(admin_status = 'missed')
    FROM doses
    WHERE drug_group = 'High-alert'
    GROUP BY stay_id
)
SELECT route, drug_group,
       COUNT(*) AS stays,
       SUM(late_or_missed > 0) AS stays_with_late_or_missed,
       ROUND(100.0 * SUM(late_or_missed > 0) / COUNT(*), 1) AS stays_with_late_or_missed_pct,
       SUM(missed > 0) AS stays_with_missed,
       ROUND(100.0 * SUM(missed > 0) / COUNT(*), 1) AS stays_with_missed_pct,
       SUM(late_or_missed >= 2) AS stays_with_2plus_late_or_missed
FROM stay_grp
GROUP BY route, drug_group
ORDER BY CASE route WHEN 'IV' THEN 1 WHEN 'Oral' THEN 2 ELSE 3 END,
         CASE drug_group WHEN 'High-alert' THEN 1 ELSE 2 END;
