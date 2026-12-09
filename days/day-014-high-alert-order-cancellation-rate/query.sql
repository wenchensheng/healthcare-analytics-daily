-- Day 014: High-alert medication orders and cancellation rate vs other drug classes
-- (Willow-style inpatient pharmacy operations question; the tables are generic inventions, not Epic's schema.)
-- Definitions:
--   One row of fact_medication_order = one inpatient medication order. order_status is completed,
--     discontinued (started, then stopped), or cancelled (stopped before any dose was scheduled).
--   High-alert = dim_drug.is_high_alert = 1 (insulins, anticoagulants, opioids, vancomycin in this catalog),
--     a stand-in for a hospital's high-alert medication list. "Other" = every other drug.
--   Cancellation rate = cancelled orders / all orders. Discontinued orders stay in the denominator.
--   Ratio = high-alert cancellation rate / other-drug cancellation rate. Excess cancellations = high-alert
--     cancelled orders minus what the other-drug rate would have produced on the same number of orders.
--   Order hour comes from ordered_at (local clock time as stored): night 23:00-06:59, daytime 07:00-22:59.
--   Hours from admission = ordered_at minus the stay's admission_date (midnight). Medians use window
--     functions (SQLite has no PERCENTILE).
-- Data: shared/clinic.db (synthetic), fact_medication_order joined to dim_drug, fact_inpatient_stay
--   and fact_medication_admin. One fictional hospital, orders placed 2024-01-01 to 2025-12-31.

/* name: cohort_check */
-- Row counts plus integrity checks: drug attributes agree with dim_drug, every order sits inside a stay,
-- cancelled orders never have doses, and active orders always do.
WITH doses AS (
    SELECT med_order_id, COUNT(*) AS n_doses FROM fact_medication_admin GROUP BY med_order_id
)
SELECT
    COUNT(*) AS orders,
    COUNT(DISTINCT o.stay_id) AS stays,
    COUNT(DISTINCT o.patient_id) AS patients,
    COUNT(DISTINCT o.facility_id) AS facilities,
    COUNT(DISTINCT o.drug_id) AS drugs_ordered,
    MIN(date(o.ordered_at)) AS first_order_date,
    MAX(date(o.ordered_at)) AS last_order_date,
    SUM(CASE WHEN o.order_status = 'completed' THEN 1 ELSE 0 END) AS completed_orders,
    SUM(CASE WHEN o.order_status = 'discontinued' THEN 1 ELSE 0 END) AS discontinued_orders,
    SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled_orders,
    SUM(CASE WHEN o.order_status NOT IN ('completed', 'discontinued', 'cancelled') OR o.order_status IS NULL THEN 1 ELSE 0 END) AS other_status,
    ROUND(100.0 * SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancelled_pct,
    SUM(CASE WHEN d.drug_id IS NULL THEN 1 ELSE 0 END) AS orders_without_drug,
    SUM(CASE WHEN d.drug_id IS NOT NULL AND (o.is_high_alert <> d.is_high_alert OR o.drug_class <> d.drug_class
                                             OR o.drug_name <> d.drug_name OR o.is_brand <> d.is_brand)
             THEN 1 ELSE 0 END) AS drug_attribute_mismatch,
    SUM(CASE WHEN s.stay_id IS NULL THEN 1 ELSE 0 END) AS orders_without_stay,
    SUM(CASE WHEN s.stay_id IS NOT NULL AND (julianday(o.ordered_at) < julianday(s.admission_date)
                                             OR julianday(o.ordered_at) >= julianday(s.discharge_date) + 1)
             THEN 1 ELSE 0 END) AS ordered_outside_stay,
    SUM(CASE WHEN o.order_status = 'cancelled' AND x.n_doses IS NOT NULL THEN 1 ELSE 0 END) AS cancelled_with_doses,
    SUM(CASE WHEN o.order_status <> 'cancelled' AND x.n_doses IS NULL THEN 1 ELSE 0 END) AS active_without_doses,
    SUM(CASE WHEN ABS(o.estimated_cost - o.quantity * o.unit_cost) > 0.05 THEN 1 ELSE 0 END) AS cost_mismatch
FROM fact_medication_order AS o
LEFT JOIN dim_drug AS d ON d.drug_id = o.drug_id
LEFT JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
LEFT JOIN doses AS x ON x.med_order_id = o.med_order_id;

/* name: high_alert_summary */
-- High-alert vs other drugs: status mix, share of all cancellations, ratio and excess vs the other-drug rate.
WITH g AS (
    SELECT CASE WHEN d.is_high_alert = 1 THEN 'High-alert' ELSE 'Other' END AS drug_group,
           COUNT(DISTINCT d.drug_id) AS drugs,
           COUNT(*) AS orders,
           SUM(CASE WHEN o.order_status = 'completed' THEN 1 ELSE 0 END) AS completed,
           SUM(CASE WHEN o.order_status = 'discontinued' THEN 1 ELSE 0 END) AS discontinued,
           SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY 1
),
ref AS (SELECT 1.0 * cancelled / orders AS other_rate FROM g WHERE drug_group = 'Other')
SELECT g.drug_group, g.drugs, g.orders, g.completed, g.discontinued, g.cancelled,
       ROUND(100.0 * g.completed / g.orders, 1) AS completed_pct,
       ROUND(100.0 * g.discontinued / g.orders, 1) AS discontinued_pct,
       ROUND(100.0 * g.cancelled / g.orders, 1) AS cancelled_pct,
       ROUND(100.0 * g.orders / SUM(g.orders) OVER (), 1) AS share_of_orders_pct,
       ROUND(100.0 * g.cancelled / SUM(g.cancelled) OVER (), 1) AS share_of_cancelled_pct,
       ROUND((1.0 * g.cancelled / g.orders) / r.other_rate, 2) AS ratio_vs_other,
       ROUND(100.0 * ((1.0 * g.cancelled / g.orders) - r.other_rate), 1) AS gap_points,
       ROUND(g.cancelled - g.orders * r.other_rate, 1) AS excess_vs_other_rate
FROM g CROSS JOIN ref AS r
ORDER BY g.drug_group;

/* name: by_drug_class */
-- Drug class x high-alert flag (antibiotics and antidiabetics have both high-alert and other members).
WITH c AS (
    SELECT o.drug_class,
           CASE WHEN d.is_high_alert = 1 THEN 'High-alert' ELSE 'Other' END AS drug_group,
           COUNT(DISTINCT d.drug_id) AS drugs,
           GROUP_CONCAT(DISTINCT d.drug_name) AS drug_names,
           COUNT(*) AS orders,
           SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY 1, 2
),
ref AS (
    SELECT 1.0 * SUM(cancelled) / SUM(orders) AS other_rate FROM c WHERE drug_group = 'Other'
)
SELECT c.drug_class, c.drug_group, c.drugs, c.drug_names, c.orders, c.cancelled,
       ROUND(100.0 * c.cancelled / c.orders, 1) AS cancelled_pct,
       ROUND((1.0 * c.cancelled / c.orders) / r.other_rate, 2) AS ratio_vs_other,
       RANK() OVER (ORDER BY 1.0 * c.cancelled / c.orders DESC) AS rank_highest
FROM c CROSS JOIN ref AS r
ORDER BY 1.0 * c.cancelled / c.orders DESC;

/* name: by_drug */
-- One row per product, so a single drug cannot hide inside its class.
SELECT d.drug_id, d.drug_name, d.drug_class,
       CASE WHEN d.is_high_alert = 1 THEN 'High-alert' ELSE 'Other' END AS drug_group,
       COUNT(*) AS orders,
       SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
       ROUND(100.0 * SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancelled_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*) DESC) AS rank_highest
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
GROUP BY d.drug_id, d.drug_name, d.drug_class, d.is_high_alert
ORDER BY cancelled_pct DESC, d.drug_id;

/* name: within_class */
-- Same therapeutic class, different flag: the cleanest like-for-like comparison available.
WITH c AS (
    SELECT o.drug_class,
           SUM(CASE WHEN d.is_high_alert = 1 THEN 1 ELSE 0 END) AS ha_orders,
           SUM(CASE WHEN d.is_high_alert = 1 AND o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS ha_cancelled,
           SUM(CASE WHEN d.is_high_alert = 0 THEN 1 ELSE 0 END) AS other_orders,
           SUM(CASE WHEN d.is_high_alert = 0 AND o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS other_cancelled,
           GROUP_CONCAT(DISTINCT CASE WHEN d.is_high_alert = 1 THEN d.drug_name END) AS high_alert_drugs,
           GROUP_CONCAT(DISTINCT CASE WHEN d.is_high_alert = 0 THEN d.drug_name END) AS other_drugs
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY o.drug_class
    HAVING ha_orders > 0 AND other_orders > 0
)
SELECT drug_class, high_alert_drugs, other_drugs,
       ha_orders, ha_cancelled, ROUND(100.0 * ha_cancelled / ha_orders, 1) AS ha_cancelled_pct,
       other_orders, other_cancelled, ROUND(100.0 * other_cancelled / other_orders, 1) AS other_cancelled_pct,
       ROUND(100.0 * ha_cancelled / ha_orders - 100.0 * other_cancelled / other_orders, 1) AS gap_points,
       ROUND((1.0 * ha_cancelled / ha_orders) / (1.0 * other_cancelled / other_orders), 2) AS ratio
FROM c
ORDER BY drug_class;

/* name: gap_by_segment */
-- Is the gap a property of the drugs, or of route, year, time of day or weekday mix?
WITH o AS (
    SELECT d.is_high_alert,
           CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END AS cancelled,
           o.route,
           strftime('%Y', o.ordered_at) AS yr,
           CASE WHEN CAST(strftime('%H', o.ordered_at) AS INTEGER) >= 23
                  OR CAST(strftime('%H', o.ordered_at) AS INTEGER) < 7 THEN 'night' ELSE 'daytime' END AS part,
           CASE WHEN strftime('%w', o.ordered_at) IN ('0', '6') THEN 'weekend' ELSE 'weekday' END AS wk
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
),
seg AS (
    SELECT 1 AS seg_order, 'All orders' AS segment, is_high_alert, cancelled FROM o
    UNION ALL SELECT 2, 'IV route', is_high_alert, cancelled FROM o WHERE route = 'IV'
    UNION ALL SELECT 3, 'Oral route', is_high_alert, cancelled FROM o WHERE route = 'PO'
    UNION ALL SELECT 4, 'Ordered 07:00-22:59', is_high_alert, cancelled FROM o WHERE part = 'daytime'
    UNION ALL SELECT 5, 'Ordered 23:00-06:59', is_high_alert, cancelled FROM o WHERE part = 'night'
    UNION ALL SELECT 6, 'Weekday (Mon-Fri)', is_high_alert, cancelled FROM o WHERE wk = 'weekday'
    UNION ALL SELECT 7, 'Weekend (Sat-Sun)', is_high_alert, cancelled FROM o WHERE wk = 'weekend'
    UNION ALL SELECT 8, '2024', is_high_alert, cancelled FROM o WHERE yr = '2024'
    UNION ALL SELECT 9, '2025', is_high_alert, cancelled FROM o WHERE yr = '2025'
),
agg AS (
    SELECT seg_order, segment,
           SUM(is_high_alert) AS ha_orders,
           SUM(CASE WHEN is_high_alert = 1 THEN cancelled ELSE 0 END) AS ha_cancelled,
           SUM(1 - is_high_alert) AS other_orders,
           SUM(CASE WHEN is_high_alert = 0 THEN cancelled ELSE 0 END) AS other_cancelled
    FROM seg GROUP BY seg_order, segment
)
SELECT seg_order, segment, ha_orders, ha_cancelled, other_orders, other_cancelled,
       ROUND(100.0 * ha_cancelled / ha_orders, 1) AS ha_cancelled_pct,
       ROUND(100.0 * other_cancelled / other_orders, 1) AS other_cancelled_pct,
       ROUND(100.0 * ha_cancelled / ha_orders - 100.0 * other_cancelled / other_orders, 1) AS gap_points,
       ROUND((1.0 * ha_cancelled / ha_orders) / (1.0 * other_cancelled / other_orders), 2) AS ratio
FROM agg
ORDER BY seg_order;

/* name: by_condition */
-- Principal condition of the stay: does the gap depend on what the patient was admitted for?
WITH o AS (
    SELECT s.principal_condition, d.is_high_alert,
           CASE WHEN o.order_status = 'cancelled' THEN 1 ELSE 0 END AS cancelled
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
)
SELECT principal_condition,
       COUNT(*) AS orders,
       ROUND(100.0 * SUM(is_high_alert) / COUNT(*), 1) AS high_alert_share_pct,
       SUM(is_high_alert) AS ha_orders,
       ROUND(100.0 * SUM(CASE WHEN is_high_alert = 1 THEN cancelled ELSE 0 END) / SUM(is_high_alert), 1) AS ha_cancelled_pct,
       SUM(1 - is_high_alert) AS other_orders,
       ROUND(100.0 * SUM(CASE WHEN is_high_alert = 0 THEN cancelled ELSE 0 END) / SUM(1 - is_high_alert), 1) AS other_cancelled_pct,
       ROUND((1.0 * SUM(CASE WHEN is_high_alert = 1 THEN cancelled ELSE 0 END) / SUM(is_high_alert))
             / (1.0 * SUM(CASE WHEN is_high_alert = 0 THEN cancelled ELSE 0 END) / SUM(1 - is_high_alert)), 2) AS ratio
FROM o
GROUP BY principal_condition
ORDER BY ratio DESC;

/* name: order_profile */
-- Do cancelled orders look different (placed earlier in the stay, smaller, cheaper)? Medians via ROW_NUMBER.
WITH o AS (
    SELECT CASE WHEN d.is_high_alert = 1 THEN 'High-alert' ELSE 'Other' END AS drug_group,
           CASE WHEN o.order_status = 'cancelled' THEN 'cancelled' ELSE 'not cancelled' END AS outcome,
           (julianday(o.ordered_at) - julianday(s.admission_date)) * 24 AS hours_from_admission,
           o.quantity, o.estimated_cost
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
),
ranked AS (
    SELECT o.*,
           ROW_NUMBER() OVER (PARTITION BY drug_group, outcome ORDER BY hours_from_admission) AS rn_h,
           ROW_NUMBER() OVER (PARTITION BY drug_group, outcome ORDER BY estimated_cost) AS rn_c,
           COUNT(*) OVER (PARTITION BY drug_group, outcome) AS n
    FROM o
)
SELECT drug_group, outcome, n AS orders,
       ROUND(AVG(CASE WHEN rn_h IN ((n + 1) / 2, (n + 2) / 2) THEN hours_from_admission END), 1) AS median_hours_from_admission,
       ROUND(100.0 * SUM(CASE WHEN hours_from_admission < 24 THEN 1 ELSE 0 END) / n, 1) AS first_24h_pct,
       ROUND(AVG(quantity), 2) AS mean_quantity,
       ROUND(AVG(CASE WHEN rn_c IN ((n + 1) / 2, (n + 2) / 2) THEN estimated_cost END), 2) AS median_estimated_cost,
       ROUND(SUM(estimated_cost), 2) AS total_estimated_cost
FROM ranked
GROUP BY drug_group, outcome, n
ORDER BY drug_group, outcome;

/* name: weekly_burden */
-- Workload view: cancelled high-alert orders per week and the excess over the other-drug rate.
WITH t AS (
    SELECT SUM(CASE WHEN d.is_high_alert = 1 THEN 1 ELSE 0 END) AS ha_orders,
           SUM(CASE WHEN d.is_high_alert = 1 AND o.order_status = 'cancelled' THEN 1 ELSE 0 END) AS ha_cancelled,
           SUM(CASE WHEN d.is_high_alert = 1 AND o.order_status = 'cancelled' THEN o.estimated_cost ELSE 0 END) AS ha_cancelled_cost,
           1.0 * SUM(CASE WHEN d.is_high_alert = 0 AND o.order_status = 'cancelled' THEN 1 ELSE 0 END)
               / SUM(CASE WHEN d.is_high_alert = 0 THEN 1 ELSE 0 END) AS other_rate,
           (julianday(MAX(date(o.ordered_at))) - julianday(MIN(date(o.ordered_at))) + 1) / 7.0 AS weeks
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
)
SELECT ROUND(weeks, 1) AS weeks,
       ROUND(ha_orders / weeks, 1) AS ha_orders_per_week,
       ROUND(ha_cancelled / weeks, 1) AS ha_cancelled_per_week,
       ROUND(ha_orders * other_rate / weeks, 1) AS expected_at_other_rate_per_week,
       ROUND((ha_cancelled - ha_orders * other_rate) / weeks, 1) AS excess_per_week,
       ROUND(ha_cancelled - ha_orders * other_rate, 0) AS excess_two_years,
       ROUND(ha_cancelled_cost, 2) AS ha_cancelled_estimated_cost
FROM t;
