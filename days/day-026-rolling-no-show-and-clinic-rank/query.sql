-- Day 026: Window-function drill - 3-month running no-show average and monthly clinic rank
-- Definition: no-show rate = no-shows / (completed + no-shows). Cancellations excluded.
--   3-month weighted running average = SUM(no_shows) / SUM(eligible_visits) over ROWS BETWEEN 2 PRECEDING AND CURRENT ROW.
--   3-month unweighted running average = AVG(monthly no-show rate) over the same 3-month frame.
--   Rank 1 = highest (worst) no-show rate in that month; Rank 6 = lowest (best).
-- Data: shared/clinic.db (synthetic Amber Ridge Health appointments, Jan 2024-Dec 2025)

/* name: clinic_monthly_rolling */
WITH monthly AS (
    SELECT
        substr(a.visit_date, 1, 7) AS year_month,
        a.clinic_id,
        c.clinic_name,
        c.geography,
        SUM(CASE WHEN a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment a
    JOIN dim_clinic c ON c.clinic_id = a.clinic_id
    GROUP BY 1, 2, 3, 4
),
network_m AS (
    SELECT
        year_month,
        SUM(eligible_visits) AS net_eligible,
        SUM(no_shows) AS net_no_shows
    FROM monthly
    GROUP BY 1
),
network_roll AS (
    SELECT
        year_month,
        ROUND(100.0 * net_no_shows / net_eligible, 2) AS network_pct,
        ROUND(
            100.0 * SUM(net_no_shows) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)
            / SUM(net_eligible) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW),
            2
        ) AS network_roll3_pct
    FROM network_m
),
rates AS (
    SELECT
        m.year_month,
        m.clinic_id,
        m.clinic_name,
        m.geography,
        m.eligible_visits,
        m.no_shows,
        100.0 * m.no_shows / m.eligible_visits AS raw_pct,
        COUNT(*) OVER (
            PARTITION BY m.clinic_id ORDER BY m.year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS window_months,
        100.0 * SUM(m.no_shows) OVER (
            PARTITION BY m.clinic_id ORDER BY m.year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) / SUM(m.eligible_visits) OVER (
            PARTITION BY m.clinic_id ORDER BY m.year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_w_raw,
        AVG(100.0 * m.no_shows / m.eligible_visits) OVER (
            PARTITION BY m.clinic_id ORDER BY m.year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_u_raw
    FROM monthly m
),
ranked AS (
    SELECT
        r.*,
        RANK() OVER (PARTITION BY r.year_month ORDER BY r.raw_pct DESC) AS rank_monthly,
        RANK() OVER (PARTITION BY r.year_month ORDER BY r.roll3_w_raw DESC) AS rank_roll3,
        LAG(r.raw_pct) OVER (PARTITION BY r.clinic_id ORDER BY r.year_month) AS prev_raw_pct
    FROM rates r
),
with_lags AS (
    SELECT
        k.*,
        LAG(k.rank_monthly) OVER (PARTITION BY k.clinic_id ORDER BY k.year_month) AS prev_rank_monthly,
        LAG(k.rank_roll3) OVER (PARTITION BY k.clinic_id ORDER BY k.year_month) AS prev_rank_roll3
    FROM ranked k
)
SELECT
    w.year_month,
    w.clinic_id,
    w.clinic_name,
    w.geography,
    w.eligible_visits,
    w.no_shows,
    ROUND(w.raw_pct, 2) AS no_show_pct,
    w.window_months,
    ROUND(w.roll3_w_raw, 2) AS roll3_weighted_pct,
    ROUND(w.roll3_u_raw, 2) AS roll3_unweighted_pct,
    ROUND(w.roll3_w_raw - w.roll3_u_raw, 2) AS roll3_method_diff_pp,
    ROUND(w.raw_pct - w.prev_raw_pct, 2) AS mom_delta_pp,
    w.rank_monthly,
    w.rank_roll3,
    w.prev_rank_monthly,
    w.prev_rank_roll3,
    CASE WHEN w.prev_rank_monthly IS NOT NULL AND w.rank_monthly <> w.prev_rank_monthly THEN 1 ELSE 0 END AS monthly_rank_changed,
    CASE WHEN w.prev_rank_roll3 IS NOT NULL AND w.rank_roll3 <> w.prev_rank_roll3 THEN 1 ELSE 0 END AS roll3_rank_changed,
    n.network_pct,
    n.network_roll3_pct,
    ROUND(w.roll3_w_raw - n.network_roll3_pct, 2) AS vs_network_roll3_pp
FROM with_lags w
JOIN network_roll n ON n.year_month = w.year_month
ORDER BY w.clinic_id, w.year_month;

/* name: clinic_summary */
WITH monthly AS (
    SELECT
        substr(a.visit_date, 1, 7) AS year_month,
        substr(a.visit_date, 1, 4) AS yr,
        a.clinic_id,
        c.clinic_name,
        c.geography,
        SUM(CASE WHEN a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment a
    JOIN dim_clinic c ON c.clinic_id = a.clinic_id
    GROUP BY 1, 2, 3, 4, 5
),
rates AS (
    SELECT
        *,
        100.0 * no_shows / eligible_visits AS raw_pct,
        100.0 * SUM(no_shows) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) / SUM(eligible_visits) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_w_raw
    FROM monthly
),
ranked AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY year_month ORDER BY raw_pct DESC) AS rank_monthly,
        RANK() OVER (PARTITION BY year_month ORDER BY roll3_w_raw DESC) AS rank_roll3
    FROM rates
),
with_lags AS (
    SELECT
        *,
        LAG(rank_monthly) OVER (PARTITION BY clinic_id ORDER BY year_month) AS prev_rank_monthly,
        LAG(rank_roll3) OVER (PARTITION BY clinic_id ORDER BY year_month) AS prev_rank_roll3,
        AVG(raw_pct) OVER (PARTITION BY clinic_id) AS mean_raw_pct,
        AVG(roll3_w_raw) OVER (PARTITION BY clinic_id) AS mean_roll3_pct
    FROM ranked
),
agg AS (
    SELECT
        clinic_id,
        clinic_name,
        geography,
        COUNT(*) AS months,
        SUM(eligible_visits) AS eligible_visits,
        SUM(no_shows) AS no_shows,
        ROUND(100.0 * SUM(no_shows) / SUM(eligible_visits), 2) AS overall_no_show_pct,
        ROUND(100.0 * SUM(CASE WHEN yr = '2024' THEN no_shows ELSE 0 END) / SUM(CASE WHEN yr = '2024' THEN eligible_visits ELSE 0 END), 2) AS pct_2024,
        ROUND(100.0 * SUM(CASE WHEN yr = '2025' THEN no_shows ELSE 0 END) / SUM(CASE WHEN yr = '2025' THEN eligible_visits ELSE 0 END), 2) AS pct_2025,
        ROUND(MIN(raw_pct), 2) AS monthly_min_pct,
        ROUND(MAX(raw_pct), 2) AS monthly_max_pct,
        SQRT(SUM((raw_pct - mean_raw_pct) * (raw_pct - mean_raw_pct)) / (COUNT(*) - 1)) AS monthly_sd_raw,
        ROUND(MIN(roll3_w_raw), 2) AS roll3_min_pct,
        ROUND(MAX(roll3_w_raw), 2) AS roll3_max_pct,
        SQRT(SUM((roll3_w_raw - mean_roll3_pct) * (roll3_w_raw - mean_roll3_pct)) / (COUNT(*) - 1)) AS roll3_sd_raw,
        SUM(CASE WHEN rank_monthly = 1 THEN 1 ELSE 0 END) AS months_rank_1_monthly,
        SUM(CASE WHEN rank_roll3 = 1 THEN 1 ELSE 0 END) AS months_rank_1_roll3,
        SUM(CASE WHEN rank_monthly = 2 THEN 1 ELSE 0 END) AS months_rank_2_monthly,
        SUM(CASE WHEN rank_monthly = 6 THEN 1 ELSE 0 END) AS months_rank_6_monthly,
        ROUND(AVG(1.0 * rank_monthly), 2) AS avg_rank_monthly,
        ROUND(AVG(1.0 * rank_roll3), 2) AS avg_rank_roll3,
        SUM(CASE WHEN prev_rank_monthly IS NOT NULL AND rank_monthly <> prev_rank_monthly THEN 1 ELSE 0 END) AS rank_changes_monthly,
        SUM(CASE WHEN prev_rank_roll3 IS NOT NULL AND rank_roll3 <> prev_rank_roll3 THEN 1 ELSE 0 END) AS rank_changes_roll3
    FROM with_lags
    GROUP BY clinic_id, clinic_name, geography
)
SELECT
    clinic_id,
    clinic_name,
    geography,
    months,
    eligible_visits,
    no_shows,
    overall_no_show_pct,
    pct_2024,
    pct_2025,
    ROUND(pct_2025 - pct_2024, 2) AS yoy_delta_pp,
    monthly_min_pct,
    monthly_max_pct,
    ROUND(monthly_sd_raw, 2) AS monthly_sd_pp,
    roll3_min_pct,
    roll3_max_pct,
    ROUND(roll3_sd_raw, 2) AS roll3_sd_pp,
    ROUND(100.0 * (monthly_sd_raw - roll3_sd_raw) / monthly_sd_raw, 1) AS sd_reduction_pct,
    months_rank_1_monthly,
    months_rank_1_roll3,
    months_rank_2_monthly,
    months_rank_6_monthly,
    avg_rank_monthly,
    avg_rank_roll3,
    rank_changes_monthly,
    rank_changes_roll3
FROM agg
ORDER BY overall_no_show_pct DESC, clinic_id;

/* name: monthly_spread */
WITH monthly AS (
    SELECT
        substr(a.visit_date, 1, 7) AS year_month,
        a.clinic_id,
        SUM(CASE WHEN a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment a
    GROUP BY 1, 2
),
rates AS (
    SELECT
        *,
        100.0 * no_shows / eligible_visits AS raw_pct,
        100.0 * SUM(no_shows) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) / SUM(eligible_visits) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_w_raw
    FROM monthly
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY year_month ORDER BY raw_pct DESC, clinic_id) AS rn_m,
        ROW_NUMBER() OVER (PARTITION BY year_month ORDER BY roll3_w_raw DESC, clinic_id) AS rn_r3
    FROM rates
),
net_m AS (
    SELECT
        year_month,
        SUM(eligible_visits) AS network_eligible,
        SUM(no_shows) AS network_no_shows
    FROM monthly
    GROUP BY 1
),
net_roll AS (
    SELECT
        year_month,
        network_eligible,
        network_no_shows,
        ROUND(100.0 * network_no_shows / network_eligible, 2) AS network_pct,
        ROUND(
            100.0 * SUM(network_no_shows) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)
            / SUM(network_eligible) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW),
            2
        ) AS network_roll3_pct
    FROM net_m
),
piv AS (
    SELECT
        year_month,
        MAX(CASE WHEN rn_m = 1 THEN clinic_id END) AS rank1_clinic,
        ROUND(MAX(CASE WHEN rn_m = 1 THEN raw_pct END), 2) AS rank1_pct,
        MAX(CASE WHEN rn_m = 2 THEN clinic_id END) AS rank2_clinic,
        ROUND(MAX(CASE WHEN rn_m = 2 THEN raw_pct END), 2) AS rank2_pct,
        MAX(CASE WHEN rn_m = 6 THEN clinic_id END) AS rank6_clinic,
        ROUND(MAX(CASE WHEN rn_m = 6 THEN raw_pct END), 2) AS rank6_pct,
        ROUND(MAX(CASE WHEN rn_m = 1 THEN raw_pct END) - MAX(CASE WHEN rn_m = 2 THEN raw_pct END), 2) AS gap_1_to_2_pp,
        ROUND(MAX(CASE WHEN rn_m = 2 THEN raw_pct END) - MAX(CASE WHEN rn_m = 6 THEN raw_pct END), 2) AS spread_2_to_6_pp,
        MAX(CASE WHEN rn_r3 = 1 THEN clinic_id END) AS roll3_rank1_clinic,
        ROUND(MAX(CASE WHEN rn_r3 = 1 THEN roll3_w_raw END), 2) AS roll3_rank1_pct,
        MAX(CASE WHEN rn_r3 = 2 THEN clinic_id END) AS roll3_rank2_clinic,
        ROUND(MAX(CASE WHEN rn_r3 = 2 THEN roll3_w_raw END), 2) AS roll3_rank2_pct,
        MAX(CASE WHEN rn_r3 = 6 THEN clinic_id END) AS roll3_rank6_clinic,
        ROUND(MAX(CASE WHEN rn_r3 = 6 THEN roll3_w_raw END), 2) AS roll3_rank6_pct,
        ROUND(MAX(CASE WHEN rn_r3 = 1 THEN roll3_w_raw END) - MAX(CASE WHEN rn_r3 = 2 THEN roll3_w_raw END), 2) AS roll3_gap_1_to_2_pp,
        ROUND(MAX(CASE WHEN rn_r3 = 2 THEN roll3_w_raw END) - MAX(CASE WHEN rn_r3 = 6 THEN roll3_w_raw END), 2) AS roll3_spread_2_to_6_pp
    FROM ranked
    GROUP BY year_month
)
SELECT
    n.year_month,
    n.network_eligible,
    n.network_no_shows,
    n.network_pct,
    n.network_roll3_pct,
    p.rank1_clinic,
    p.rank1_pct,
    p.rank2_clinic,
    p.rank2_pct,
    p.rank6_clinic,
    p.rank6_pct,
    p.gap_1_to_2_pp,
    p.spread_2_to_6_pp,
    p.roll3_rank1_clinic,
    p.roll3_rank1_pct,
    p.roll3_rank2_clinic,
    p.roll3_rank2_pct,
    p.roll3_rank6_clinic,
    p.roll3_rank6_pct,
    p.roll3_gap_1_to_2_pp,
    p.roll3_spread_2_to_6_pp
FROM net_roll n
JOIN piv p ON p.year_month = n.year_month
ORDER BY n.year_month;

/* name: rank_frequency */
WITH monthly AS (
    SELECT
        substr(a.visit_date, 1, 7) AS year_month,
        a.clinic_id,
        c.clinic_name,
        SUM(CASE WHEN a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment a
    JOIN dim_clinic c ON c.clinic_id = a.clinic_id
    GROUP BY 1, 2, 3
),
rates AS (
    SELECT
        *,
        100.0 * no_shows / eligible_visits AS raw_pct,
        100.0 * SUM(no_shows) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) / SUM(eligible_visits) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_w_raw
    FROM monthly
),
ranked AS (
    SELECT
        clinic_id,
        clinic_name,
        RANK() OVER (PARTITION BY year_month ORDER BY raw_pct DESC) AS rank_monthly,
        RANK() OVER (PARTITION BY year_month ORDER BY roll3_w_raw DESC) AS rank_roll3
    FROM rates
),
ranks(rank_pos) AS (
    VALUES (1), (2), (3), (4), (5), (6)
),
clinics AS (
    SELECT DISTINCT clinic_id, clinic_name FROM monthly
)
SELECT
    c.clinic_id,
    c.clinic_name,
    r.rank_pos,
    SUM(CASE WHEN k.rank_monthly = r.rank_pos THEN 1 ELSE 0 END) AS months_monthly_rank,
    SUM(CASE WHEN k.rank_roll3 = r.rank_pos THEN 1 ELSE 0 END) AS months_roll3_rank
FROM clinics c
CROSS JOIN ranks r
LEFT JOIN ranked k ON k.clinic_id = c.clinic_id
GROUP BY c.clinic_id, c.clinic_name, r.rank_pos
ORDER BY c.clinic_id, r.rank_pos;

/* name: smoothing_comparison */
WITH monthly AS (
    SELECT
        substr(a.visit_date, 1, 7) AS year_month,
        a.clinic_id,
        SUM(CASE WHEN a.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment a
    GROUP BY 1, 2
),
rates AS (
    SELECT
        *,
        100.0 * no_shows / eligible_visits AS raw_pct,
        100.0 * SUM(no_shows) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) / SUM(eligible_visits) OVER (
            PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) AS roll3_w_raw
    FROM monthly
),
ranked AS (
    SELECT
        *,
        RANK() OVER (PARTITION BY year_month ORDER BY raw_pct DESC) AS rank_monthly,
        RANK() OVER (PARTITION BY year_month ORDER BY roll3_w_raw DESC) AS rank_roll3,
        ROW_NUMBER() OVER (PARTITION BY year_month ORDER BY raw_pct DESC, clinic_id) AS rn_m,
        ROW_NUMBER() OVER (PARTITION BY year_month ORDER BY roll3_w_raw DESC, clinic_id) AS rn_r3
    FROM rates
),
with_lags AS (
    SELECT
        *,
        LAG(rank_monthly) OVER (PARTITION BY clinic_id ORDER BY year_month) AS prev_rank_monthly,
        LAG(rank_roll3) OVER (PARTITION BY clinic_id ORDER BY year_month) AS prev_rank_roll3,
        AVG(raw_pct) OVER (PARTITION BY clinic_id) AS mean_raw_pct,
        AVG(roll3_w_raw) OVER (PARTITION BY clinic_id) AS mean_roll3_pct
    FROM ranked
),
clinic_sds AS (
    SELECT
        clinic_id,
        SQRT(SUM((raw_pct - mean_raw_pct) * (raw_pct - mean_raw_pct)) / (COUNT(*) - 1)) AS sd_m,
        SQRT(SUM((roll3_w_raw - mean_roll3_pct) * (roll3_w_raw - mean_roll3_pct)) / (COUNT(*) - 1)) AS sd_r3
    FROM with_lags
    GROUP BY clinic_id
),
month_gaps AS (
    SELECT
        year_month,
        MAX(CASE WHEN rn_m = 1 THEN raw_pct END) - MAX(CASE WHEN rn_m = 2 THEN raw_pct END) AS gap12_m,
        MAX(CASE WHEN rn_m = 2 THEN raw_pct END) - MAX(CASE WHEN rn_m = 6 THEN raw_pct END) AS spr26_m,
        MAX(CASE WHEN rn_r3 = 1 THEN roll3_w_raw END) - MAX(CASE WHEN rn_r3 = 2 THEN roll3_w_raw END) AS gap12_r3,
        MAX(CASE WHEN rn_r3 = 2 THEN roll3_w_raw END) - MAX(CASE WHEN rn_r3 = 6 THEN roll3_w_raw END) AS spr26_r3
    FROM ranked
    GROUP BY year_month
)
SELECT
    'Monthly raw' AS metric_view,
    (SELECT SUM(CASE WHEN clinic_id = 'C05' AND rank_monthly = 1 THEN 1 ELSE 0 END) FROM with_lags) AS c05_months_rank_1,
    (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_monthly IS NOT NULL AND rank_monthly <> prev_rank_monthly THEN 1 ELSE 0 END) FROM with_lags) AS peer_rank_changes,
    (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_monthly IS NOT NULL THEN 1 ELSE 0 END) FROM with_lags) AS peer_transitions,
    ROUND(100.0 * (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_monthly IS NOT NULL AND rank_monthly <> prev_rank_monthly THEN 1 ELSE 0 END) FROM with_lags)
          / (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_monthly IS NOT NULL THEN 1 ELSE 0 END) FROM with_lags), 1) AS peer_rank_change_pct,
    ROUND((SELECT AVG(gap12_m) FROM month_gaps), 2) AS avg_gap_1_to_2_pp,
    ROUND((SELECT MIN(gap12_m) FROM month_gaps), 2) AS min_gap_1_to_2_pp,
    ROUND((SELECT AVG(spr26_m) FROM month_gaps), 2) AS avg_spread_2_to_6_pp,
    ROUND((SELECT AVG(sd_m) FROM clinic_sds), 2) AS avg_clinic_sd_pp
UNION ALL
SELECT
    '3-month weighted rolling' AS metric_view,
    (SELECT SUM(CASE WHEN clinic_id = 'C05' AND rank_roll3 = 1 THEN 1 ELSE 0 END) FROM with_lags) AS c05_months_rank_1,
    (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_roll3 IS NOT NULL AND rank_roll3 <> prev_rank_roll3 THEN 1 ELSE 0 END) FROM with_lags) AS peer_rank_changes,
    (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_roll3 IS NOT NULL THEN 1 ELSE 0 END) FROM with_lags) AS peer_transitions,
    ROUND(100.0 * (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_roll3 IS NOT NULL AND rank_roll3 <> prev_rank_roll3 THEN 1 ELSE 0 END) FROM with_lags)
          / (SELECT SUM(CASE WHEN clinic_id <> 'C05' AND prev_rank_roll3 IS NOT NULL THEN 1 ELSE 0 END) FROM with_lags), 1) AS peer_rank_change_pct,
    ROUND((SELECT AVG(gap12_r3) FROM month_gaps), 2) AS avg_gap_1_to_2_pp,
    ROUND((SELECT MIN(gap12_r3) FROM month_gaps), 2) AS min_gap_1_to_2_pp,
    ROUND((SELECT AVG(spr26_r3) FROM month_gaps), 2) AS avg_spread_2_to_6_pp,
    ROUND((SELECT AVG(sd_r3) FROM clinic_sds), 2) AS avg_clinic_sd_pp;
