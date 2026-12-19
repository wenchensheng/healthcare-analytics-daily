-- Day 028: Denial rework queue: unpaid denials with recoverable reasons (coding, authorization) vs low-yield reasons
-- Data: shared/clinic.db (synthetic Amber Ridge Health, service dates Jan 2024-Dec 2025). Snapshot date = 2025-12-31.
--
-- Rules used throughout:
--   * Unpaid denial = claim_status 'denied'. Every denied claim has paid_amount 0 and a denial_reason (see denial_check).
--   * Denied dollars = billed_amount on denied claims (the amount at risk before any appeal or correction).
--   * Age = ar_days, days from service date to 2025-12-31.
--   * Rework group by denial reason:
--       Recoverable  = authorization, coding        (fixable by retro-authorization/appeal or a corrected claim)
--       Review first = eligibility, medical_necessity (sometimes recoverable; needs a coverage or documentation check)
--       Low-yield    = duplicate, timely_filing     (usually written off or reconciled, rarely paid on rework)
--   * Illustrative timely-filing-style cut-off: 365 days from service. Denials older than 365 days are treated as
--     past a typical payer window; this is an assumption for prioritising, not a payer contract term.
--   * Priority tiers:
--       P1 Recoverable, 0-365 days      P2 Review first, 0-365 days
--       P3 Recoverable, over 365 days   P4 Review first, over 365 days      P5 Low-yield, any age

/* name: denial_check */
SELECT
    COUNT(*) AS claims,
    SUM(claim_status = 'denied') AS denied_claims,
    SUM(claim_status = 'denied' AND paid_amount = 0) AS denied_unpaid,
    SUM(claim_status = 'denied' AND denial_reason IS NULL) AS denied_without_reason,
    SUM(claim_status <> 'denied' AND denial_reason IS NOT NULL) AS reason_on_non_denied,
    SUM(claim_status = 'denied' AND ar_days <> CAST(julianday('2025-12-31') - julianday(service_date) AS INTEGER)) AS age_mismatches,
    MIN(service_date) AS first_service_date,
    MAX(service_date) AS last_service_date
FROM fact_claim;

/* name: by_reason */
WITH d AS (
    SELECT * FROM fact_claim WHERE claim_status = 'denied'
),
t AS (SELECT COUNT(*) AS n, SUM(billed_amount) AS billed FROM d)
SELECT
    d.denial_reason,
    CASE WHEN d.denial_reason IN ('authorization', 'coding') THEN 'Recoverable'
         WHEN d.denial_reason IN ('eligibility', 'medical_necessity') THEN 'Review first'
         ELSE 'Low-yield' END AS rework_group,
    COUNT(*) AS denied_claims,
    ROUND(100.0 * COUNT(*) / t.n, 1) AS share_of_claims_pct,
    ROUND(SUM(d.billed_amount), 2) AS denied_billed,
    ROUND(100.0 * SUM(d.billed_amount) / t.billed, 1) AS share_of_dollars_pct,
    ROUND(AVG(d.billed_amount), 2) AS avg_billed,
    SUM(d.claim_type = 'hospital') AS hospital_claims,
    SUM(d.ar_days <= 365) AS claims_within_365,
    ROUND(SUM(CASE WHEN d.ar_days <= 365 THEN d.billed_amount ELSE 0 END), 2) AS billed_within_365,
    SUM(d.ar_days > 365) AS claims_over_365,
    ROUND(SUM(CASE WHEN d.ar_days > 365 THEN d.billed_amount ELSE 0 END), 2) AS billed_over_365
FROM d CROSS JOIN t
GROUP BY d.denial_reason
ORDER BY denied_billed DESC;

/* name: by_group */
WITH d AS (
    SELECT billed_amount, ar_days,
           CASE WHEN denial_reason IN ('authorization', 'coding') THEN 'Recoverable'
                WHEN denial_reason IN ('eligibility', 'medical_necessity') THEN 'Review first'
                ELSE 'Low-yield' END AS rework_group
    FROM fact_claim WHERE claim_status = 'denied'
),
t AS (SELECT COUNT(*) AS n, SUM(billed_amount) AS billed FROM d)
SELECT
    d.rework_group,
    COUNT(*) AS denied_claims,
    ROUND(100.0 * COUNT(*) / t.n, 1) AS share_of_claims_pct,
    ROUND(SUM(d.billed_amount), 2) AS denied_billed,
    ROUND(100.0 * SUM(d.billed_amount) / t.billed, 1) AS share_of_dollars_pct,
    SUM(d.ar_days <= 365) AS claims_within_365,
    ROUND(SUM(CASE WHEN d.ar_days <= 365 THEN d.billed_amount ELSE 0 END), 2) AS billed_within_365,
    ROUND(100.0 * SUM(CASE WHEN d.ar_days <= 365 THEN d.billed_amount ELSE 0 END) / SUM(d.billed_amount), 1) AS within_365_dollar_pct,
    SUM(d.ar_days > 365) AS claims_over_365,
    ROUND(SUM(CASE WHEN d.ar_days > 365 THEN d.billed_amount ELSE 0 END), 2) AS billed_over_365
FROM d CROSS JOIN t
GROUP BY d.rework_group
ORDER BY CASE d.rework_group WHEN 'Recoverable' THEN 1 WHEN 'Review first' THEN 2 ELSE 3 END;

/* name: group_by_age */
WITH d AS (
    SELECT billed_amount,
           CASE WHEN denial_reason IN ('authorization', 'coding') THEN 'Recoverable'
                WHEN denial_reason IN ('eligibility', 'medical_necessity') THEN 'Review first'
                ELSE 'Low-yield' END AS rework_group,
           CASE WHEN ar_days <= 90 THEN '0-90'
                WHEN ar_days <= 180 THEN '91-180'
                WHEN ar_days <= 365 THEN '181-365'
                ELSE 'over 365' END AS age_band,
           CASE WHEN ar_days <= 90 THEN 1 WHEN ar_days <= 180 THEN 2 WHEN ar_days <= 365 THEN 3 ELSE 4 END AS band_order
    FROM fact_claim WHERE claim_status = 'denied'
)
SELECT
    rework_group,
    age_band,
    COUNT(*) AS denied_claims,
    ROUND(SUM(billed_amount), 2) AS denied_billed,
    ROUND(100.0 * SUM(billed_amount) / SUM(SUM(billed_amount)) OVER (PARTITION BY rework_group), 1) AS share_of_group_dollars_pct
FROM d
GROUP BY rework_group, age_band, band_order
ORDER BY CASE rework_group WHEN 'Recoverable' THEN 1 WHEN 'Review first' THEN 2 ELSE 3 END, band_order;

/* name: priority_tiers */
WITH d AS (
    SELECT billed_amount, claim_type,
           CASE
               WHEN denial_reason IN ('authorization', 'coding') AND ar_days <= 365 THEN 'P1'
               WHEN denial_reason IN ('eligibility', 'medical_necessity') AND ar_days <= 365 THEN 'P2'
               WHEN denial_reason IN ('authorization', 'coding') THEN 'P3'
               WHEN denial_reason IN ('eligibility', 'medical_necessity') THEN 'P4'
               ELSE 'P5'
           END AS tier
    FROM fact_claim WHERE claim_status = 'denied'
),
t AS (SELECT COUNT(*) AS n, SUM(billed_amount) AS billed FROM d),
tiers AS (
    SELECT tier,
           CASE tier
               WHEN 'P1' THEN 'Recoverable, 0-365 days'
               WHEN 'P2' THEN 'Review first, 0-365 days'
               WHEN 'P3' THEN 'Recoverable, over 365 days'
               WHEN 'P4' THEN 'Review first, over 365 days'
               ELSE 'Low-yield, any age' END AS tier_label,
           COUNT(*) AS denied_claims,
           SUM(billed_amount) AS billed,
           SUM(claim_type = 'hospital') AS hospital_claims,
           SUM(CASE WHEN claim_type = 'hospital' THEN billed_amount ELSE 0 END) AS hospital_billed
    FROM d GROUP BY tier
)
SELECT
    tiers.tier,
    tier_label,
    denied_claims,
    ROUND(100.0 * denied_claims / t.n, 1) AS share_of_claims_pct,
    ROUND(tiers.billed, 2) AS denied_billed,
    ROUND(100.0 * tiers.billed / t.billed, 1) AS share_of_dollars_pct,
    ROUND(100.0 * SUM(tiers.billed) OVER (ORDER BY tiers.tier) / t.billed, 1) AS cumulative_dollars_pct,
    hospital_claims,
    ROUND(hospital_billed, 2) AS hospital_billed,
    ROUND(tiers.billed / denied_claims, 2) AS avg_billed_per_claim
FROM tiers CROSS JOIN t
ORDER BY tiers.tier;

/* name: payer_group */
WITH d AS (
    SELECT c.payer_id, c.billed_amount,
           CASE WHEN c.denial_reason IN ('authorization', 'coding') THEN 'Recoverable'
                WHEN c.denial_reason IN ('eligibility', 'medical_necessity') THEN 'Review first'
                ELSE 'Low-yield' END AS rework_group,
           c.ar_days
    FROM fact_claim c WHERE c.claim_status = 'denied'
)
SELECT
    d.payer_id,
    p.payer_name,
    COUNT(*) AS denied_claims,
    ROUND(SUM(d.billed_amount), 2) AS denied_billed,
    ROUND(SUM(CASE WHEN d.rework_group = 'Recoverable' THEN d.billed_amount ELSE 0 END), 2) AS recoverable_billed,
    ROUND(100.0 * SUM(CASE WHEN d.rework_group = 'Recoverable' THEN d.billed_amount ELSE 0 END) / SUM(d.billed_amount), 1) AS recoverable_dollar_pct,
    SUM(d.rework_group = 'Recoverable' AND d.ar_days <= 365) AS p1_claims,
    ROUND(SUM(CASE WHEN d.rework_group = 'Recoverable' AND d.ar_days <= 365 THEN d.billed_amount ELSE 0 END), 2) AS p1_billed,
    ROUND(SUM(CASE WHEN d.rework_group = 'Low-yield' THEN d.billed_amount ELSE 0 END), 2) AS low_yield_billed
FROM d JOIN dim_payer p ON p.payer_id = d.payer_id
GROUP BY d.payer_id, p.payer_name
ORDER BY p1_billed DESC;

/* name: claim_type_group */
WITH d AS (
    SELECT claim_type, billed_amount,
           CASE WHEN denial_reason IN ('authorization', 'coding') THEN 'Recoverable'
                WHEN denial_reason IN ('eligibility', 'medical_necessity') THEN 'Review first'
                ELSE 'Low-yield' END AS rework_group
    FROM fact_claim WHERE claim_status = 'denied'
)
SELECT
    claim_type,
    rework_group,
    COUNT(*) AS denied_claims,
    ROUND(SUM(billed_amount), 2) AS denied_billed,
    ROUND(AVG(billed_amount), 2) AS avg_billed,
    ROUND(100.0 * SUM(billed_amount) / SUM(SUM(billed_amount)) OVER (), 1) AS share_of_all_denied_dollars_pct
FROM d
GROUP BY claim_type, rework_group
ORDER BY claim_type DESC, denied_billed DESC;

/* name: p1_top_claims */
-- The 20 largest P1 claims: recoverable reason, 365 days or less. Work these first by dollar value.
SELECT
    ROW_NUMBER() OVER (ORDER BY c.billed_amount DESC, c.claim_id) AS queue_rank,
    c.claim_id,
    c.claim_type,
    p.payer_name,
    c.clinic_id,
    c.service_date,
    c.ar_days,
    c.denial_reason,
    ROUND(c.billed_amount, 2) AS billed_amount
FROM fact_claim c JOIN dim_payer p ON p.payer_id = c.payer_id
WHERE c.claim_status = 'denied'
  AND c.denial_reason IN ('authorization', 'coding')
  AND c.ar_days <= 365
ORDER BY queue_rank
LIMIT 20;

/* name: p1_concentration */
-- How much of the P1 dollars sits in hospital claims and in the largest claims.
WITH p1 AS (
    SELECT claim_id, claim_type, billed_amount,
           ROW_NUMBER() OVER (ORDER BY billed_amount DESC, claim_id) AS rn
    FROM fact_claim
    WHERE claim_status = 'denied' AND denial_reason IN ('authorization', 'coding') AND ar_days <= 365
)
SELECT
    COUNT(*) AS p1_claims,
    ROUND(SUM(billed_amount), 2) AS p1_billed,
    SUM(claim_type = 'hospital') AS hospital_claims,
    ROUND(SUM(CASE WHEN claim_type = 'hospital' THEN billed_amount ELSE 0 END), 2) AS hospital_billed,
    ROUND(100.0 * SUM(CASE WHEN claim_type = 'hospital' THEN billed_amount ELSE 0 END) / SUM(billed_amount), 1) AS hospital_dollar_pct,
    SUM(claim_type = 'professional') AS professional_claims,
    ROUND(SUM(CASE WHEN claim_type = 'professional' THEN billed_amount ELSE 0 END), 2) AS professional_billed,
    ROUND(SUM(CASE WHEN rn <= 20 THEN billed_amount ELSE 0 END), 2) AS top20_billed,
    ROUND(100.0 * SUM(CASE WHEN rn <= 20 THEN billed_amount ELSE 0 END) / SUM(billed_amount), 1) AS top20_dollar_pct
FROM p1;
