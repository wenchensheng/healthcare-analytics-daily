-- Day 016: Opioid ordering rate by attending specialty during inpatient stays
-- (Willow-style inpatient pharmacy question; the tables are generic inventions, not Epic's schema.)
-- Definitions:
--   One row of fact_inpatient_stay = one hospital stay; its provider_id is the attending, and the
--     attending's specialty comes from dim_provider. One row of fact_medication_order = one order.
--   Opioid order = an order whose drug is in dim_drug class 'opioid' (hydrocodone-acetaminophen,
--     oxycodone, hydromorphone). Ordering behaviour is the question, so every order counts,
--     including ones later cancelled; a dispensed-only version is shown as a sensitivity check.
--   Opioid stay rate = stays with at least one opioid order / all stays.
--   Opioid orders per 100 patient-days = opioid orders / sum(los_days) * 100.
--   Case-mix expected rate for an attending = average, over that attending's stays, of the
--     hospital-wide opioid stay rate for each stay's principal condition (indirect standardization).
--   O/E = observed opioid stays / expected opioid stays. z = (O - E) / SQRT(sum of p * (1 - p)).
--     |z| > 1.96 is outside the 95% funnel limit, |z| > 3.09 outside 99.8%.
--   Requires SQLite 3.35+ built with math functions (SQRT); Python 3.11+ ships with it.
-- Data: shared/clinic.db (synthetic, fictional Amber Ridge Health), stays admitted 2024-2025.

/* name: cohort_check */
WITH stay_flags AS (
    SELECT s.stay_id,
           MAX(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS has_opioid
    FROM fact_inpatient_stay AS s
    LEFT JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    LEFT JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id
)
SELECT
    (SELECT COUNT(*) FROM fact_inpatient_stay) AS stays,
    (SELECT SUM(los_days) FROM fact_inpatient_stay) AS patient_days,
    (SELECT COUNT(*) FROM fact_medication_order) AS orders,
    (SELECT COUNT(*) FROM fact_medication_order AS o JOIN dim_drug AS d ON d.drug_id = o.drug_id
      WHERE d.drug_class = 'opioid') AS opioid_orders,
    (SELECT COUNT(*) FROM dim_drug WHERE drug_class = 'opioid') AS opioid_products,
    (SELECT SUM(has_opioid) FROM stay_flags) AS opioid_stays,
    (SELECT COUNT(DISTINCT specialty) FROM dim_provider) AS specialties_in_directory,
    (SELECT COUNT(DISTINCT p.specialty) FROM fact_inpatient_stay AS s
       JOIN dim_provider AS p ON p.provider_id = s.provider_id) AS specialties_attending,
    (SELECT COUNT(DISTINCT provider_id) FROM fact_inpatient_stay) AS attending_providers,
    (SELECT COUNT(*) FROM fact_inpatient_stay AS s
      WHERE NOT EXISTS (SELECT 1 FROM dim_provider AS p WHERE p.provider_id = s.provider_id)) AS stays_without_provider,
    (SELECT COUNT(*) FROM fact_medication_order AS o
      WHERE NOT EXISTS (SELECT 1 FROM fact_inpatient_stay AS s WHERE s.stay_id = o.stay_id)) AS orders_without_stay,
    (SELECT COUNT(*) FROM fact_medication_order AS o JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
      WHERE o.patient_id <> s.patient_id) AS order_patient_mismatch,
    (SELECT COUNT(*) FROM fact_medication_order AS o JOIN fact_inpatient_stay AS s ON s.stay_id = o.stay_id
      WHERE date(o.ordered_at) < s.admission_date OR date(o.ordered_at) > s.discharge_date) AS orders_outside_stay,
    (SELECT COUNT(*) FROM fact_medication_order AS o JOIN dim_drug AS d ON d.drug_id = o.drug_id
      WHERE o.drug_class <> d.drug_class) AS drug_class_mismatch,
    (SELECT COUNT(*) FROM fact_medication_order
      WHERE drug_name = 'hydrocodone-acetaminophen' AND route = 'IV') AS iv_hydrocodone_orders,
    (SELECT MIN(admission_date) FROM fact_inpatient_stay) AS first_admission,
    (SELECT MAX(admission_date) FROM fact_inpatient_stay) AS last_admission;

/* name: by_specialty */
-- Start from the provider directory so specialties with no inpatient stays still show up.
WITH stay AS (
    SELECT s.stay_id, s.provider_id, s.los_days,
           SUM(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS opioid_orders,
           SUM(CASE WHEN d.drug_class = 'opioid' AND o.order_status <> 'cancelled' THEN 1 ELSE 0 END) AS opioid_dispensed
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id, s.provider_id, s.los_days
)
SELECT p.specialty,
       COUNT(DISTINCT p.provider_id) AS providers,
       COUNT(DISTINCT st.provider_id) AS attending_providers,
       COUNT(st.stay_id) AS stays,
       COALESCE(SUM(st.los_days), 0) AS patient_days,
       COALESCE(SUM(st.opioid_orders > 0), 0) AS opioid_stays,
       ROUND(100.0 * SUM(st.opioid_orders > 0) / NULLIF(COUNT(st.stay_id), 0), 1) AS opioid_stay_rate_pct,
       ROUND(100.0 * SUM(st.opioid_dispensed > 0) / NULLIF(COUNT(st.stay_id), 0), 1) AS dispensed_opioid_stay_rate_pct,
       COALESCE(SUM(st.opioid_orders), 0) AS opioid_orders,
       ROUND(100.0 * SUM(st.opioid_orders) / NULLIF(SUM(st.los_days), 0), 1) AS opioid_orders_per_100_patient_days
FROM dim_provider AS p
LEFT JOIN stay AS st ON st.provider_id = p.provider_id
GROUP BY p.specialty
ORDER BY stays DESC, p.specialty;

/* name: by_condition */
WITH stay AS (
    SELECT s.stay_id, s.principal_condition, s.los_days,
           SUM(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS opioid_orders
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id, s.principal_condition, s.los_days
),
agg AS (
    SELECT principal_condition,
           COUNT(*) AS stays,
           SUM(los_days) AS patient_days,
           SUM(opioid_orders > 0) AS opioid_stays,
           SUM(opioid_orders) AS opioid_orders
    FROM stay
    GROUP BY principal_condition
)
SELECT principal_condition, stays, patient_days, opioid_stays,
       ROUND(100.0 * opioid_stays / stays, 1) AS opioid_stay_rate_pct,
       opioid_orders,
       ROUND(100.0 * opioid_orders / patient_days, 1) AS opioid_orders_per_100_patient_days,
       ROUND(100.0 * stays / SUM(stays) OVER (), 1) AS share_of_stays_pct,
       ROUND(100.0 * opioid_stays / SUM(opioid_stays) OVER (), 1) AS share_of_opioid_stays_pct,
       RANK() OVER (ORDER BY 1.0 * opioid_stays / stays DESC) AS rank_highest
FROM agg
ORDER BY opioid_stay_rate_pct DESC;

/* name: by_attending */
-- Indirect standardization on principal condition, then a funnel-style z-score per attending.
WITH stay AS (
    SELECT s.stay_id, s.provider_id, s.principal_condition, s.los_days,
           MAX(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS has_opioid,
           SUM(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS opioid_orders
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id, s.provider_id, s.principal_condition, s.los_days
),
cond_rate AS (
    SELECT principal_condition, AVG(has_opioid) AS p FROM stay GROUP BY principal_condition
),
overall AS (SELECT AVG(has_opioid) AS p_all FROM stay),
agg AS (
    SELECT st.provider_id,
           COUNT(*) AS stays,
           SUM(st.los_days) AS patient_days,
           SUM(st.has_opioid) AS opioid_stays,
           SUM(st.opioid_orders) AS opioid_orders,
           SUM(c.p) AS expected,
           SUM(c.p * (1 - c.p)) AS var_expected,
           SUM(st.principal_condition IN ('joint_replacement', 'other_surgical')) AS surgical_stays
    FROM stay AS st
    JOIN cond_rate AS c ON c.principal_condition = st.principal_condition
    GROUP BY st.provider_id
)
SELECT a.provider_id, p.specialty, a.stays, a.patient_days, a.opioid_stays,
       ROUND(100.0 * a.opioid_stays / a.stays, 1) AS opioid_stay_rate_pct,
       ROUND(100.0 * a.surgical_stays / a.stays, 1) AS surgical_share_pct,
       ROUND(a.expected, 1) AS expected_opioid_stays,
       ROUND(100.0 * a.expected / a.stays, 1) AS expected_rate_pct,
       ROUND(a.opioid_stays / a.expected, 2) AS o_to_e,
       ROUND(100.0 * o.p_all * a.opioid_stays / a.expected, 1) AS adjusted_rate_pct,
       ROUND((a.opioid_stays - a.expected) / SQRT(a.var_expected), 2) AS z,
       ROUND(100.0 * (a.expected - 1.96 * SQRT(a.var_expected)) / a.stays, 1) AS lower_95_rate_pct,
       ROUND(100.0 * (a.expected + 1.96 * SQRT(a.var_expected)) / a.stays, 1) AS upper_95_rate_pct,
       CASE WHEN ABS((a.opioid_stays - a.expected) / SQRT(a.var_expected)) > 3.09 THEN 'outside 99.8%'
            WHEN ABS((a.opioid_stays - a.expected) / SQRT(a.var_expected)) > 1.96 THEN 'outside 95%'
            ELSE 'within limits' END AS funnel_flag,
       a.opioid_orders,
       ROUND(100.0 * a.opioid_orders / a.patient_days, 1) AS opioid_orders_per_100_patient_days,
       RANK() OVER (ORDER BY 1.0 * a.opioid_stays / a.stays DESC) AS rank_raw,
       RANK() OVER (ORDER BY a.opioid_stays / a.expected DESC) AS rank_adjusted
FROM agg AS a
JOIN dim_provider AS p ON p.provider_id = a.provider_id
CROSS JOIN overall AS o
ORDER BY a.provider_id;

/* name: attending_spread */
-- How wide is the hospitalist spread, raw and after case mix, against what chance alone would give?
WITH b AS (
    SELECT s.provider_id, s.stay_id, s.principal_condition,
           MAX(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS has_opioid
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.provider_id, s.stay_id, s.principal_condition
),
c AS (SELECT principal_condition, AVG(has_opioid) AS p FROM b GROUP BY principal_condition),
overall AS (SELECT AVG(has_opioid) AS p_all, COUNT(*) AS n_all FROM b),
a AS (
    SELECT b.provider_id, COUNT(*) AS n, AVG(b.has_opioid) AS raw, SUM(b.has_opioid) AS obs,
           SUM(c.p) AS expected, SUM(c.p * (1 - c.p)) AS v
    FROM b JOIN c ON c.principal_condition = b.principal_condition
    GROUP BY b.provider_id
)
SELECT COUNT(*) AS attendings,
       ROUND(100.0 * MIN(raw), 1) AS lowest_raw_rate_pct,
       ROUND(100.0 * MAX(raw), 1) AS highest_raw_rate_pct,
       ROUND(100.0 * (MAX(raw) - MIN(raw)), 1) AS raw_spread_pts,
       ROUND(100.0 * MIN(o.p_all * obs / expected), 1) AS lowest_adjusted_rate_pct,
       ROUND(100.0 * MAX(o.p_all * obs / expected), 1) AS highest_adjusted_rate_pct,
       ROUND(100.0 * (MAX(o.p_all * obs / expected) - MIN(o.p_all * obs / expected)), 1) AS adjusted_spread_pts,
       ROUND(MIN(obs / expected), 2) AS lowest_o_to_e,
       ROUND(MAX(obs / expected), 2) AS highest_o_to_e,
       ROUND(MAX(ABS((obs - expected) / SQRT(v))), 2) AS largest_abs_z,
       SUM(ABS((obs - expected) / SQRT(v)) > 1.96) AS outside_95,
       SUM(ABS((obs - expected) / SQRT(v)) > 3.09) AS outside_99_8,
       ROUND(0.05 * COUNT(*), 1) AS expected_outside_95_by_chance,
       ROUND(100.0 * o.p_all, 1) AS hospital_rate_pct,
       ROUND(100.0 * 1.96 * SQRT(o.p_all * (1 - o.p_all) / (1.0 * o.n_all / COUNT(*))), 1) AS chance_band_pts_at_avg_caseload
FROM a CROSS JOIN overall AS o;

/* name: opioid_mix */
SELECT o.drug_name, o.route,
       COUNT(*) AS orders,
       SUM(o.order_status <> 'cancelled') AS dispensed_orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_opioid_orders_pct,
       ROUND(100.0 * SUM(o.order_status = 'cancelled') / COUNT(*), 1) AS cancelled_pct,
       CASE WHEN o.drug_name = 'hydrocodone-acetaminophen' AND o.route = 'IV' THEN 1 ELSE 0 END AS route_implausible
FROM fact_medication_order AS o
JOIN dim_drug AS d ON d.drug_id = o.drug_id
WHERE d.drug_class = 'opioid'
GROUP BY o.drug_name, o.route
ORDER BY o.drug_name, o.route;

/* name: multimodal */
-- Is an opioid stay also given the first-line non-opioid analgesic (acetaminophen)?
WITH stay AS (
    SELECT s.stay_id,
           MAX(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS has_opioid,
           MAX(CASE WHEN d.drug_name = 'acetaminophen' THEN 1 ELSE 0 END) AS has_acetaminophen,
           MAX(CASE WHEN d.drug_class = 'opioid' AND o.route = 'IV' THEN 1 ELSE 0 END) AS has_iv_opioid
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id
)
SELECT CASE has_opioid WHEN 1 THEN 'opioid stay' ELSE 'no opioid' END AS stay_group,
       COUNT(*) AS stays,
       SUM(has_acetaminophen) AS with_acetaminophen,
       ROUND(100.0 * SUM(has_acetaminophen) / COUNT(*), 1) AS acetaminophen_pct,
       SUM(has_iv_opioid) AS with_iv_opioid,
       ROUND(100.0 * SUM(has_iv_opioid) / COUNT(*), 1) AS iv_opioid_pct
FROM stay
GROUP BY has_opioid
ORDER BY has_opioid DESC;

/* name: by_year */
WITH stay AS (
    SELECT s.stay_id, substr(s.admission_date, 1, 4) AS admit_year, s.los_days,
           SUM(CASE WHEN d.drug_class = 'opioid' THEN 1 ELSE 0 END) AS opioid_orders
    FROM fact_inpatient_stay AS s
    JOIN fact_medication_order AS o ON o.stay_id = s.stay_id
    JOIN dim_drug AS d ON d.drug_id = o.drug_id
    GROUP BY s.stay_id, admit_year, s.los_days
)
SELECT admit_year, COUNT(*) AS stays, SUM(opioid_orders > 0) AS opioid_stays,
       ROUND(100.0 * SUM(opioid_orders > 0) / COUNT(*), 1) AS opioid_stay_rate_pct,
       SUM(opioid_orders) AS opioid_orders,
       ROUND(100.0 * SUM(opioid_orders) / SUM(los_days), 1) AS opioid_orders_per_100_patient_days
FROM stay
GROUP BY admit_year
ORDER BY admit_year;
