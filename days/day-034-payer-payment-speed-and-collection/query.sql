/* name: data_check */
SELECT COUNT(*) AS claims,
       SUM(claim_status = 'paid') AS paid,
       SUM(claim_status = 'denied') AS denied,
       SUM(claim_status = 'pending') AS pending,
       SUM(claim_status = 'paid' AND days_to_payment IS NULL) AS paid_missing_days,
       SUM(claim_status <> 'paid' AND paid_amount > 0) AS unpaid_with_money,
       SUM(paid_amount > billed_amount) AS overpaid,
       SUM(p.payer_id IS NULL) AS unmatched_payer,
       ROUND(SUM(billed_amount), 2) AS billed,
       ROUND(SUM(paid_amount), 2) AS collected
FROM fact_claim f
LEFT JOIN dim_payer p ON p.payer_id = f.payer_id;

/* name: by_claim_type */
SELECT claim_type,
       COUNT(*) AS claims,
       SUM(claim_status = 'paid') AS paid_claims,
       ROUND(AVG(CASE WHEN claim_status = 'paid' THEN days_to_payment END), 1) AS mean_days_to_pay,
       ROUND(100.0 * SUM(claim_status = 'paid' AND days_to_payment > 45) / SUM(claim_status = 'paid'), 1) AS paid_over_45_pct,
       ROUND(100.0 * SUM(CASE WHEN claim_status = 'paid' THEN paid_amount END)
                   / SUM(CASE WHEN claim_status = 'paid' THEN billed_amount END), 1) AS paid_claim_yield_pct,
       ROUND(100.0 * SUM(paid_amount) / SUM(billed_amount), 1) AS net_collection_pct
FROM fact_claim
GROUP BY claim_type
ORDER BY claim_type;

/* name: by_payer */
-- Net collection ratio here = paid dollars / billed dollars on every claim (no allowed amount is available).
-- It splits into: billed share on paid claims x yield on those paid claims.
SELECT p.payer_name AS payer,
       p.payer_type,
       COUNT(*) AS claims,
       SUM(f.claim_status = 'paid') AS paid_claims,
       ROUND(AVG(CASE WHEN f.claim_status = 'paid' THEN f.days_to_payment END), 1) AS mean_days_to_pay,
       ROUND(100.0 * SUM(f.claim_status = 'paid' AND f.days_to_payment > 45) / SUM(f.claim_status = 'paid'), 1) AS paid_over_45_pct,
       ROUND(100.0 * SUM(CASE WHEN f.claim_status = 'paid' THEN f.billed_amount END) / SUM(f.billed_amount), 1) AS billed_on_paid_pct,
       ROUND(100.0 * SUM(CASE WHEN f.claim_status = 'paid' THEN f.paid_amount END)
                   / SUM(CASE WHEN f.claim_status = 'paid' THEN f.billed_amount END), 1) AS paid_claim_yield_pct,
       ROUND(100.0 * SUM(f.paid_amount) / SUM(f.billed_amount), 1) AS net_collection_pct,
       ROUND(SUM(f.billed_amount), 0) AS billed,
       ROUND(SUM(f.paid_amount), 0) AS collected,
       ROUND(SUM(CASE WHEN f.claim_status = 'paid' THEN f.billed_amount - f.paid_amount END), 0) AS paid_claim_shortfall,
       ROUND(SUM(CASE WHEN f.claim_status = 'denied' THEN f.billed_amount END), 0) AS denied_billed,
       ROUND(SUM(CASE WHEN f.claim_status = 'pending' THEN f.billed_amount END), 0) AS pending_billed
FROM fact_claim f
JOIN dim_payer p ON p.payer_id = f.payer_id
GROUP BY p.payer_name, p.payer_type
ORDER BY net_collection_pct DESC;

/* name: by_payer_and_type */
SELECT p.payer_name AS payer,
       f.claim_type,
       COUNT(*) AS claims,
       SUM(f.claim_status = 'paid') AS paid_claims,
       ROUND(AVG(CASE WHEN f.claim_status = 'paid' THEN f.days_to_payment END), 1) AS mean_days_to_pay,
       ROUND(100.0 * SUM(CASE WHEN f.claim_status = 'paid' THEN f.paid_amount END)
                   / SUM(CASE WHEN f.claim_status = 'paid' THEN f.billed_amount END), 1) AS paid_claim_yield_pct,
       ROUND(100.0 * SUM(f.paid_amount) / SUM(f.billed_amount), 1) AS net_collection_pct
FROM fact_claim f
JOIN dim_payer p ON p.payer_id = f.payer_id
GROUP BY p.payer_name, f.claim_type
ORDER BY f.claim_type, net_collection_pct DESC;
