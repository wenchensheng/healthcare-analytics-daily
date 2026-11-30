-- Day 006: Claim denial rate by payer and denial reason
-- Definition: denial rate = denied claims ÷ adjudicated claims (paid + denied). Pending claims are
--   excluded because they have no decision yet (same idea as excluding cancellations from no-show rate).
--   Denied dollars = billed amount on denied claims (what is at risk before any appeal).
--   Payer is the payer on the claim, labelled from dim_payer. Modality comes from the linked appointment
--   (professional claims only; hospital claims have no appointment).
-- Data: shared/clinic.db (synthetic), fact_claim, dim_payer, fact_appointment, service dates Jan 2024-Dec 2025.

/* name: claim_check */
-- Data check: claim statuses, payer join, and denial-reason consistency.
SELECT
    COUNT(*) AS claims,
    SUM(CASE WHEN c.claim_status = 'paid' THEN 1 ELSE 0 END) AS paid,
    SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) AS denied,
    SUM(CASE WHEN c.claim_status = 'pending' THEN 1 ELSE 0 END) AS pending,
    SUM(CASE WHEN y.payer_id IS NULL THEN 1 ELSE 0 END) AS no_payer_match,
    SUM(CASE WHEN c.claim_status = 'denied' AND c.denial_reason IS NULL THEN 1 ELSE 0 END) AS denied_without_reason,
    SUM(CASE WHEN c.claim_status <> 'denied' AND c.denial_reason IS NOT NULL THEN 1 ELSE 0 END) AS reason_on_non_denied,
    SUM(CASE WHEN c.claim_status = 'denied' AND c.paid_amount > 0 THEN 1 ELSE 0 END) AS denied_with_payment,
    (SELECT COUNT(*) FROM (SELECT claim_id FROM fact_claim GROUP BY 1 HAVING COUNT(*) > 1)) AS duplicate_claim_ids,
    MIN(c.service_date) AS min_service_date,
    MAX(c.service_date) AS max_service_date
FROM fact_claim AS c
LEFT JOIN dim_payer AS y ON y.payer_id = c.payer_id;

/* name: overall */
SELECT
    COUNT(*) AS adjudicated_claims,
    SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) / COUNT(*), 1) AS denial_rate_pct,
    ROUND(SUM(billed_amount), 0) AS billed_amount,
    ROUND(SUM(CASE WHEN claim_status = 'denied' THEN billed_amount ELSE 0 END), 0) AS denied_billed_amount,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' THEN billed_amount ELSE 0 END) / SUM(billed_amount), 1)
        AS denied_dollar_pct
FROM fact_claim
WHERE claim_status IN ('paid', 'denied');

/* name: by_claim_type */
SELECT
    claim_type,
    COUNT(*) AS adjudicated_claims,
    SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) / COUNT(*), 1) AS denial_rate_pct,
    ROUND(SUM(CASE WHEN claim_status = 'denied' THEN billed_amount ELSE 0 END), 0) AS denied_billed_amount,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' THEN billed_amount ELSE 0 END) / SUM(billed_amount), 1)
        AS denied_dollar_pct
FROM fact_claim
WHERE claim_status IN ('paid', 'denied')
GROUP BY 1
ORDER BY 1;

/* name: by_year */
SELECT
    substr(service_date, 1, 4) AS year,
    COUNT(*) AS adjudicated_claims,
    SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) / COUNT(*), 1) AS denial_rate_pct
FROM fact_claim
WHERE claim_status IN ('paid', 'denied')
GROUP BY 1
ORDER BY 1;

/* name: by_payer */
WITH t AS (
    SELECT
        y.payer_id,
        y.payer_name,
        y.payer_type,
        COUNT(*) AS adjudicated_claims,
        SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
        SUM(CASE WHEN c.claim_status = 'denied' THEN c.billed_amount ELSE 0 END) AS denied_billed
    FROM fact_claim AS c
    JOIN dim_payer AS y ON y.payer_id = c.payer_id
    WHERE c.claim_status IN ('paid', 'denied')
    GROUP BY 1, 2, 3
)
SELECT
    payer_id,
    payer_name,
    payer_type,
    adjudicated_claims,
    denied_claims,
    ROUND(100.0 * denied_claims / adjudicated_claims, 1) AS denial_rate_pct,
    ROUND(100.0 * adjudicated_claims / SUM(adjudicated_claims) OVER (), 1) AS pct_of_adjudicated,
    ROUND(100.0 * denied_claims / SUM(denied_claims) OVER (), 1) AS pct_of_denials,
    ROUND(denied_billed, 0) AS denied_billed_amount,
    ROUND(100.0 * denied_billed / SUM(denied_billed) OVER (), 1) AS pct_of_denied_dollars,
    RANK() OVER (ORDER BY 1.0 * denied_claims / adjudicated_claims DESC) AS rate_rank
FROM t
ORDER BY rate_rank;

/* name: by_reason */
-- Reason mix among denied claims, with a simple owner grouping for the work queue.
WITH d AS (
    SELECT
        denial_reason,
        CASE
            WHEN denial_reason IN ('authorization', 'eligibility') THEN 'front end (access / registration)'
            WHEN denial_reason IN ('coding', 'medical_necessity') THEN 'mid cycle (documentation / coding)'
            ELSE 'back end (billing / follow-up)'
        END AS owner_group,
        COUNT(*) AS denied_claims,
        SUM(billed_amount) AS denied_billed
    FROM fact_claim
    WHERE claim_status = 'denied'
    GROUP BY 1, 2
)
SELECT
    denial_reason,
    owner_group,
    denied_claims,
    ROUND(100.0 * denied_claims / SUM(denied_claims) OVER (), 1) AS pct_of_denials,
    ROUND(1000.0 * denied_claims / (SELECT COUNT(*) FROM fact_claim WHERE claim_status IN ('paid', 'denied')), 1)
        AS denials_per_1000_adjudicated,
    ROUND(denied_billed, 0) AS denied_billed_amount,
    ROUND(100.0 * denied_billed / SUM(denied_billed) OVER (), 1) AS pct_of_denied_dollars
FROM d
ORDER BY denied_claims DESC;

/* name: by_owner_group */
SELECT
    CASE
        WHEN denial_reason IN ('authorization', 'eligibility') THEN 'front end (access / registration)'
        WHEN denial_reason IN ('coding', 'medical_necessity') THEN 'mid cycle (documentation / coding)'
        ELSE 'back end (billing / follow-up)'
    END AS owner_group,
    COUNT(*) AS denied_claims,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_denials,
    ROUND(SUM(billed_amount), 0) AS denied_billed_amount,
    ROUND(100.0 * SUM(billed_amount) / SUM(SUM(billed_amount)) OVER (), 1) AS pct_of_denied_dollars
FROM fact_claim
WHERE claim_status = 'denied'
GROUP BY 1
ORDER BY denied_claims DESC;

/* name: payer_by_reason */
-- Reason-specific denial rate: denials for that reason per 1,000 adjudicated claims of that payer,
-- plus the reason's share of the payer's own denials.
WITH adj AS (
    SELECT payer_id, COUNT(*) AS adjudicated_claims,
           SUM(CASE WHEN claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims
    FROM fact_claim
    WHERE claim_status IN ('paid', 'denied')
    GROUP BY 1
),
den AS (
    SELECT payer_id, denial_reason, COUNT(*) AS n
    FROM fact_claim
    WHERE claim_status = 'denied'
    GROUP BY 1, 2
)
SELECT
    y.payer_name,
    d.denial_reason,
    d.n AS denied_claims,
    a.adjudicated_claims,
    ROUND(1000.0 * d.n / a.adjudicated_claims, 1) AS denials_per_1000_adjudicated,
    ROUND(100.0 * d.n / a.denied_claims, 1) AS pct_of_payer_denials
FROM den AS d
JOIN adj AS a ON a.payer_id = d.payer_id
JOIN dim_payer AS y ON y.payer_id = d.payer_id
ORDER BY y.payer_name, d.n DESC;

/* name: reason_share_spread */
-- Does the reason mix differ by payer? Min and max share of each payer's denials, per reason.
WITH den AS (
    SELECT payer_id, denial_reason, COUNT(*) AS n,
           SUM(COUNT(*)) OVER (PARTITION BY payer_id) AS payer_denials
    FROM fact_claim
    WHERE claim_status = 'denied'
    GROUP BY 1, 2
)
SELECT
    denial_reason,
    ROUND(MIN(100.0 * n / payer_denials), 1) AS min_pct_of_payer_denials,
    ROUND(MAX(100.0 * n / payer_denials), 1) AS max_pct_of_payer_denials,
    ROUND(MAX(100.0 * n / payer_denials) - MIN(100.0 * n / payer_denials), 1) AS spread_pts
FROM den
GROUP BY 1
ORDER BY SUM(n) DESC;

/* name: payer_by_modality */
-- Professional claims only: denial rate by payer and the visit's modality.
-- fact_appointment has no index on appointment_id; a MATERIALIZED CTE lets SQLite build one on the fly.
WITH appt AS MATERIALIZED (SELECT appointment_id, modality FROM fact_appointment)
SELECT
    y.payer_name,
    a.modality,
    COUNT(*) AS adjudicated_claims,
    SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
    ROUND(100.0 * SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) / COUNT(*), 1) AS denial_rate_pct
FROM fact_claim AS c
JOIN appt AS a ON a.appointment_id = c.appointment_id
JOIN dim_payer AS y ON y.payer_id = c.payer_id
WHERE c.claim_status IN ('paid', 'denied')
  AND c.claim_type = 'professional'
GROUP BY 1, 2
ORDER BY 1, 2;

/* name: by_modality */
-- fact_appointment has no index on appointment_id; a MATERIALIZED CTE lets SQLite build one on the fly.
WITH appt AS MATERIALIZED (SELECT appointment_id, modality FROM fact_appointment)
SELECT
    a.modality,
    COUNT(*) AS adjudicated_claims,
    SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) AS denied_claims,
    ROUND(100.0 * SUM(CASE WHEN c.claim_status = 'denied' THEN 1 ELSE 0 END) / COUNT(*), 1) AS denial_rate_pct
FROM fact_claim AS c
JOIN appt AS a ON a.appointment_id = c.appointment_id
WHERE c.claim_status IN ('paid', 'denied')
  AND c.claim_type = 'professional'
GROUP BY 1
ORDER BY denial_rate_pct DESC;

/* name: payer_observed_vs_expected */
-- Expected denials = each payer's claims scored at the network denial rate for the same
-- claim type and modality (indirect standardization). Ratio > 1 means more denials than the mix predicts.
-- fact_appointment has no index on appointment_id; a MATERIALIZED CTE lets SQLite build one on the fly.
WITH appt AS MATERIALIZED (SELECT appointment_id, modality FROM fact_appointment)
,
c AS (
    SELECT
        f.payer_id,
        f.claim_type || ':' || COALESCE(a.modality, 'inpatient') AS cell,
        CASE WHEN f.claim_status = 'denied' THEN 1 ELSE 0 END AS is_denied
    FROM fact_claim AS f
    LEFT JOIN appt AS a ON a.appointment_id = f.appointment_id
    WHERE f.claim_status IN ('paid', 'denied')
),
cell_rate AS (
    SELECT cell, AVG(is_denied) AS rate FROM c GROUP BY 1
)
SELECT
    y.payer_name,
    COUNT(*) AS adjudicated_claims,
    SUM(c.is_denied) AS observed_denials,
    ROUND(SUM(r.rate), 1) AS expected_denials,
    ROUND(SUM(c.is_denied) / SUM(r.rate), 2) AS observed_to_expected,
    ROUND(SUM(c.is_denied) - SUM(r.rate), 0) AS excess_denials
FROM c
JOIN cell_rate AS r ON r.cell = c.cell
JOIN dim_payer AS y ON y.payer_id = c.payer_id
GROUP BY 1
ORDER BY observed_to_expected DESC;
