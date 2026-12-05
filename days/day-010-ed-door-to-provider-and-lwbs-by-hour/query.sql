-- Day 010: ED door-to-provider time and left-without-being-seen (LWBS) rate by hour of arrival
-- Definitions:
--   Hour = hour of arrival_ts (0-23), local clock time as stored.
--   LWBS = disposition = 'lwbs'. LWBS rate = LWBS visits / all ED visits arriving that hour.
--   Seen visit = any visit that is not LWBS. Door-to-provider (minutes) is summarized for seen visits only,
--     because most LWBS visits never get a provider timestamp: the wait of the people who walked out
--     is not in that number.
--   Median and 90th percentile use window functions (SQLite has no PERCENTILE); p90 is nearest-rank.
--   Day parts: Overnight 00-05, Early 06-08, Morning 09-11, Afternoon 12-16, Evening 17-19, Late 20-23.
-- Data: shared/clinic.db (synthetic), fact_ed_visit. One fictional facility, 2024-01-01 to 2025-12-31.

/* name: cohort_check */
SELECT
    COUNT(*) AS ed_visits,
    MIN(date(arrival_ts)) AS first_arrival_date,
    MAX(date(arrival_ts)) AS last_arrival_date,
    COUNT(DISTINCT facility_id) AS facilities,
    SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
    ROUND(100.0 * SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) / COUNT(*), 1) AS lwbs_rate_pct,
    SUM(CASE WHEN disposition = 'lwbs' AND provider_ts IS NULL THEN 1 ELSE 0 END) AS lwbs_without_provider_ts,
    SUM(CASE WHEN disposition = 'lwbs' AND provider_ts IS NOT NULL THEN 1 ELSE 0 END) AS lwbs_with_provider_ts,
    SUM(CASE WHEN disposition <> 'lwbs' AND provider_ts IS NULL THEN 1 ELSE 0 END) AS seen_without_provider_ts,
    SUM(CASE WHEN disposition <> 'lwbs' THEN 1 ELSE 0 END) AS seen_visits,
    SUM(CASE WHEN provider_ts < triage_ts THEN 1 ELSE 0 END) AS provider_before_triage,
    SUM(CASE WHEN door_to_provider_minutes IS NOT NULL
              AND door_to_provider_minutes <> CAST(ROUND((julianday(provider_ts) - julianday(arrival_ts)) * 1440) AS INTEGER)
             THEN 1 ELSE 0 END) AS door_to_provider_mismatch
FROM fact_ed_visit;

/* name: hourly */
WITH v AS (
    SELECT CAST(strftime('%H', arrival_ts) AS INTEGER) AS hour,
           disposition, door_to_provider_minutes AS d2p
    FROM fact_ed_visit
),
seen AS (
    SELECT hour, d2p,
           ROW_NUMBER() OVER (PARTITION BY hour ORDER BY d2p) AS rn,
           COUNT(*) OVER (PARTITION BY hour) AS n
    FROM v WHERE disposition <> 'lwbs'
),
stats AS (
    SELECT hour,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN d2p END) AS median_d2p,
           MAX(CASE WHEN rn = CAST((n * 9 + 9) / 10 AS INTEGER) THEN d2p END) AS p90_d2p
    FROM seen GROUP BY hour
),
agg AS (
    SELECT hour,
           COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
           SUM(CASE WHEN disposition <> 'lwbs' THEN 1 ELSE 0 END) AS seen_visits,
           ROUND(AVG(CASE WHEN disposition <> 'lwbs' THEN d2p END), 1) AS mean_d2p,
           ROUND(100.0 * SUM(CASE WHEN disposition <> 'lwbs' AND d2p <= 60 THEN 1 ELSE 0 END)
                 / SUM(CASE WHEN disposition <> 'lwbs' THEN 1 ELSE 0 END), 1) AS pct_seen_within_60
    FROM v GROUP BY hour
)
SELECT a.hour, a.visits, a.lwbs_visits,
       ROUND(100.0 * a.lwbs_visits / a.visits, 1) AS lwbs_rate_pct,
       a.seen_visits, s.median_d2p AS median_door_to_provider, s.p90_d2p AS p90_door_to_provider,
       a.mean_d2p AS mean_door_to_provider, a.pct_seen_within_60
FROM agg AS a JOIN stats AS s USING (hour)
ORDER BY a.hour;

/* name: daypart */
WITH v AS (
    SELECT CASE
             WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) <= 5  THEN 1
             WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) <= 8  THEN 2
             WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) <= 11 THEN 3
             WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) <= 16 THEN 4
             WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) <= 19 THEN 5
             ELSE 6 END AS part_order,
           disposition, door_to_provider_minutes AS d2p
    FROM fact_ed_visit
),
seen AS (
    SELECT part_order, d2p,
           ROW_NUMBER() OVER (PARTITION BY part_order ORDER BY d2p) AS rn,
           COUNT(*) OVER (PARTITION BY part_order) AS n
    FROM v WHERE disposition <> 'lwbs'
),
stats AS (
    SELECT part_order,
           AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN d2p END) AS median_d2p
    FROM seen GROUP BY part_order
),
agg AS (
    SELECT part_order, COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
           ROUND(100.0 * SUM(CASE WHEN disposition <> 'lwbs' AND d2p <= 60 THEN 1 ELSE 0 END)
                 / SUM(CASE WHEN disposition <> 'lwbs' THEN 1 ELSE 0 END), 1) AS pct_seen_within_60
    FROM v GROUP BY part_order
),
base AS (
    SELECT 1.0 * SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) / COUNT(*) AS afternoon_rate
    FROM v WHERE part_order = 4
)
SELECT a.part_order,
       CASE a.part_order WHEN 1 THEN 'Overnight 00-05' WHEN 2 THEN 'Early 06-08' WHEN 3 THEN 'Morning 09-11'
            WHEN 4 THEN 'Afternoon 12-16' WHEN 5 THEN 'Evening 17-19' ELSE 'Late 20-23' END AS day_part,
       a.visits, a.lwbs_visits,
       ROUND(100.0 * a.lwbs_visits / a.visits, 1) AS lwbs_rate_pct,
       s.median_d2p AS median_door_to_provider, a.pct_seen_within_60,
       ROUND(a.lwbs_visits - a.visits * b.afternoon_rate, 1) AS lwbs_vs_afternoon_rate
FROM agg AS a JOIN stats AS s USING (part_order) CROSS JOIN base AS b
ORDER BY a.part_order;

/* name: acuity_mix */
-- Is the hourly pattern just a change in how sick the arrivals are? Acuity 1-5; waits and LWBS rise with the number.
SELECT acuity,
       COUNT(*) AS visits,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM fact_ed_visit), 1) AS pct_of_visits,
       SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
       ROUND(100.0 * SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) / COUNT(*), 1) AS lwbs_rate_pct,
       ROUND(AVG(CASE WHEN disposition <> 'lwbs' THEN door_to_provider_minutes END), 1) AS mean_door_to_provider_seen
FROM fact_ed_visit
GROUP BY acuity
ORDER BY acuity;

/* name: hourly_acuity_adjusted */
-- Expected LWBS per hour if each visit left at its acuity's overall LWBS rate (indirect standardization).
WITH rate AS (
    SELECT acuity, 1.0 * SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) / COUNT(*) AS acuity_rate
    FROM fact_ed_visit GROUP BY acuity
)
SELECT CAST(strftime('%H', e.arrival_ts) AS INTEGER) AS hour,
       COUNT(*) AS visits,
       SUM(CASE WHEN e.disposition = 'lwbs' THEN 1 ELSE 0 END) AS observed_lwbs,
       ROUND(SUM(r.acuity_rate), 1) AS expected_lwbs,
       ROUND(100.0 * SUM(r.acuity_rate) / COUNT(*), 1) AS expected_rate_pct,
       ROUND(SUM(CASE WHEN e.disposition = 'lwbs' THEN 1 ELSE 0 END) / SUM(r.acuity_rate), 2) AS oe_ratio
FROM fact_ed_visit AS e JOIN rate AS r ON r.acuity = e.acuity
GROUP BY hour
ORDER BY hour;

/* name: lwbs_vs_seen_timing */
-- When do LWBS patients leave, compared with how long seen patients wait for a provider?
WITH s AS (
    SELECT door_to_provider_minutes AS d2p,
           ROW_NUMBER() OVER (ORDER BY door_to_provider_minutes) AS rn, COUNT(*) OVER () AS n
    FROM fact_ed_visit WHERE disposition <> 'lwbs'
),
l AS (
    SELECT los_minutes AS m,
           ROW_NUMBER() OVER (ORDER BY los_minutes) AS rn, COUNT(*) OVER () AS n
    FROM fact_ed_visit WHERE disposition = 'lwbs'
)
SELECT
    (SELECT AVG(d2p) FROM s WHERE rn IN ((n + 1) / 2, (n + 2) / 2)) AS seen_median_door_to_provider,
    (SELECT AVG(m) FROM l WHERE rn IN ((n + 1) / 2, (n + 2) / 2)) AS lwbs_median_minutes_to_departure,
    (SELECT ROUND(AVG(door_to_triage_minutes), 1) FROM fact_ed_visit WHERE disposition = 'lwbs') AS lwbs_mean_door_to_triage,
    (SELECT ROUND(AVG(door_to_triage_minutes), 1) FROM fact_ed_visit WHERE disposition <> 'lwbs') AS seen_mean_door_to_triage,
    (SELECT ROUND(100.0 * SUM(CASE WHEN door_to_provider_minutes <= 60 THEN 1 ELSE 0 END) / COUNT(*), 1)
       FROM fact_ed_visit WHERE disposition <> 'lwbs') AS seen_pct_within_60,
    (SELECT ROUND(100.0 * SUM(CASE WHEN los_minutes <= 90 THEN 1 ELSE 0 END) / COUNT(*), 1)
       FROM fact_ed_visit WHERE disposition = 'lwbs') AS lwbs_pct_gone_within_90;
