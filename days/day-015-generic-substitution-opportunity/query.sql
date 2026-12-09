-- Day 015: Generic substitution opportunity: brand vs generic share and estimated cost difference
-- (Willow-style inpatient pharmacy question; the tables are generic inventions, not Epic's schema.)
-- Definitions:
--   One row of fact_medication_order = one inpatient medication order. dim_drug.is_brand flags brand products.
--   Molecule = drug_name with the " (brand)" / " (generic)" suffix removed. A molecule is "substitutable"
--     when the catalog carries both a brand and a generic product for it (insulin lispro, rosuvastatin).
--     A brand with no generic in the catalog (apixaban) has no like-for-like swap and is reported separately.
--   Dispensed orders = completed + discontinued (cancelled orders never had a dose, so they carry no spend).
--   Estimated spend = SUM(estimated_cost) = quantity x unit_cost on dispensed orders.
--   Generic price = the generic product's units-weighted average unit cost (SUM(estimated_cost) / SUM(quantity))
--     on its own dispensed orders. Savings if switched = brand spend - brand units x generic price.
--   Annualized = two-year figure / 2 (orders placed 2024-01-01 to 2025-12-31).
-- Data: shared/clinic.db (synthetic), fact_medication_order joined to dim_drug and fact_inpatient_stay.

/* name: cohort_check */
-- Row counts and integrity checks: drug attributes agree with dim_drug, cost = quantity x unit cost,
-- and every brand/generic pair sits in one class.
SELECT
    COUNT(*) AS orders,
    SUM(CASE WHEN o.order_status <> 'cancelled' THEN 1 ELSE 0 END) AS dispensed_orders,
    COUNT(DISTINCT o.drug_id) AS drugs_ordered,
    (SELECT COUNT(*) FROM dim_drug WHERE is_brand = 1) AS brand_products,
    (SELECT COUNT(*) FROM (
        SELECT REPLACE(REPLACE(drug_name, ' (brand)', ''), ' (generic)', '') AS molecule
        FROM dim_drug GROUP BY 1 HAVING SUM(is_brand) >= 1 AND SUM(1 - is_brand) >= 1)) AS substitutable_molecules,
    (SELECT COUNT(*) FROM (
        SELECT REPLACE(REPLACE(drug_name, ' (brand)', ''), ' (generic)', '') AS molecule
        FROM dim_drug GROUP BY 1 HAVING COUNT(DISTINCT drug_class) > 1)) AS pairs_split_across_classes,
    MIN(date(o.ordered_at)) AS first_order_date,
    MAX(date(o.ordered_at)) AS last_order_date,
    SUM(CASE WHEN d.drug_id IS NULL THEN 1 ELSE 0 END) AS orders_without_drug,
    SUM(CASE WHEN d.drug_id IS NOT NULL AND (o.is_brand <> d.is_brand OR o.drug_class <> d.drug_class
                                             OR o.drug_name <> d.drug_name) THEN 1 ELSE 0 END) AS drug_attribute_mismatch,
    SUM(CASE WHEN ABS(o.estimated_cost - o.quantity * o.unit_cost) > 0.05 THEN 1 ELSE 0 END) AS cost_mismatch,
    SUM(CASE WHEN o.quantity IS NULL OR o.quantity <= 0 OR o.unit_cost IS NULL OR o.unit_cost <= 0 THEN 1 ELSE 0 END) AS bad_quantity_or_price,
    ROUND(SUM(CASE WHEN o.order_status <> 'cancelled' THEN o.estimated_cost ELSE 0 END), 2) AS dispensed_spend
FROM fact_medication_order AS o
LEFT JOIN dim_drug AS d ON d.drug_id = o.drug_id;

/* name: brand_share_overall */
-- Brand products as a share of dispensed orders and of estimated spend.
WITH x AS (
    SELECT d.is_brand, COUNT(*) AS orders, SUM(o.quantity) AS units, SUM(o.estimated_cost) AS spend
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    WHERE o.order_status <> 'cancelled'
    GROUP BY d.is_brand
)
SELECT CASE WHEN is_brand = 1 THEN 'Brand' ELSE 'Generic' END AS product_type,
       orders, units, ROUND(spend, 2) AS spend,
       ROUND(100.0 * orders / SUM(orders) OVER (), 1) AS share_of_orders_pct,
       ROUND(100.0 * spend / SUM(spend) OVER (), 1) AS share_of_spend_pct,
       ROUND(spend / units, 2) AS spend_per_unit
FROM x
ORDER BY is_brand DESC;

/* name: by_class */
-- Brand share of dispensed orders and spend for each drug class that contains a brand product.
SELECT o.drug_class,
       GROUP_CONCAT(DISTINCT d.drug_name) AS products,
       COUNT(*) AS orders,
       SUM(d.is_brand) AS brand_orders,
       ROUND(100.0 * SUM(d.is_brand) / COUNT(*), 1) AS brand_share_of_orders_pct,
       ROUND(SUM(o.estimated_cost), 2) AS spend,
       ROUND(SUM(CASE WHEN d.is_brand = 1 THEN o.estimated_cost ELSE 0 END), 2) AS brand_spend,
       ROUND(100.0 * SUM(CASE WHEN d.is_brand = 1 THEN o.estimated_cost ELSE 0 END) / SUM(o.estimated_cost), 1) AS brand_share_of_spend_pct
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
WHERE o.order_status <> 'cancelled'
GROUP BY o.drug_class
HAVING SUM(d.is_brand) > 0
ORDER BY brand_spend DESC;

/* name: pair_savings */
-- Like-for-like generic substitution: what brand units would cost at the generic's own average price.
WITH m AS (
    SELECT REPLACE(REPLACE(d.drug_name, ' (brand)', ''), ' (generic)', '') AS molecule,
           d.drug_class, d.is_brand, o.quantity, o.estimated_cost
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    WHERE o.order_status <> 'cancelled'
),
p AS (
    SELECT molecule, drug_class,
           SUM(is_brand) AS brand_orders,
           SUM(1 - is_brand) AS generic_orders,
           SUM(CASE WHEN is_brand = 1 THEN quantity ELSE 0 END) AS brand_units,
           SUM(CASE WHEN is_brand = 1 THEN estimated_cost ELSE 0 END) AS brand_spend,
           SUM(CASE WHEN is_brand = 0 THEN estimated_cost ELSE 0 END) AS generic_spend,
           SUM(CASE WHEN is_brand = 1 THEN estimated_cost ELSE 0 END) / SUM(CASE WHEN is_brand = 1 THEN quantity END) AS brand_price,
           SUM(CASE WHEN is_brand = 0 THEN estimated_cost ELSE 0 END) / SUM(CASE WHEN is_brand = 0 THEN quantity END) AS generic_price
    FROM m
    GROUP BY molecule, drug_class
    HAVING SUM(is_brand) > 0 AND SUM(1 - is_brand) > 0
)
SELECT molecule, drug_class, brand_orders, generic_orders,
       ROUND(100.0 * brand_orders / (brand_orders + generic_orders), 1) AS brand_share_of_orders_pct,
       brand_units,
       ROUND(brand_price, 2) AS brand_price_per_unit,
       ROUND(generic_price, 2) AS generic_price_per_unit,
       ROUND(brand_price / generic_price, 1) AS price_ratio,
       ROUND(brand_spend, 2) AS brand_spend,
       ROUND(generic_spend, 2) AS generic_spend,
       ROUND(100.0 * brand_spend / (brand_spend + generic_spend), 1) AS brand_share_of_spend_pct,
       ROUND(brand_units * generic_price, 2) AS brand_units_at_generic_price,
       ROUND(brand_spend - brand_units * generic_price, 2) AS savings_two_years,
       ROUND((brand_spend - brand_units * generic_price) / 2, 2) AS savings_per_year,
       ROUND(100.0 * (brand_spend - brand_units * generic_price) / (brand_spend + generic_spend), 1) AS savings_pct_of_molecule_spend
FROM p
ORDER BY savings_two_years DESC;

/* name: savings_scenarios */
-- Annual savings if pharmacy converts a share of brand orders on the two substitutable molecules.
WITH s AS (
    SELECT SUM(CASE WHEN d.is_brand = 1 THEN o.estimated_cost ELSE 0 END) AS brand_spend,
           SUM(CASE WHEN d.is_brand = 1 THEN o.quantity ELSE 0 END) AS brand_units,
           REPLACE(REPLACE(d.drug_name, ' (brand)', ''), ' (generic)', '') AS molecule
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    WHERE o.order_status <> 'cancelled'
    GROUP BY molecule
),
g AS (
    SELECT REPLACE(d.drug_name, ' (generic)', '') AS molecule,
           SUM(o.estimated_cost) / SUM(o.quantity) AS generic_price
    FROM fact_medication_order AS o
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    WHERE o.order_status <> 'cancelled' AND d.drug_name LIKE '% (generic)'
    GROUP BY 1
),
full_switch AS (
    SELECT SUM(s.brand_spend - s.brand_units * g.generic_price) / 2 AS per_year
    FROM s JOIN g ON g.molecule = s.molecule
),
scenario(conversion_pct, label) AS (
    VALUES (25, 'Pilot on one unit'), (50, 'Half of brand orders'), (80, 'Typical formulary target'), (100, 'Full like-for-like switch')
)
SELECT sc.conversion_pct, sc.label,
       ROUND(f.per_year * sc.conversion_pct / 100.0, 2) AS savings_per_year
FROM scenario AS sc CROSS JOIN full_switch AS f
ORDER BY sc.conversion_pct;

/* name: by_year */
-- Brand share by year for each substitutable molecule: is the mix drifting?
SELECT REPLACE(REPLACE(d.drug_name, ' (brand)', ''), ' (generic)', '') AS molecule,
       substr(o.ordered_at, 1, 4) AS order_year,
       COUNT(*) AS orders,
       SUM(d.is_brand) AS brand_orders,
       ROUND(100.0 * SUM(d.is_brand) / COUNT(*), 1) AS brand_share_of_orders_pct
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
WHERE o.order_status <> 'cancelled' AND d.drug_name IN
      ('insulin lispro (brand)', 'insulin lispro (generic)', 'rosuvastatin (brand)', 'rosuvastatin (generic)')
GROUP BY 1, 2
ORDER BY 1, 2;

/* name: by_condition */
-- Brand share by admitting condition, both substitutable molecules together: does one service lean brand?
SELECT s.principal_condition,
       COUNT(*) AS orders,
       SUM(d.is_brand) AS brand_orders,
       ROUND(100.0 * SUM(d.is_brand) / COUNT(*), 1) AS brand_share_of_orders_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(d.is_brand) / COUNT(*) DESC) AS rank_highest
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
WHERE o.order_status <> 'cancelled' AND d.drug_name IN
      ('insulin lispro (brand)', 'insulin lispro (generic)', 'rosuvastatin (brand)', 'rosuvastatin (generic)')
GROUP BY s.principal_condition
ORDER BY brand_share_of_orders_pct DESC, s.principal_condition;

/* name: brand_without_generic */
-- Brand products with no generic in the catalog: no like-for-like swap; any change is a therapeutic
-- interchange decision for the pharmacy and therapeutics committee, not a substitution.
SELECT d.drug_name, d.drug_class,
       COUNT(*) AS dispensed_orders,
       ROUND(SUM(o.estimated_cost), 2) AS spend,
       ROUND(SUM(o.estimated_cost) / 2, 2) AS spend_per_year,
       ROUND(100.0 * SUM(o.estimated_cost) / (SELECT SUM(estimated_cost) FROM fact_medication_order
                                              WHERE order_status <> 'cancelled'), 1) AS share_of_all_spend_pct
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
WHERE o.order_status <> 'cancelled' AND d.is_brand = 1
  AND REPLACE(d.drug_name, ' (brand)', '') NOT IN (
      SELECT REPLACE(drug_name, ' (generic)', '') FROM dim_drug WHERE drug_name LIKE '% (generic)')
GROUP BY d.drug_name, d.drug_class;
