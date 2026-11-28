-- Day 004: Clinic outlier: which site's no-show rate stays above the network, month after month
-- Definition: no-show rate = no-shows ÷ (completed + no-shows). Cancellations are excluded.
--   Network = all six outpatient clinics combined. Peers = the network minus the clinic being scored.
--   Monthly z-score = two-proportion z-test of a clinic's month against its peers in the same month:
--     z = (p_clinic - p_peers) / SQRT(p_pool * (1 - p_pool) * (1/n_clinic + 1/n_peers)),
--     where p_pool is the network rate for that month. |z| >= 2 is treated as a real signal.
--   Requires SQLite 3.35+ built with math functions (SQRT); Python 3.11+ ships with it.
-- Data: shared/clinic.db (synthetic), fact_appointment, dim_clinic, Jan 2024-Dec 2025.

/* name: clinic_month_check */
-- Data check: every clinic should have visits in every month, so the monthly scorecard has no holes.
WITH cm AS (
    SELECT clinic_id, substr(visit_date, 1, 7) AS year_month, COUNT(*) AS eligible_visits
    FROM fact_appointment
    WHERE status IN ('completed', 'no_show')
    GROUP BY 1, 2
)
SELECT
    COUNT(DISTINCT clinic_id) AS clinics,
    COUNT(DISTINCT year_month) AS months,
    COUNT(*) AS clinic_months,
    MIN(eligible_visits) AS min_visits_per_clinic_month,
    MAX(eligible_visits) AS max_visits_per_clinic_month,
    (SELECT COUNT(*) FROM fact_appointment WHERE clinic_id IS NULL) AS null_clinic_visits,
    (SELECT COUNT(*) FROM fact_appointment AS a
       LEFT JOIN dim_clinic AS c ON c.clinic_id = a.clinic_id
      WHERE c.clinic_id IS NULL) AS unmatched_clinic_visits
FROM cm;

/* name: overall */
SELECT
    COUNT(*) AS eligible_visits,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_rate_pct
FROM fact_appointment
WHERE status IN ('completed', 'no_show');

/* name: by_clinic */
-- Two-year rate per clinic, its gap to the network, and its rank (RANK over the aggregated rows).
WITH c AS (
    SELECT
        a.clinic_id,
        d.clinic_name,
        COUNT(*) AS eligible_visits,
        SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM fact_appointment AS a
    JOIN dim_clinic AS d ON d.clinic_id = a.clinic_id
    WHERE a.status IN ('completed', 'no_show')
    GROUP BY 1, 2
)
SELECT
    clinic_id,
    clinic_name,
    eligible_visits,
    no_shows,
    ROUND(100.0 * no_shows / eligible_visits, 1) AS no_show_rate_pct,
    ROUND(100.0 * no_shows / eligible_visits
          - 100.0 * SUM(no_shows) OVER () / SUM(eligible_visits) OVER (), 1) AS gap_vs_network_pp,
    ROUND(100.0 * (no_shows) / eligible_visits
          - 100.0 * (SUM(no_shows) OVER () - no_shows) / (SUM(eligible_visits) OVER () - eligible_visits), 1)
        AS gap_vs_peers_pp,
    RANK() OVER (ORDER BY 1.0 * no_shows / eligible_visits DESC) AS rate_rank
FROM c
ORDER BY rate_rank;

/* name: clinic_monthly */
-- One row per clinic and month: rate, network and peer rate for that month, gap, z-score, and rank.
WITH cm AS (
    SELECT
        clinic_id,
        substr(visit_date, 1, 7) AS year_month,
        COUNT(*) AS n,
        SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS ns
    FROM fact_appointment
    WHERE status IN ('completed', 'no_show')
    GROUP BY 1, 2
),
w AS (
    SELECT
        cm.*,
        SUM(n) OVER (PARTITION BY year_month) AS net_n,
        SUM(ns) OVER (PARTITION BY year_month) AS net_ns
    FROM cm
),
z AS (
    SELECT
        w.*,
        1.0 * ns / n AS p,
        1.0 * net_ns / net_n AS p_net,
        1.0 * (net_ns - ns) / (net_n - n) AS p_peer
    FROM w
)
SELECT
    clinic_id,
    year_month,
    n AS eligible_visits,
    ns AS no_shows,
    ROUND(100.0 * p, 1) AS no_show_rate_pct,
    ROUND(100.0 * p_net, 1) AS network_rate_pct,
    ROUND(100.0 * p_peer, 1) AS peer_rate_pct,
    ROUND(100.0 * (p - p_net), 1) AS gap_vs_network_pp,
    ROUND((p - p_peer) / SQRT(p_net * (1 - p_net) * (1.0 / n + 1.0 / (net_n - n))), 2) AS z_vs_peers,
    CASE WHEN p > p_net THEN 1 ELSE 0 END AS above_network,
    RANK() OVER (PARTITION BY year_month ORDER BY p DESC) AS rank_in_month,
    ROUND(100.0 * SUM(ns) OVER (PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)
          / SUM(n) OVER (PARTITION BY clinic_id ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1)
        AS ma3_rate_pct
FROM z
ORDER BY clinic_id, year_month;

/* name: clinic_scorecard */
-- Persistence: how many of the 24 months each clinic sat above the network, how often the gap was
-- statistically clear (z >= 2 or z <= -2), how often it ranked first, and its longest run above the
-- network (gaps-and-islands with ROW_NUMBER).
WITH cm AS (
    SELECT
        clinic_id,
        substr(visit_date, 1, 7) AS year_month,
        COUNT(*) AS n,
        SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS ns
    FROM fact_appointment
    WHERE status IN ('completed', 'no_show')
    GROUP BY 1, 2
),
w AS (
    SELECT
        cm.*,
        SUM(n) OVER (PARTITION BY year_month) AS net_n,
        SUM(ns) OVER (PARTITION BY year_month) AS net_ns
    FROM cm
),
m AS (
    SELECT
        clinic_id,
        year_month,
        1.0 * ns / n - 1.0 * net_ns / net_n AS gap,
        (1.0 * ns / n - 1.0 * (net_ns - ns) / (net_n - n))
            / SQRT((1.0 * net_ns / net_n) * (1 - 1.0 * net_ns / net_n) * (1.0 / n + 1.0 / (net_n - n))) AS z,
        RANK() OVER (PARTITION BY year_month ORDER BY 1.0 * ns / n DESC) AS rank_in_month,
        CASE WHEN 1.0 * ns / n > 1.0 * net_ns / net_n THEN 1 ELSE 0 END AS above
    FROM w
),
islands AS (
    SELECT
        clinic_id,
        above,
        ROW_NUMBER() OVER (PARTITION BY clinic_id ORDER BY year_month)
          - ROW_NUMBER() OVER (PARTITION BY clinic_id, above ORDER BY year_month) AS grp
    FROM m
),
streaks AS (
    SELECT clinic_id, MAX(run_len) AS longest_run_above
    FROM (
        SELECT clinic_id, grp, COUNT(*) AS run_len
        FROM islands
        WHERE above = 1
        GROUP BY 1, 2
    )
    GROUP BY 1
)
SELECT
    m.clinic_id,
    d.clinic_name,
    COUNT(*) AS months,
    SUM(m.above) AS months_above_network,
    SUM(CASE WHEN m.z >= 2 THEN 1 ELSE 0 END) AS months_z_ge_2,
    SUM(CASE WHEN m.z <= -2 THEN 1 ELSE 0 END) AS months_z_le_neg2,
    SUM(CASE WHEN m.rank_in_month = 1 THEN 1 ELSE 0 END) AS months_ranked_first,
    COALESCE(s.longest_run_above, 0) AS longest_run_above,
    ROUND(100.0 * MIN(m.gap), 1) AS min_gap_pp,
    ROUND(100.0 * MAX(m.gap), 1) AS max_gap_pp,
    ROUND(MIN(m.z), 2) AS min_z,
    ROUND(AVG(m.z), 2) AS mean_z,
    ROUND(MAX(m.z), 2) AS max_z
FROM m
JOIN dim_clinic AS d ON d.clinic_id = m.clinic_id
LEFT JOIN streaks AS s ON s.clinic_id = m.clinic_id
GROUP BY m.clinic_id, d.clinic_name, s.longest_run_above
ORDER BY months_above_network DESC, mean_z DESC;

/* name: clinic_by_year */
-- Is the outlier improving? Rate and gap to peers by clinic and year.
WITH cy AS (
    SELECT
        clinic_id,
        substr(visit_date, 1, 4) AS year,
        COUNT(*) AS n,
        SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS ns
    FROM fact_appointment
    WHERE status IN ('completed', 'no_show')
    GROUP BY 1, 2
)
SELECT
    clinic_id,
    year,
    n AS eligible_visits,
    ns AS no_shows,
    ROUND(100.0 * ns / n, 1) AS no_show_rate_pct,
    ROUND(100.0 * (SUM(ns) OVER (PARTITION BY year) - ns) / (SUM(n) OVER (PARTITION BY year) - n), 1) AS peer_rate_pct,
    ROUND(100.0 * ns / n
          - 100.0 * (SUM(ns) OVER (PARTITION BY year) - ns) / (SUM(n) OVER (PARTITION BY year) - n), 1) AS gap_vs_peers_pp
FROM cy
ORDER BY clinic_id, year;

/* name: clinic_observed_vs_expected */
-- Is the outlier explained by its visit mix? Expected no-shows score each visit at the network rate for
-- its lead-time band (Day 003 bands), modality, and visit type (indirect standardization).
WITH eligible AS (
    SELECT
        clinic_id,
        modality,
        visit_type,
        CASE WHEN status = 'no_show' THEN 1 ELSE 0 END AS is_no_show,
        CASE
            WHEN lead_days <= 3 THEN '1: 0-3 days'
            WHEN lead_days <= 7 THEN '2: 4-7 days'
            WHEN lead_days <= 14 THEN '3: 8-14 days'
            WHEN lead_days <= 28 THEN '4: 15-28 days'
            ELSE '5: 29+ days'
        END AS lead_band
    FROM fact_appointment
    WHERE status IN ('completed', 'no_show')
),
scored AS (
    SELECT
        e.*,
        AVG(is_no_show) OVER (PARTITION BY lead_band, modality, visit_type) AS cell_rate
    FROM eligible AS e
)
SELECT
    s.clinic_id,
    d.clinic_name,
    COUNT(*) AS eligible_visits,
    SUM(s.is_no_show) AS observed_no_shows,
    ROUND(SUM(s.cell_rate), 1) AS expected_no_shows,
    ROUND(100.0 * SUM(s.is_no_show) / COUNT(*), 1) AS observed_rate_pct,
    ROUND(100.0 * SUM(s.cell_rate) / COUNT(*), 1) AS expected_rate_pct,
    ROUND(SUM(s.is_no_show) / SUM(s.cell_rate), 2) AS observed_to_expected
FROM scored AS s
JOIN dim_clinic AS d ON d.clinic_id = s.clinic_id
GROUP BY 1, 2
ORDER BY observed_to_expected DESC;
