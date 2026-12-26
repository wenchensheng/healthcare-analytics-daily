/* name: data_check */
SELECT COUNT(*) AS visits,
       SUM(disposition = 'lwbs') AS lwbs_visits,
       SUM(disposition <> 'lwbs') AS seen_visits,
       SUM(disposition <> 'lwbs' AND (triage_ts IS NULL OR provider_ts IS NULL OR depart_ts IS NULL)) AS seen_missing_timestamp,
       SUM(disposition <> 'lwbs' AND (triage_ts < arrival_ts OR provider_ts < triage_ts OR depart_ts < provider_ts)) AS seen_out_of_order,
       SUM(disposition = 'lwbs' AND provider_ts IS NULL) AS lwbs_missing_provider_ts
FROM fact_ed_visit;

/* name: stage_means */
-- Seen visits only. The three stage means add up to mean total length of stay.
SELECT acuity,
       COUNT(*) AS seen_visits,
       ROUND(AVG(door_to_triage_minutes), 1) AS door_to_triage,
       ROUND(AVG(door_to_provider_minutes - door_to_triage_minutes), 1) AS triage_to_provider,
       ROUND(AVG(los_minutes - door_to_provider_minutes), 1) AS provider_to_departure,
       ROUND(AVG(los_minutes), 1) AS total_los,
       ROUND(100.0 * SUM(door_to_provider_minutes) / SUM(los_minutes), 1) AS pct_of_los_before_provider
FROM fact_ed_visit
WHERE disposition <> 'lwbs'
GROUP BY acuity
ORDER BY acuity;

/* name: stage_percentiles */
-- Nearest-rank median and 90th percentile for each stage.
WITH stages AS (
    SELECT acuity, '1_door_to_triage' AS stage, door_to_triage_minutes AS minutes
    FROM fact_ed_visit WHERE disposition <> 'lwbs'
    UNION ALL
    SELECT acuity, '2_triage_to_provider', door_to_provider_minutes - door_to_triage_minutes
    FROM fact_ed_visit WHERE disposition <> 'lwbs'
    UNION ALL
    SELECT acuity, '3_total_los', los_minutes
    FROM fact_ed_visit WHERE disposition <> 'lwbs'
),
ranked AS (
    SELECT acuity, stage, minutes,
           ROW_NUMBER() OVER (PARTITION BY acuity, stage ORDER BY minutes) AS rn,
           COUNT(*) OVER (PARTITION BY acuity, stage) AS n
    FROM stages
)
SELECT acuity, stage,
       MIN(CASE WHEN rn >= 0.5 * n THEN minutes END) AS median_minutes,
       MIN(CASE WHEN rn >= 0.9 * n THEN minutes END) AS p90_minutes
FROM ranked
GROUP BY acuity, stage
ORDER BY acuity, stage;

/* name: funnel */
-- All arrivals. 60 minutes is an illustrative service target, not a clinical standard.
SELECT acuity,
       COUNT(*) AS arrivals,
       SUM(disposition <> 'lwbs') AS seen,
       SUM(disposition <> 'lwbs' AND door_to_provider_minutes <= 60) AS seen_within_60,
       ROUND(100.0 * SUM(disposition = 'lwbs') / COUNT(*), 1) AS lwbs_pct,
       ROUND(100.0 * SUM(disposition <> 'lwbs' AND door_to_provider_minutes <= 60) / COUNT(*), 1) AS seen_within_60_pct
FROM fact_ed_visit
GROUP BY acuity
ORDER BY acuity;

/* name: by_arrival_block */
SELECT CASE
           WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) < 7 THEN '1_overnight_00_06'
           WHEN CAST(strftime('%H', arrival_ts) AS INTEGER) < 15 THEN '2_day_07_14'
           ELSE '3_evening_15_23'
       END AS arrival_block,
       CASE WHEN acuity <= 2 THEN '1_acuity_1_2' WHEN acuity = 3 THEN '2_acuity_3' ELSE '3_acuity_4_5' END AS acuity_group,
       COUNT(*) AS seen_visits,
       ROUND(AVG(door_to_provider_minutes), 1) AS mean_door_to_provider
FROM fact_ed_visit
WHERE disposition <> 'lwbs'
GROUP BY arrival_block, acuity_group
ORDER BY arrival_block, acuity_group;
