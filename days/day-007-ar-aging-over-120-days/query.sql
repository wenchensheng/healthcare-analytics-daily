-- Day 007: Accounts receivable aging: share of unpaid balances older than 120 days
-- Definition: open AR = billed amount still unpaid on 2025-12-31 (the study end), i.e. every pending
--   claim (no payer decision yet) and every denied claim (no payment, not written off or recovered).
--   Paid claims carry no balance. Age = days from service date (discharge date for hospital claims)
--   to 2025-12-31, stored as ar_days. Headline metric: share of open AR dollars older than 120 days.
--   Aging buckets: 0-30, 31-60, 61-90, 91-120, 121-365, over 365 days.
-- Data: shared/clinic.db (synthetic), fact_claim, dim_payer, dim_clinic, service dates Jan 2024-Dec 2025.

/* name: claim_check */
-- Data check: open-claim balances and the stored age agree with the service date.
SELECT
    COUNT(*) AS claims,
    SUM(CASE WHEN claim_status IN ('pending', 'denied') THEN 1 ELSE 0 END) AS open_claims,
    SUM(CASE WHEN claim_status = 'paid' THEN 1 ELSE 0 END) AS paid_claims,
    SUM(CASE WHEN claim_status = 'paid' AND ar_days <> 0 THEN 1 ELSE 0 END) AS paid_with_age,
    SUM(CASE WHEN claim_status IN ('pending', 'denied') AND paid_amount > 0 THEN 1 ELSE 0 END) AS open_with_payment,
    SUM(CASE WHEN claim_status IN ('pending', 'denied') AND ar_days IS NULL THEN 1 ELSE 0 END) AS open_without_age,
    SUM(CASE WHEN claim_status IN ('pending', 'denied')
              AND ar_days <> CAST(julianday('2025-12-31') - julianday(service_date) AS INTEGER) THEN 1 ELSE 0 END)
        AS age_mismatch,
    SUM(CASE WHEN billed_amount IS NULL OR billed_amount <= 0 THEN 1 ELSE 0 END) AS bad_billed_amount,
    MIN(service_date) AS min_service_date,
    MAX(service_date) AS max_service_date,
    '2025-12-31' AS as_of_date
FROM fact_claim;

/* name: overall */
-- Headline: open AR dollars and the share older than 120 days.
WITH open_ar AS (
    SELECT billed_amount AS balance, ar_days, claim_status
    FROM fact_claim
    WHERE claim_status IN ('pending', 'denied')
)
SELECT
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    SUM(CASE WHEN ar_days > 120 THEN 1 ELSE 0 END) AS claims_over_120,
    ROUND(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END), 0) AS balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_claims_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 365 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_365,
    ROUND(SUM(balance * ar_days) / SUM(balance), 0) AS dollar_weighted_age_days,
    ROUND(100.0 * SUM(balance) / (SELECT SUM(billed_amount) FROM fact_claim), 1) AS open_pct_of_all_billed
FROM open_ar;

/* name: by_bucket */
-- Aging buckets with a running (cumulative) share of open AR dollars.
WITH open_ar AS (
    SELECT
        billed_amount AS balance,
        claim_status,
        CASE
            WHEN ar_days <= 30 THEN 1
            WHEN ar_days <= 60 THEN 2
            WHEN ar_days <= 90 THEN 3
            WHEN ar_days <= 120 THEN 4
            WHEN ar_days <= 365 THEN 5
            ELSE 6
        END AS bucket_order
    FROM fact_claim
    WHERE claim_status IN ('pending', 'denied')
),
b AS (
    SELECT
        bucket_order,
        COUNT(*) AS open_claims,
        SUM(balance) AS balance,
        SUM(CASE WHEN claim_status = 'pending' THEN balance ELSE 0 END) AS pending_balance,
        SUM(CASE WHEN claim_status = 'denied' THEN balance ELSE 0 END) AS denied_balance
    FROM open_ar
    GROUP BY bucket_order
)
SELECT
    bucket_order,
    CASE bucket_order
        WHEN 1 THEN '0-30' WHEN 2 THEN '31-60' WHEN 3 THEN '61-90'
        WHEN 4 THEN '91-120' WHEN 5 THEN '121-365' ELSE 'over 365'
    END AS age_bucket,
    open_claims,
    ROUND(balance, 0) AS open_balance,
    ROUND(pending_balance, 0) AS pending_balance,
    ROUND(denied_balance, 0) AS denied_balance,
    ROUND(100.0 * balance / SUM(balance) OVER (), 1) AS pct_of_open_balance,
    ROUND(100.0 * SUM(balance) OVER (ORDER BY bucket_order) / SUM(balance) OVER (), 1) AS cumulative_pct
FROM b
ORDER BY bucket_order;

/* name: by_status */
-- Pending (waiting on the payer) vs denied (waiting on us: appeal, correct, or write off).
WITH open_ar AS (
    SELECT billed_amount AS balance, ar_days, claim_status
    FROM fact_claim
    WHERE claim_status IN ('pending', 'denied')
)
SELECT
    claim_status,
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    ROUND(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END), 0) AS balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END)
          / SUM(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END)) OVER (), 1) AS pct_of_all_over_120,
    ROUND(100.0 * SUM(balance) / SUM(SUM(balance)) OVER (), 1) AS pct_of_open_balance
FROM open_ar
GROUP BY claim_status
ORDER BY open_balance DESC;

/* name: by_claim_type */
WITH open_ar AS (
    SELECT billed_amount AS balance, ar_days, claim_type
    FROM fact_claim
    WHERE claim_status IN ('pending', 'denied')
)
SELECT
    claim_type,
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    ROUND(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END), 0) AS balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_120,
    ROUND(100.0 * SUM(balance) / SUM(SUM(balance)) OVER (), 1) AS pct_of_open_balance
FROM open_ar
GROUP BY claim_type
ORDER BY open_balance DESC;

/* name: by_payer */
-- Share of each payer's open AR older than 120 days, ranked; pending-only share shown separately.
WITH open_ar AS (
    SELECT y.payer_name, c.billed_amount AS balance, c.ar_days, c.claim_status
    FROM fact_claim c
    JOIN dim_payer y ON y.payer_id = c.payer_id
    WHERE c.claim_status IN ('pending', 'denied')
)
SELECT
    payer_name,
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    ROUND(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END), 0) AS balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_120,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'pending' AND ar_days > 120 THEN balance ELSE 0 END)
          / SUM(CASE WHEN claim_status = 'pending' THEN balance ELSE 0 END), 1) AS pending_pct_over_120,
    ROUND(100.0 * SUM(CASE WHEN claim_status = 'denied' AND ar_days > 120 THEN balance ELSE 0 END)
          / SUM(CASE WHEN claim_status = 'denied' THEN balance ELSE 0 END), 1) AS denied_pct_over_120,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END)
          / SUM(SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END)) OVER (), 1) AS pct_of_all_over_120,
    RANK() OVER (ORDER BY 1.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance) DESC) AS rank_pct_over_120
FROM open_ar
GROUP BY payer_name
ORDER BY pct_balance_over_120 DESC;

/* name: pending_stuck_by_payer */
-- Pending claims with no payer decision after 120 days: the follow-up queue. Rate = share of the
-- payer's pending claims (count) that are over 120 days, so it is not driven by a few large hospital bills.
SELECT
    y.payer_name,
    COUNT(*) AS pending_claims,
    SUM(CASE WHEN c.ar_days > 120 THEN 1 ELSE 0 END) AS pending_over_120,
    ROUND(100.0 * SUM(CASE WHEN c.ar_days > 120 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_pending_claims_over_120,
    ROUND(SUM(CASE WHEN c.ar_days > 120 THEN c.billed_amount ELSE 0 END), 0) AS pending_balance_over_120
FROM fact_claim c
JOIN dim_payer y ON y.payer_id = c.payer_id
WHERE c.claim_status = 'pending'
GROUP BY y.payer_name
ORDER BY pct_pending_claims_over_120 DESC;

/* name: by_clinic */
WITH open_ar AS (
    SELECT k.clinic_name, k.site_type, c.billed_amount AS balance, c.ar_days
    FROM fact_claim c
    JOIN dim_clinic k ON k.clinic_id = c.clinic_id
    WHERE c.claim_status IN ('pending', 'denied')
)
SELECT
    clinic_name,
    site_type,
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    ROUND(100.0 * SUM(CASE WHEN ar_days > 120 THEN balance ELSE 0 END) / SUM(balance), 1) AS pct_balance_over_120
FROM open_ar
GROUP BY clinic_name, site_type
ORDER BY open_balance DESC;

/* name: worklist */
-- A simple work-queue split of open AR by what someone has to do next.
WITH open_ar AS (
    SELECT
        billed_amount AS balance,
        CASE
            WHEN ar_days <= 120 THEN '1 current (0-120 days)'
            WHEN claim_status = 'pending' THEN '2 pending over 120 days: payer follow-up'
            WHEN ar_days <= 365 THEN '3 denied 121-365 days: appeal or correct now'
            ELSE '4 denied over 365 days: likely write-off review'
        END AS queue
    FROM fact_claim
    WHERE claim_status IN ('pending', 'denied')
)
SELECT
    queue,
    COUNT(*) AS open_claims,
    ROUND(SUM(balance), 0) AS open_balance,
    ROUND(100.0 * SUM(balance) / SUM(SUM(balance)) OVER (), 1) AS pct_of_open_balance
FROM open_ar
GROUP BY queue
ORDER BY queue;
