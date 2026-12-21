-- Day 029: Inpatient pharmacy spend concentration: top drug classes as a share of estimated medication cost
-- (Willow-style pharmacy operations question; the tables are generic inventions, not Epic's schema.)
-- Data: shared/clinic.db (synthetic Amber Ridge Health, one hospital H01, orders placed Jan 2024-Dec 2025).
--
-- Rules used throughout:
--   * One row of fact_medication_order = one inpatient medication order.
--   * Spend = estimated_cost. Dispensed = order_status 'completed' or 'discontinued' (same rule as Day 015);
--     cancelled orders were never dispensed and are excluded from spend.
--   * Class share = class spend / total dispensed spend. Cumulative share follows classes ranked by spend.

/* name: order_check */
SELECT
    COUNT(*) AS orders,
    COUNT(DISTINCT stay_id) AS stays,
    SUM(order_status = 'completed') AS completed,
    SUM(order_status = 'discontinued') AS discontinued,
    SUM(order_status = 'cancelled') AS cancelled,
    SUM(order_status <> 'cancelled') AS dispensed,
    COUNT(DISTINCT CASE WHEN order_status <> 'cancelled' THEN stay_id END) AS stays_with_dispensed_orders,
    ROUND(SUM(CASE WHEN order_status <> 'cancelled' THEN estimated_cost ELSE 0 END), 2) AS dispensed_spend,
    ROUND(SUM(CASE WHEN order_status = 'cancelled' THEN estimated_cost ELSE 0 END), 2) AS cancelled_estimated_cost,
    SUM(drug_class IS NULL OR estimated_cost IS NULL) AS missing_class_or_cost,
    COUNT(DISTINCT drug_class) AS drug_classes,
    COUNT(DISTINCT drug_name) AS drug_products
FROM fact_medication_order;

/* name: class_spend */
WITH d AS (
    SELECT * FROM fact_medication_order WHERE order_status <> 'cancelled'
),
t AS (SELECT COUNT(*) AS n, SUM(estimated_cost) AS spend, SUM(quantity) AS units FROM d),
c AS (
    SELECT
        drug_class,
        COUNT(*) AS orders,
        COUNT(DISTINCT stay_id) AS stays,
        COUNT(DISTINCT drug_name) AS products,
        SUM(quantity) AS units,
        SUM(estimated_cost) AS spend,
        MAX(is_high_alert) AS high_alert_class,
        SUM(is_brand) AS brand_orders
    FROM d GROUP BY drug_class
)
SELECT
    RANK() OVER (ORDER BY c.spend DESC) AS spend_rank,
    c.drug_class,
    c.orders,
    ROUND(100.0 * c.orders / t.n, 1) AS share_of_orders_pct,
    c.stays,
    c.products,
    c.units,
    ROUND(c.spend, 2) AS spend,
    ROUND(100.0 * c.spend / t.spend, 1) AS share_of_spend_pct,
    ROUND(100.0 * SUM(c.spend) OVER (ORDER BY c.spend DESC, c.drug_class) / t.spend, 1) AS cumulative_spend_pct,
    ROUND(c.spend / c.orders, 2) AS spend_per_order,
    ROUND(c.spend / c.units, 2) AS spend_per_unit,
    c.high_alert_class,
    c.brand_orders
FROM c CROSS JOIN t
ORDER BY spend_rank;

/* name: concentration_summary */
WITH d AS (
    SELECT drug_class, SUM(estimated_cost) AS spend, COUNT(*) AS orders
    FROM fact_medication_order WHERE order_status <> 'cancelled' GROUP BY drug_class
),
r AS (
    SELECT *, RANK() OVER (ORDER BY spend DESC) AS rk FROM d
),
t AS (SELECT SUM(spend) AS spend, SUM(orders) AS orders, COUNT(*) AS classes FROM d)
SELECT
    n.top_n,
    ROUND(SUM(CASE WHEN r.rk <= n.top_n THEN r.spend ELSE 0 END), 2) AS top_spend,
    ROUND(100.0 * SUM(CASE WHEN r.rk <= n.top_n THEN r.spend ELSE 0 END) / t.spend, 1) AS top_spend_share_pct,
    SUM(CASE WHEN r.rk <= n.top_n THEN r.orders ELSE 0 END) AS top_orders,
    ROUND(100.0 * SUM(CASE WHEN r.rk <= n.top_n THEN r.orders ELSE 0 END) / t.orders, 1) AS top_order_share_pct,
    t.classes AS total_classes,
    ROUND(t.spend, 2) AS total_spend
FROM r CROSS JOIN t CROSS JOIN (SELECT 1 AS top_n UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 5) n
GROUP BY n.top_n
ORDER BY n.top_n;

/* name: product_spend */
WITH d AS (
    SELECT * FROM fact_medication_order WHERE order_status <> 'cancelled'
),
t AS (SELECT SUM(estimated_cost) AS spend FROM d),
p AS (
    SELECT drug_name, drug_class, MAX(is_brand) AS is_brand, MAX(is_high_alert) AS is_high_alert,
           COUNT(*) AS orders, SUM(quantity) AS units, SUM(estimated_cost) AS spend
    FROM d GROUP BY drug_name, drug_class
)
SELECT
    RANK() OVER (ORDER BY p.spend DESC) AS spend_rank,
    p.drug_name,
    p.drug_class,
    p.is_brand,
    p.is_high_alert,
    p.orders,
    p.units,
    ROUND(p.spend, 2) AS spend,
    ROUND(100.0 * p.spend / t.spend, 1) AS share_of_spend_pct,
    ROUND(100.0 * SUM(p.spend) OVER (ORDER BY p.spend DESC, p.drug_name) / t.spend, 1) AS cumulative_spend_pct,
    ROUND(p.spend / p.units, 2) AS spend_per_unit
FROM p CROSS JOIN t
ORDER BY spend_rank;

/* name: class_by_year */
WITH d AS (
    SELECT substr(ordered_at, 1, 4) AS order_year, drug_class, estimated_cost
    FROM fact_medication_order WHERE order_status <> 'cancelled'
),
y AS (
    SELECT order_year, drug_class, COUNT(*) AS orders, SUM(estimated_cost) AS spend
    FROM d GROUP BY order_year, drug_class
)
SELECT
    y.order_year,
    y.drug_class,
    y.orders,
    ROUND(y.spend, 2) AS spend,
    ROUND(100.0 * y.spend / SUM(y.spend) OVER (PARTITION BY y.order_year), 1) AS share_of_year_spend_pct,
    RANK() OVER (PARTITION BY y.order_year ORDER BY y.spend DESC) AS spend_rank
FROM y
ORDER BY y.order_year, spend_rank;

/* name: class_by_condition */
WITH d AS (
    SELECT s.principal_condition, o.drug_class, o.estimated_cost, o.stay_id
    FROM fact_medication_order o
    JOIN fact_inpatient_stay s ON s.stay_id = o.stay_id
    WHERE o.order_status <> 'cancelled'
)
SELECT
    principal_condition,
    COUNT(DISTINCT stay_id) AS stays_with_orders,
    COUNT(*) AS orders,
    ROUND(SUM(estimated_cost), 2) AS spend,
    ROUND(SUM(estimated_cost) / COUNT(DISTINCT stay_id), 2) AS spend_per_stay,
    ROUND(100.0 * SUM(CASE WHEN drug_class = 'antidiabetic' THEN estimated_cost ELSE 0 END) / SUM(estimated_cost), 1) AS antidiabetic_share_pct,
    ROUND(100.0 * SUM(CASE WHEN drug_class = 'anticoagulant' THEN estimated_cost ELSE 0 END) / SUM(estimated_cost), 1) AS anticoagulant_share_pct,
    ROUND(100.0 * SUM(CASE WHEN drug_class = 'statin' THEN estimated_cost ELSE 0 END) / SUM(estimated_cost), 1) AS statin_share_pct,
    ROUND(100.0 * SUM(CASE WHEN drug_class IN ('antidiabetic', 'anticoagulant') THEN estimated_cost ELSE 0 END) / SUM(estimated_cost), 1) AS top2_share_pct
FROM d
GROUP BY principal_condition
ORDER BY spend DESC;

/* name: high_alert_summary */
WITH d AS (
    SELECT * FROM fact_medication_order WHERE order_status <> 'cancelled'
)
SELECT
    CASE WHEN is_high_alert = 1 THEN 'High-alert' ELSE 'Other' END AS alert_group,
    COUNT(*) AS orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_orders_pct,
    ROUND(SUM(estimated_cost), 2) AS spend,
    ROUND(100.0 * SUM(estimated_cost) / SUM(SUM(estimated_cost)) OVER (), 1) AS share_of_spend_pct
FROM d
GROUP BY is_high_alert
ORDER BY is_high_alert DESC;

/* name: status_summary */
SELECT
    order_status,
    COUNT(*) AS orders,
    ROUND(SUM(estimated_cost), 2) AS estimated_cost,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_orders_pct
FROM fact_medication_order
GROUP BY order_status
ORDER BY orders DESC;
