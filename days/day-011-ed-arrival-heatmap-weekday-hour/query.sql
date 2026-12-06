-- Day 011: ED arrival heatmap (weekday x hour) and a staffing implication for the peak cells
-- Definitions:
--   Cell = one weekday x arrival-hour slot (7 x 24 = 168 cells, one per hour of the week).
--   Weekday is Monday-first (Mon = 0 ... Sun = 6), from strftime('%w', arrival_ts). Hour = hour of arrival_ts.
--   Arrivals per hour = visits in the cell / number of calendar days with that weekday in the date range.
--     A recursive calendar counts the days, so a weekday that occurs 105 times is not compared on raw counts
--     with one that occurs 104 times, and a day with zero arrivals still counts in the denominator.
--   Staffing assumption (illustrative, stated, not a benchmark): one ED provider sustains about 1.0 new
--     patient per hour, and a provider should be kept below 80% utilization because queues grow quickly above it.
--     So a cell with 0.80 or more arrivals per hour is a PEAK cell: one provider would be at 80% or more.
--     Providers needed in a cell = smallest k with arrivals / k < 0.80 x capacity. Integer arithmetic is used
--     for these comparisons so a cell at exactly 0.800 is classified the same way every run.
--   LWBS = disposition = 'lwbs'. Door-to-provider is summarized for seen (non-LWBS) visits only (as in Day 010).
-- Data: shared/clinic.db (synthetic), fact_ed_visit. One fictional facility, 2024-01-01 to 2025-12-31.

/* name: cohort_check */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
daily AS (
    SELECT cal.d, COUNT(e.ed_visit_id) AS arrivals
    FROM cal LEFT JOIN fact_ed_visit AS e ON date(e.arrival_ts) = cal.d
    GROUP BY cal.d
)
SELECT
    (SELECT COUNT(*) FROM fact_ed_visit) AS ed_visits,
    MIN(d) AS first_date,
    MAX(d) AS last_date,
    COUNT(*) AS calendar_days,
    SUM(CASE WHEN arrivals > 0 THEN 1 ELSE 0 END) AS days_with_arrivals,
    SUM(CASE WHEN arrivals = 0 THEN 1 ELSE 0 END) AS zero_arrival_days,
    ROUND(AVG(arrivals), 2) AS mean_arrivals_per_day,
    MIN(arrivals) AS min_arrivals_day,
    MAX(arrivals) AS max_arrivals_day,
    ROUND(1.0 * SUM(arrivals) / (COUNT(*) * 24), 3) AS mean_arrivals_per_hour,
    (SELECT COUNT(*) FROM fact_ed_visit WHERE arrival_ts IS NULL) AS null_arrival_ts
FROM daily;

/* name: weekday */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num, COUNT(*) AS calendar_days
    FROM cal GROUP BY 1
),
v AS (
    SELECT (CAST(strftime('%w', arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           disposition, door_to_provider_minutes AS d2p
    FROM fact_ed_visit
),
seen AS (
    SELECT weekday_num, d2p,
           ROW_NUMBER() OVER (PARTITION BY weekday_num ORDER BY d2p) AS rn,
           COUNT(*) OVER (PARTITION BY weekday_num) AS n
    FROM v WHERE disposition <> 'lwbs'
),
med AS (
    SELECT weekday_num, AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN d2p END) AS median_d2p
    FROM seen GROUP BY weekday_num
),
agg AS (
    SELECT weekday_num, COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits
    FROM v GROUP BY weekday_num
)
SELECT n.weekday_num, n.weekday, wd.calendar_days, a.visits,
       ROUND(1.0 * a.visits / wd.calendar_days, 2) AS arrivals_per_day,
       ROUND((1.0 * a.visits / wd.calendar_days)
             / ((SELECT COUNT(*) FROM fact_ed_visit) * 1.0 / (SELECT COUNT(*) FROM cal)), 2) AS index_vs_average_day,
       a.lwbs_visits,
       ROUND(100.0 * a.lwbs_visits / a.visits, 1) AS lwbs_rate_pct,
       m.median_d2p AS median_door_to_provider
FROM names AS n
JOIN wd USING (weekday_num)
JOIN agg AS a USING (weekday_num)
JOIN med AS m USING (weekday_num)
ORDER BY n.weekday_num;

/* name: heatmap */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
hrs(hour) AS (
    SELECT 0 UNION ALL SELECT hour + 1 FROM hrs WHERE hour < 23
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num,
           COUNT(*) AS calendar_days,
           SUM(CASE WHEN strftime('%Y', d) = '2024' THEN 1 ELSE 0 END) AS days_2024,
           SUM(CASE WHEN strftime('%Y', d) = '2025' THEN 1 ELSE 0 END) AS days_2025
    FROM cal GROUP BY 1
),
v AS (
    SELECT (CAST(strftime('%w', arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           CAST(strftime('%H', arrival_ts) AS INTEGER) AS hour,
           strftime('%Y', arrival_ts) AS yr,
           disposition
    FROM fact_ed_visit
),
agg AS (
    SELECT weekday_num, hour, COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
           SUM(CASE WHEN yr = '2024' THEN 1 ELSE 0 END) AS visits_2024,
           SUM(CASE WHEN yr = '2025' THEN 1 ELSE 0 END) AS visits_2025
    FROM v GROUP BY weekday_num, hour
),
cell AS (
    SELECT n.weekday_num, n.weekday, h.hour, wd.calendar_days,
           COALESCE(a.visits, 0) AS visits, COALESCE(a.lwbs_visits, 0) AS lwbs_visits,
           COALESCE(a.visits_2024, 0) AS visits_2024, wd.days_2024,
           COALESCE(a.visits_2025, 0) AS visits_2025, wd.days_2025
    FROM names AS n
    JOIN wd USING (weekday_num)
    CROSS JOIN hrs AS h
    LEFT JOIN agg AS a ON a.weekday_num = n.weekday_num AND a.hour = h.hour
)
SELECT weekday_num, weekday, hour, calendar_days, visits,
       ROUND(1.0 * visits / calendar_days, 3) AS arrivals_per_hour,
       lwbs_visits,
       ROUND(100.0 * lwbs_visits / NULLIF(visits, 0), 1) AS lwbs_rate_pct,
       CASE WHEN visits * 10 >= 8 * calendar_days THEN 1 ELSE 0 END AS is_peak,
       RANK() OVER (ORDER BY 1.0 * visits / calendar_days DESC) AS volume_rank,
       visits_2024, days_2024, ROUND(1.0 * visits_2024 / days_2024, 3) AS arrivals_per_hour_2024,
       visits_2025, days_2025, ROUND(1.0 * visits_2025 / days_2025, 3) AS arrivals_per_hour_2025
FROM cell
ORDER BY weekday_num, hour;

/* name: peak_cells */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num, COUNT(*) AS calendar_days
    FROM cal GROUP BY 1
),
v AS (
    SELECT (CAST(strftime('%w', arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           CAST(strftime('%H', arrival_ts) AS INTEGER) AS hour,
           disposition, door_to_provider_minutes AS d2p
    FROM fact_ed_visit
),
agg AS (
    SELECT v.weekday_num, v.hour, wd.calendar_days, COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits
    FROM v JOIN wd USING (weekday_num)
    GROUP BY v.weekday_num, v.hour
    HAVING COUNT(*) * 10 >= 8 * wd.calendar_days
),
seen AS (
    SELECT v.weekday_num, v.hour, v.d2p,
           ROW_NUMBER() OVER (PARTITION BY v.weekday_num, v.hour ORDER BY v.d2p) AS rn,
           COUNT(*) OVER (PARTITION BY v.weekday_num, v.hour) AS n
    FROM v JOIN agg USING (weekday_num, hour)
    WHERE v.disposition <> 'lwbs'
),
med AS (
    SELECT weekday_num, hour, AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN d2p END) AS median_d2p
    FROM seen GROUP BY weekday_num, hour
)
SELECT ROW_NUMBER() OVER (ORDER BY 1.0 * a.visits / a.calendar_days DESC, a.weekday_num, a.hour) AS peak_rank,
       n.weekday, a.hour, a.calendar_days, a.visits,
       ROUND(1.0 * a.visits / a.calendar_days, 3) AS arrivals_per_hour,
       ROUND((1.0 * a.visits / a.calendar_days)
             / ((SELECT COUNT(*) FROM fact_ed_visit) * 1.0 / ((SELECT COUNT(*) FROM cal) * 24)), 2) AS times_average_hour,
       ROUND(100.0 * a.visits / a.calendar_days / 1.0, 0) AS one_provider_utilization_pct,
       a.lwbs_visits,
       ROUND(100.0 * a.lwbs_visits / a.visits, 1) AS lwbs_rate_pct,
       m.median_d2p AS median_door_to_provider
FROM agg AS a
JOIN names AS n USING (weekday_num)
JOIN med AS m USING (weekday_num, hour)
ORDER BY peak_rank;

/* name: intensity_band */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num, COUNT(*) AS calendar_days
    FROM cal GROUP BY 1
),
v AS (
    SELECT (CAST(strftime('%w', arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           CAST(strftime('%H', arrival_ts) AS INTEGER) AS hour,
           disposition, door_to_provider_minutes AS d2p
    FROM fact_ed_visit
),
cellrate AS (
    SELECT v.weekday_num, v.hour, COUNT(*) AS visits, wd.calendar_days,
           CASE WHEN COUNT(*) * 100 < 25 * wd.calendar_days THEN 1
                WHEN COUNT(*) * 100 < 50 * wd.calendar_days THEN 2
                WHEN COUNT(*) * 100 < 80 * wd.calendar_days THEN 3
                ELSE 4 END AS band_order
    FROM v JOIN wd USING (weekday_num)
    GROUP BY v.weekday_num, v.hour
),
vb AS (
    SELECT c.band_order, v.disposition, v.d2p
    FROM v JOIN cellrate AS c USING (weekday_num, hour)
),
seen AS (
    SELECT band_order, d2p,
           ROW_NUMBER() OVER (PARTITION BY band_order ORDER BY d2p) AS rn,
           COUNT(*) OVER (PARTITION BY band_order) AS n
    FROM vb WHERE disposition <> 'lwbs'
),
med AS (
    SELECT band_order, AVG(CASE WHEN rn IN ((n + 1) / 2, (n + 2) / 2) THEN d2p END) AS median_d2p
    FROM seen GROUP BY band_order
),
cells AS (
    SELECT band_order, COUNT(*) AS cells, SUM(1.0 * visits / calendar_days) AS weekly_arrivals
    FROM cellrate GROUP BY band_order
),
agg AS (
    SELECT band_order, COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits,
           ROUND(100.0 * SUM(CASE WHEN disposition <> 'lwbs' AND d2p <= 60 THEN 1 ELSE 0 END)
                 / SUM(CASE WHEN disposition <> 'lwbs' THEN 1 ELSE 0 END), 1) AS pct_seen_within_60
    FROM vb GROUP BY band_order
)
SELECT a.band_order,
       CASE a.band_order WHEN 1 THEN 'Quiet (<0.25/h)' WHEN 2 THEN 'Low (0.25-0.49/h)'
                         WHEN 3 THEN 'Busy (0.50-0.79/h)' ELSE 'Peak (0.80+/h)' END AS intensity_band,
       c.cells AS hours_per_week,
       ROUND(100.0 * c.cells / 168, 1) AS pct_of_week,
       a.visits,
       ROUND(100.0 * a.visits / SUM(a.visits) OVER (), 1) AS pct_of_arrivals,
       ROUND(c.weekly_arrivals / c.cells, 2) AS mean_arrivals_per_hour,
       a.lwbs_visits,
       ROUND(100.0 * a.lwbs_visits / a.visits, 1) AS lwbs_rate_pct,
       m.median_d2p AS median_door_to_provider,
       a.pct_seen_within_60
FROM agg AS a JOIN cells AS c USING (band_order) JOIN med AS m USING (band_order)
ORDER BY a.band_order;

/* name: capacity_scenarios */
-- Sensitivity of the staffing call to the capacity assumption. The 80% utilization target is held fixed.
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num, COUNT(*) AS calendar_days
    FROM cal GROUP BY 1
),
cellrate AS (
    SELECT (CAST(strftime('%w', e.arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           CAST(strftime('%H', e.arrival_ts) AS INTEGER) AS hour,
           COUNT(*) AS visits
    FROM fact_ed_visit AS e GROUP BY 1, 2
),
cr AS (
    SELECT c.*, wd.calendar_days FROM cellrate AS c JOIN wd USING (weekday_num)
),
cap(scenario_order, capacity_per_provider_hour, cap100) AS (
    VALUES (1, 0.75, 75), (2, 1.00, 100), (3, 1.25, 125), (4, 1.50, 150)
),
need AS (
    -- providers = floor(rate / (0.8 x capacity)) + 1, done in integers:
    -- rate / (0.8 x cap100/100) = visits x 10000 / (80 x cap100 x days)
    SELECT cap.scenario_order, cap.capacity_per_provider_hour, cr.visits, cr.calendar_days,
           (cr.visits * 10000) / (80 * cap.cap100 * cr.calendar_days) + 1 AS providers_needed
    FROM cap CROSS JOIN cr
)
SELECT scenario_order, capacity_per_provider_hour,
       ROUND(0.8 * capacity_per_provider_hour, 2) AS second_provider_threshold_per_hour,
       SUM(CASE WHEN providers_needed >= 2 THEN 1 ELSE 0 END) AS cells_needing_second_provider,
       ROUND(100.0 * SUM(CASE WHEN providers_needed >= 2 THEN visits ELSE 0 END) / SUM(visits), 1) AS pct_of_arrivals_in_those_cells,
       SUM(providers_needed) - 168 AS added_provider_hours_per_week,
       MAX(providers_needed) AS max_providers_needed
FROM need
GROUP BY scenario_order, capacity_per_provider_hour
ORDER BY scenario_order;

/* name: schedule_options */
-- Base case: one provider 24/7 (168 provider-hours a week). Each option adds a second provider for the
-- listed arrival hours ([start, end), local clock). "Peak cells covered" counts the cells with 0.80+ arrivals/h.
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
hrs(hour) AS (
    SELECT 0 UNION ALL SELECT hour + 1 FROM hrs WHERE hour < 23
),
wd AS (
    SELECT (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 AS weekday_num, COUNT(*) AS calendar_days
    FROM cal GROUP BY 1
),
counts AS (
    SELECT (CAST(strftime('%w', arrival_ts) AS INTEGER) + 6) % 7 AS weekday_num,
           CAST(strftime('%H', arrival_ts) AS INTEGER) AS hour,
           COUNT(*) AS visits,
           SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs_visits
    FROM fact_ed_visit GROUP BY 1, 2
),
cell AS (
    SELECT wd.weekday_num, h.hour, wd.calendar_days,
           COALESCE(c.visits, 0) AS visits, COALESCE(c.lwbs_visits, 0) AS lwbs_visits,
           1.0 * COALESCE(c.visits, 0) / wd.calendar_days AS rate,
           CASE WHEN COALESCE(c.visits, 0) * 10 >= 8 * wd.calendar_days THEN 1 ELSE 0 END AS is_peak
    FROM wd CROSS JOIN hrs AS h
    LEFT JOIN counts AS c ON c.weekday_num = wd.weekday_num AND c.hour = h.hour
),
windows(option_order, option_name, wd_from, wd_to, start_hour, end_hour) AS (
    VALUES
        (2, 'Mon 09-20 + Tue-Fri 17-20', 0, 0, 9, 20),
        (2, 'Mon 09-20 + Tue-Fri 17-20', 1, 4, 17, 20),
        (3, 'Every day 16-20', 0, 6, 16, 20),
        (4, 'Every day 09-21', 0, 6, 9, 21)
),
covered AS (
    SELECT 1 AS option_order, 'Peak hours only (reference)' AS option_name, weekday_num, hour
    FROM cell WHERE is_peak = 1
    UNION
    SELECT w.option_order, w.option_name, c.weekday_num, c.hour
    FROM windows AS w JOIN cell AS c
      ON c.weekday_num BETWEEN w.wd_from AND w.wd_to AND c.hour >= w.start_hour AND c.hour < w.end_hour
)
SELECT cv.option_order, cv.option_name,
       COUNT(*) AS added_provider_hours_per_week,
       SUM(c.is_peak) AS peak_cells_covered,
       (SELECT SUM(is_peak) FROM cell) AS peak_cells_total,
       ROUND(100.0 * SUM(c.rate) / (SELECT SUM(rate) FROM cell), 1) AS pct_of_weekly_arrivals_covered,
       ROUND(SUM(c.rate) / COUNT(*), 2) AS arrivals_per_added_provider_hour,
       ROUND(100.0 * SUM(c.lwbs_visits) / SUM(c.visits), 1) AS lwbs_rate_in_covered_hours_pct
FROM covered AS cv JOIN cell AS c USING (weekday_num, hour)
GROUP BY cv.option_order, cv.option_name
ORDER BY cv.option_order;
