-- Day 022: Provider productivity: completed visits versus weekday session capacity
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Session capacity = fact_provider_session.slot_capacity for the provider's weekday, summed over every
--     weekday date in dim_date (2024-01-01 to 2025-12-31, 523 weekdays). This is the "template" capacity.
--   Master capacity = dim_provider.daily_slot_capacity on the same weekday dates, used as a cross-check.
--   Booked = every appointment on the provider's day (completed + no-show + cancelled).
--   Completed utilization = completed visits / session capacity (the productivity measure).
--   Booked fill = booked / session capacity. Unfilled = capacity - booked (can be negative on overbooked days).
--   No-show rate = no-shows / (completed + no-shows), the series' usual definition.
-- Every named block repeats the same provider-day CTE so it can run on its own.

/* name: data_check */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT
  (SELECT COUNT(*) FROM fact_provider_session) AS session_rows,
  (SELECT COUNT(DISTINCT provider_id) FROM fact_provider_session) AS providers_with_sessions,
  (SELECT COUNT(*) FROM dim_provider WHERE daily_slot_capacity > 0) AS providers_with_master_capacity,
  (SELECT COUNT(*) FROM (SELECT provider_id FROM fact_provider_session GROUP BY provider_id HAVING COUNT(DISTINCT weekday) <> 5)) AS providers_missing_a_weekday,
  (SELECT COUNT(DISTINCT slot_capacity) FROM fact_provider_session) AS distinct_session_capacities,
  (SELECT MIN(slot_capacity) FROM fact_provider_session) AS min_session_capacity,
  (SELECT MAX(slot_capacity) FROM fact_provider_session) AS max_session_capacity,
  (SELECT COUNT(*) FROM fact_provider_session s JOIN dim_provider p ON p.provider_id = s.provider_id
     WHERE s.slot_capacity <> p.daily_slot_capacity) AS session_rows_differing_from_master,
  (SELECT COUNT(*) FROM fact_provider_session s JOIN dim_provider p ON p.provider_id = s.provider_id
     WHERE s.clinic_id <> p.clinic_id) AS session_clinic_mismatch,
  (SELECT COUNT(*) FROM dim_date WHERE is_weekend = 0) AS weekdays_in_window,
  (SELECT COUNT(*) FROM fact_appointment) AS appointments,
  (SELECT COUNT(*) FROM fact_appointment a
     WHERE NOT EXISTS (SELECT 1 FROM fact_provider_session s WHERE s.provider_id = a.provider_id)) AS appts_provider_without_sessions,
  (SELECT COUNT(*) FROM fact_appointment a JOIN dim_date d ON d.date = a.visit_date WHERE d.is_weekend = 1) AS weekend_appointments,
  (SELECT COUNT(*) FROM fact_appointment a WHERE NOT EXISTS (SELECT 1 FROM dim_date d WHERE d.date = a.visit_date)) AS appts_outside_calendar,
  (SELECT COUNT(*) FROM fact_appointment a JOIN dim_provider p ON p.provider_id = a.provider_id
     WHERE a.clinic_id <> p.clinic_id) AS appts_clinic_differs_from_provider,
  (SELECT COUNT(*) FROM pday) AS provider_session_days,
  (SELECT SUM(CASE WHEN booked = 0 THEN 1 ELSE 0 END) FROM pday) AS session_days_with_no_bookings,
  (SELECT SUM(CASE WHEN booked > slot_capacity THEN 1 ELSE 0 END) FROM pday) AS session_days_overbooked;

/* name: overall */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT COUNT(DISTINCT provider_id) AS providers,
       COUNT(*) AS provider_session_days,
       SUM(slot_capacity) AS capacity_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       SUM(no_shows) AS no_shows,
       SUM(cancelled) AS cancelled,
       SUM(slot_capacity) - SUM(booked) AS unfilled_slots,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_pct,
       ROUND(100.0 * SUM(booked) / SUM(slot_capacity), 1) AS booked_fill_pct,
       ROUND(100.0 * SUM(no_shows) / SUM(slot_capacity), 1) AS no_show_pct_of_capacity,
       ROUND(100.0 * SUM(cancelled) / SUM(slot_capacity), 1) AS cancelled_pct_of_capacity,
       ROUND(100.0 * (SUM(slot_capacity) - SUM(booked)) / SUM(slot_capacity), 1) AS unfilled_pct_of_capacity,
       ROUND(100.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)), 1) AS no_show_rate_pct,
       ROUND(1.0 * SUM(completed) / COUNT(*), 2) AS completed_per_session_day,
       ROUND(1.0 * SUM(slot_capacity) / COUNT(*), 2) AS capacity_per_session_day
FROM pday;

/* name: by_clinic */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT p.clinic_id, c.clinic_name, c.geography,
       COUNT(DISTINCT p.provider_id) AS providers,
       SUM(slot_capacity) AS capacity_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       SUM(no_shows) AS no_shows,
       SUM(cancelled) AS cancelled,
       SUM(slot_capacity) - SUM(booked) AS unfilled_slots,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_pct,
       ROUND(100.0 * SUM(booked) / SUM(slot_capacity), 1) AS booked_fill_pct,
       ROUND(100.0 * SUM(no_shows) / SUM(slot_capacity), 1) AS no_show_pct_of_capacity,
       ROUND(100.0 * SUM(cancelled) / SUM(slot_capacity), 1) AS cancelled_pct_of_capacity,
       ROUND(100.0 * (SUM(slot_capacity) - SUM(booked)) / SUM(slot_capacity), 1) AS unfilled_pct_of_capacity,
       ROUND(100.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)), 1) AS no_show_rate_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(completed) / SUM(slot_capacity) DESC) AS util_rank
FROM pday p
JOIN dim_clinic c ON c.clinic_id = p.clinic_id
GROUP BY p.clinic_id, c.clinic_name, c.geography
ORDER BY p.clinic_id;

/* name: by_provider */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT p.provider_id, p.clinic_id, d.credential, d.specialty, d.daily_slot_capacity AS master_capacity_per_day,
       SUM(slot_capacity) AS capacity_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       SUM(no_shows) AS no_shows,
       SUM(cancelled) AS cancelled,
       SUM(slot_capacity) - SUM(booked) AS unfilled_slots,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_pct,
       ROUND(100.0 * SUM(booked) / SUM(slot_capacity), 1) AS booked_fill_pct,
       ROUND(100.0 * SUM(no_shows) / SUM(slot_capacity), 1) AS no_show_pct_of_capacity,
       ROUND(100.0 * SUM(cancelled) / SUM(slot_capacity), 1) AS cancelled_pct_of_capacity,
       ROUND(100.0 * (SUM(slot_capacity) - SUM(booked)) / SUM(slot_capacity), 1) AS unfilled_pct_of_capacity,
       ROUND(100.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)), 1) AS no_show_rate_pct,
       SUM(master_capacity) AS master_capacity_slots,
       ROUND(100.0 * SUM(completed) / SUM(master_capacity), 1) AS completed_util_vs_master_pct,
       RANK() OVER (ORDER BY 1.0 * SUM(completed) / SUM(slot_capacity) DESC) AS util_rank_template,
       RANK() OVER (ORDER BY 1.0 * SUM(completed) / SUM(master_capacity) DESC) AS util_rank_master
FROM pday p
JOIN dim_provider d ON d.provider_id = p.provider_id
GROUP BY p.provider_id, p.clinic_id, d.credential, d.specialty, d.daily_slot_capacity
ORDER BY p.provider_id;

/* name: template_vs_master */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT CASE WHEN master_capacity = 6 THEN 'MD family and internal medicine (master 6/day)'
            ELSE 'NP family medicine and pediatrics (master 5/day)' END AS provider_group,
       master_capacity AS master_capacity_per_day,
       COUNT(DISTINCT provider_id) AS providers,
       SUM(slot_capacity) AS template_capacity_slots,
       SUM(master_capacity) AS master_capacity_slots,
       SUM(slot_capacity) - SUM(master_capacity) AS template_minus_master_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_template_pct,
       ROUND(100.0 * SUM(completed) / SUM(master_capacity), 1) AS completed_util_master_pct,
       ROUND(100.0 * SUM(booked) / SUM(master_capacity), 1) AS booked_fill_master_pct,
       ROUND(1.0 * SUM(completed) / COUNT(*), 2) AS completed_per_session_day
FROM pday
GROUP BY master_capacity
ORDER BY master_capacity DESC;

/* name: by_weekday */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT weekday_num, weekday,
       COUNT(*) AS provider_session_days,
       SUM(slot_capacity) AS capacity_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       SUM(no_shows) AS no_shows,
       SUM(cancelled) AS cancelled,
       SUM(slot_capacity) - SUM(booked) AS unfilled_slots,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_pct,
       ROUND(100.0 * SUM(booked) / SUM(slot_capacity), 1) AS booked_fill_pct,
       ROUND(100.0 * SUM(no_shows) / SUM(slot_capacity), 1) AS no_show_pct_of_capacity,
       ROUND(100.0 * SUM(cancelled) / SUM(slot_capacity), 1) AS cancelled_pct_of_capacity,
       ROUND(100.0 * (SUM(slot_capacity) - SUM(booked)) / SUM(slot_capacity), 1) AS unfilled_pct_of_capacity,
       ROUND(100.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)), 1) AS no_show_rate_pct,
       ROUND(1.0 * SUM(completed) / COUNT(*), 2) AS completed_per_session_day
FROM pday
GROUP BY weekday_num, weekday
ORDER BY weekday_num;

/* name: by_month */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT year_month,
       COUNT(*) AS provider_session_days,
       SUM(slot_capacity) AS capacity_slots,
       SUM(booked) AS booked,
       SUM(completed) AS completed,
       SUM(no_shows) AS no_shows,
       SUM(cancelled) AS cancelled,
       SUM(slot_capacity) - SUM(booked) AS unfilled_slots,
       ROUND(100.0 * SUM(completed) / SUM(slot_capacity), 1) AS completed_util_pct,
       ROUND(100.0 * SUM(booked) / SUM(slot_capacity), 1) AS booked_fill_pct,
       ROUND(100.0 * SUM(no_shows) / SUM(slot_capacity), 1) AS no_show_pct_of_capacity,
       ROUND(100.0 * SUM(cancelled) / SUM(slot_capacity), 1) AS cancelled_pct_of_capacity,
       ROUND(100.0 * (SUM(slot_capacity) - SUM(booked)) / SUM(slot_capacity), 1) AS unfilled_pct_of_capacity,
       ROUND(100.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)), 1) AS no_show_rate_pct
FROM pday
GROUP BY year_month
ORDER BY year_month;

/* name: session_day_distribution */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
)
SELECT CASE WHEN completed >= 7 THEN '7+' ELSE CAST(completed AS TEXT) END AS completed_visits,
       COUNT(*) AS session_days,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_pct,
       SUM(CASE WHEN booked = 0 THEN 1 ELSE 0 END) AS days_with_no_bookings,
       ROUND(100.0 * SUM(COUNT(*)) OVER (ORDER BY MIN(completed)) / SUM(COUNT(*)) OVER (), 1) AS cumulative_pct
FROM pday
GROUP BY 1
ORDER BY MIN(completed);

/* name: c05_no_show_gap */
WITH session_day AS (
  SELECT s.provider_id, s.clinic_id, d.date AS visit_date, d.year_month, d.weekday, d.weekday_num,
         s.slot_capacity, p.daily_slot_capacity AS master_capacity
  FROM fact_provider_session s
  JOIN dim_date d ON d.weekday = s.weekday AND d.is_weekend = 0
  JOIN dim_provider p ON p.provider_id = s.provider_id
),
appt_day AS (
  SELECT provider_id, visit_date,
         COUNT(*) AS booked,
         SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
         SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
         SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
  FROM fact_appointment
  GROUP BY provider_id, visit_date
),
pday AS (
  SELECT sd.*,
         COALESCE(a.booked, 0) AS booked, COALESCE(a.completed, 0) AS completed,
         COALESCE(a.no_shows, 0) AS no_shows, COALESCE(a.cancelled, 0) AS cancelled
  FROM session_day sd
  LEFT JOIN appt_day a ON a.provider_id = sd.provider_id AND a.visit_date = sd.visit_date
),
grp AS (
  SELECT CASE WHEN clinic_id = 'C05' THEN 'C05 Brookfield' ELSE 'Peer clinics' END AS clinic_group,
         COUNT(DISTINCT provider_id) AS providers,
         SUM(slot_capacity) AS capacity_slots, SUM(completed) AS completed, SUM(no_shows) AS no_shows,
         1.0 * SUM(no_shows) / (SUM(completed) + SUM(no_shows)) AS ns_rate
  FROM pday
  GROUP BY 1
)
SELECT g.clinic_group, g.providers, g.capacity_slots, g.completed, g.no_shows,
       ROUND(100.0 * g.ns_rate, 1) AS no_show_rate_pct,
       ROUND(100.0 * g.completed / g.capacity_slots, 1) AS completed_util_pct,
       CASE WHEN g.clinic_group = 'C05 Brookfield'
            THEN CAST(ROUND((g.completed + g.no_shows) * (1 - peer.ns_rate)) AS INTEGER) END AS completed_at_peer_no_show_rate,
       CASE WHEN g.clinic_group = 'C05 Brookfield'
            THEN CAST(ROUND((g.completed + g.no_shows) * (1 - peer.ns_rate)) AS INTEGER) - g.completed END AS extra_completed_visits_2y,
       CASE WHEN g.clinic_group = 'C05 Brookfield'
            THEN ROUND(100.0 * ROUND((g.completed + g.no_shows) * (1 - peer.ns_rate)) / g.capacity_slots, 1) END AS completed_util_at_peer_rate_pct
FROM grp g
CROSS JOIN (SELECT ns_rate FROM grp WHERE clinic_group = 'Peer clinics') peer
ORDER BY g.clinic_group;
