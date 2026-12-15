-- Day 018: New-to-established: time from first completed visit to the third visit
-- (Generic synthetic tables invented for this series, not Epic's schema.)
-- Definitions:
--   Visit = a day on which the patient had at least one completed appointment at a primary-care clinic
--     (two completed appointments on the same day count as one visit; the first by appointment_id
--     supplies the clinic, visit type and modality).
--   New patient = first completed visit between 2024-07-01 and 2024-12-31, with no appointment of any
--     status (completed, no-show or cancelled) before it. 2024-01-01 to 2024-06-30 is the six-month
--     look-back that proves the patient is new; ending intake on 2024-12-31 gives every new patient a
--     full 365-day follow-up window inside the data, which ends 2025-12-31.
--   LEAD(visit_date, 1) and LEAD(visit_date, 2) give each patient's second and third visit dates;
--   LAG(visit_date) gives the gap between consecutive visits.
--   Established = third visit within 365 days of the first visit.
--   Window no-show rate = no-shows / (completed + no-shows) among appointments after the first visit and
--     inside the 365-day window (the series' usual no-show definition; cancellations excluded).
-- Every named block below repeats the same cohort CTE so it can run on its own.

/* name: cohort_check */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
)
SELECT
  (SELECT COUNT(*) FROM fact_appointment) AS appointments,
  (SELECT COUNT(*) FROM fact_appointment a LEFT JOIN dim_clinic d ON d.clinic_id = a.clinic_id
     WHERE d.clinic_id IS NULL OR d.site_type <> 'primary_care') AS non_primary_care_appts,
  (SELECT COUNT(*) FROM (SELECT appointment_id FROM fact_appointment GROUP BY appointment_id HAVING COUNT(*) > 1)) AS duplicate_appointment_ids,
  (SELECT COUNT(*) FROM fact_appointment a WHERE NOT EXISTS (SELECT 1 FROM dim_patient p WHERE p.patient_id = a.patient_id)) AS orphan_patient_ids,
  (SELECT COUNT(*) FROM fact_appointment WHERE visit_date < booked_date) AS visit_before_booking,
  (SELECT COUNT(*) FROM fact_appointment WHERE visit_date NOT BETWEEN '2024-01-01' AND '2025-12-31') AS out_of_window,
  (SELECT COUNT(*) FROM pc_appt WHERE status = 'completed') AS completed_appointments,
  (SELECT COUNT(*) FROM visit_day) AS completed_visit_days,
  (SELECT COUNT(DISTINCT patient_id) FROM visit_day) AS patients_with_completed_visit,
  (SELECT COUNT(*) FROM seq WHERE visit_no = 1 AND visit_date < '2024-07-01') AS first_visit_in_lookback,
  (SELECT COUNT(*) FROM seq WHERE visit_no = 1 AND visit_date BETWEEN '2024-07-01' AND '2024-12-31') AS first_completed_in_intake,
  (SELECT COUNT(*) FROM seq s JOIN first_seen f ON f.patient_id = s.patient_id
     WHERE s.visit_no = 1 AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
       AND f.first_any_appt < '2024-07-01') AS excluded_earlier_missed_appt,
  (SELECT COUNT(*) FROM cohort) AS new_patients,
  (SELECT COUNT(*) FROM cohort WHERE visit_type = 'new_patient') AS cohort_booked_as_new_patient_type,
  (SELECT MAX(window_end) FROM cohort) AS last_window_end;

/* name: overall */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
ranked AS (
  SELECT days_to_third,
         ROW_NUMBER() OVER (ORDER BY days_to_third) AS rn,
         COUNT(*) OVER () AS cnt
  FROM cls WHERE established = 1
)
SELECT
  COUNT(*) AS new_patients,
  SUM(reached_second) AS reached_second,
  ROUND(100.0 * SUM(reached_second) / COUNT(*), 1) AS reached_second_pct,
  SUM(established) AS established,
  ROUND(100.0 * SUM(established) / COUNT(*), 1) AS established_pct,
  SUM(CASE WHEN stage = 'two_visits_only' THEN 1 ELSE 0 END) AS two_visits_only,
  SUM(CASE WHEN stage = 'one_visit_only' THEN 1 ELSE 0 END) AS one_visit_only,
  COUNT(*) - SUM(established) AS not_established,
  ROUND(100.0 * SUM(CASE WHEN stage = 'two_visits_only' THEN 1 ELSE 0 END) / (COUNT(*) - SUM(established)), 1) AS two_visits_share_of_not_established_pct,
  SUM(CASE WHEN established = 0 AND third_date IS NOT NULL THEN 1 ELSE 0 END) AS third_after_12m,
  SUM(CASE WHEN third_date IS NULL THEN 1 ELSE 0 END) AS no_third_by_end_2025,
  (SELECT AVG(v) AS med FROM (
      SELECT days_to_second AS v,
             ROW_NUMBER() OVER (ORDER BY days_to_second) AS rn,
             COUNT(*) OVER () AS cnt
      FROM cls WHERE reached_second = 1
    ) WHERE rn IN ((cnt + 1) / 2, (cnt + 2) / 2) ) AS median_days_to_second,
  (SELECT AVG(v) AS med FROM (
      SELECT days_to_third AS v,
             ROW_NUMBER() OVER (ORDER BY days_to_third) AS rn,
             COUNT(*) OVER () AS cnt
      FROM cls WHERE established = 1
    ) WHERE rn IN ((cnt + 1) / 2, (cnt + 2) / 2) ) AS median_days_to_third,
  (SELECT days_to_third FROM ranked WHERE rn = (cnt + 3) / 4) AS p25_days_to_third,
  (SELECT days_to_third FROM ranked WHERE rn = (3 * cnt + 3) / 4) AS p75_days_to_third,
  (SELECT AVG(v) AS med FROM (
      SELECT days_second_to_third AS v,
             ROW_NUMBER() OVER (ORDER BY days_second_to_third) AS rn,
             COUNT(*) OVER () AS cnt
      FROM cls WHERE established = 1
    ) WHERE rn IN ((cnt + 1) / 2, (cnt + 2) / 2) ) AS median_days_second_to_third_established,
  ROUND(100.0 * SUM(win_no_shows) / (SUM(win_completed) + SUM(win_no_shows)), 1) AS window_no_show_rate_pct,
  SUM(CASE WHEN established = 0 AND win_no_shows + win_cancelled > 0 THEN 1 ELSE 0 END) AS not_established_with_missed_appt,
  ROUND(100.0 * SUM(CASE WHEN established = 0 AND win_no_shows + win_cancelled > 0 THEN 1 ELSE 0 END)
        / (COUNT(*) - SUM(established)), 1) AS not_established_with_missed_appt_pct
FROM cls;

/* name: milestone_curve */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
marks(days) AS (VALUES (30), (60), (90), (120), (180), (270), (365)),
milestones(milestone, milestone_order) AS (VALUES ('second_visit', 1), ('third_visit', 2))
SELECT m.milestone, m.milestone_order, k.days,
       SUM(CASE WHEN (m.milestone = 'second_visit' AND c.days_to_second <= k.days)
                  OR (m.milestone = 'third_visit' AND c.days_to_third <= k.days) THEN 1 ELSE 0 END) AS patients_reached,
       COUNT(*) AS new_patients,
       ROUND(100.0 * SUM(CASE WHEN (m.milestone = 'second_visit' AND c.days_to_second <= k.days)
                  OR (m.milestone = 'third_visit' AND c.days_to_third <= k.days) THEN 1 ELSE 0 END) / COUNT(*), 1) AS cumulative_pct
FROM milestones m
CROSS JOIN marks k
CROSS JOIN cls c
GROUP BY m.milestone, m.milestone_order, k.days
ORDER BY m.milestone_order, k.days;

/* name: visit_gaps */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
gaps AS (
  -- LAG gap from the previous visit, for each visit inside the new patient's 365-day window.
  SELECT s.visit_no,
         CAST(julianday(s.visit_date) - julianday(s.prev_visit_date) AS INTEGER) AS gap_days
  FROM seq s
  JOIN cls c ON c.patient_id = s.patient_id
  WHERE s.visit_no BETWEEN 2 AND 5 AND s.visit_date <= c.window_end
),
r AS (
  SELECT visit_no, gap_days,
         ROW_NUMBER() OVER (PARTITION BY visit_no ORDER BY gap_days) AS rn,
         COUNT(*) OVER (PARTITION BY visit_no) AS cnt
  FROM gaps
)
SELECT visit_no - 1 || '->' || visit_no AS transition,
       visit_no,
       MAX(cnt) AS transitions,
       AVG(CASE WHEN rn IN ((cnt + 1) / 2, (cnt + 2) / 2) THEN gap_days END) AS median_gap_days,
       ROUND(AVG(gap_days), 1) AS mean_gap_days,
       ROUND(100.0 * SUM(CASE WHEN gap_days <= 30 THEN 1 ELSE 0 END) / MAX(cnt), 1) AS within_30_days_pct
FROM r
GROUP BY visit_no
ORDER BY visit_no;

/* name: by_second_visit_timing */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
b AS (
  SELECT c.*,
         CASE WHEN days_to_second <= 30 THEN 1 WHEN days_to_second <= 60 THEN 2
              WHEN days_to_second <= 90 THEN 3 WHEN days_to_second <= 180 THEN 4
              WHEN days_to_second <= 365 THEN 5 ELSE 6 END AS bucket_order
  FROM cls c
),
r AS (
  SELECT bucket_order, days_second_to_third,
         ROW_NUMBER() OVER (PARTITION BY bucket_order ORDER BY days_second_to_third) AS rn,
         COUNT(*) OVER (PARTITION BY bucket_order) AS cnt
  FROM b WHERE established = 1
),
med AS (
  SELECT bucket_order, AVG(days_second_to_third) AS median_days_second_to_third
  FROM r WHERE rn IN ((cnt + 1) / 2, (cnt + 2) / 2) GROUP BY bucket_order
)
SELECT b.bucket_order,
       CASE b.bucket_order WHEN 1 THEN '1-30 days' WHEN 2 THEN '31-60 days' WHEN 3 THEN '61-90 days'
            WHEN 4 THEN '91-180 days' WHEN 5 THEN '181-365 days' ELSE 'no 2nd visit in 12 months' END AS second_visit_timing,
       COUNT(*) AS new_patients,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS share_of_new_patients_pct,
       SUM(b.established) AS established,
       ROUND(100.0 * SUM(b.established) / COUNT(*), 1) AS established_pct,
       m.median_days_second_to_third
FROM b
LEFT JOIN med m ON m.bucket_order = b.bucket_order
GROUP BY b.bucket_order
ORDER BY b.bucket_order;

/* name: by_clinic */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
r2 AS (
  SELECT clinic_id, days_to_second,
         ROW_NUMBER() OVER (PARTITION BY clinic_id ORDER BY days_to_second) AS rn,
         COUNT(*) OVER (PARTITION BY clinic_id) AS cnt
  FROM cls WHERE reached_second = 1
),
r3 AS (
  SELECT clinic_id, days_to_third,
         ROW_NUMBER() OVER (PARTITION BY clinic_id ORDER BY days_to_third) AS rn,
         COUNT(*) OVER (PARTITION BY clinic_id) AS cnt
  FROM cls WHERE established = 1
),
g AS (
  SELECT clinic_id,
         COUNT(*) AS new_patients,
         SUM(reached_second) AS reached_second,
         SUM(established) AS established,
         SUM(CASE WHEN stage = 'two_visits_only' THEN 1 ELSE 0 END) AS two_visits_only,
         SUM(CASE WHEN stage = 'one_visit_only' THEN 1 ELSE 0 END) AS one_visit_only,
         SUM(CASE WHEN days_to_second <= 60 THEN 1 ELSE 0 END) AS second_within_60,
         SUM(win_no_shows) AS win_no_shows,
         SUM(win_completed) AS win_completed
  FROM cls GROUP BY clinic_id
)
SELECT g.clinic_id, d.clinic_name, d.geography,
       g.new_patients, g.reached_second, g.established,
       ROUND(100.0 * g.reached_second / g.new_patients, 1) AS reached_second_pct,
       ROUND(100.0 * g.established / g.new_patients, 1) AS established_pct,
       ROUND(100.0 * g.two_visits_only / g.new_patients, 1) AS two_visits_only_pct,
       ROUND(100.0 * g.one_visit_only / g.new_patients, 1) AS one_visit_only_pct,
       ROUND(100.0 * g.second_within_60 / g.new_patients, 1) AS second_within_60_pct,
       (SELECT AVG(days_to_second) FROM r2 WHERE r2.clinic_id = g.clinic_id AND rn IN ((cnt + 1) / 2, (cnt + 2) / 2)) AS median_days_to_second,
       (SELECT AVG(days_to_third) FROM r3 WHERE r3.clinic_id = g.clinic_id AND rn IN ((cnt + 1) / 2, (cnt + 2) / 2)) AS median_days_to_third,
       ROUND(100.0 * g.win_no_shows / (g.win_completed + g.win_no_shows), 1) AS window_no_show_rate_pct,
       g.new_patients - g.established AS not_established,
       ROUND(100.0 * (g.new_patients - g.established) / SUM(g.new_patients - g.established) OVER (), 1) AS share_of_not_established_pct,
       RANK() OVER (ORDER BY 1.0 * g.established / g.new_patients DESC) AS established_rank
FROM g
JOIN dim_clinic d ON d.clinic_id = g.clinic_id
ORDER BY g.clinic_id;

/* name: by_segment */
WITH pc_appt AS (
  SELECT a.*
  FROM fact_appointment a
  JOIN dim_clinic c ON c.clinic_id = a.clinic_id
  WHERE c.site_type = 'primary_care'
),
visit_day AS (
  SELECT patient_id, visit_date, clinic_id, visit_type, modality
  FROM (
    SELECT a.*, ROW_NUMBER() OVER (PARTITION BY patient_id, visit_date ORDER BY appointment_id) AS rn_day
    FROM pc_appt a
    WHERE a.status = 'completed'
  )
  WHERE rn_day = 1
),
seq AS (
  SELECT v.*,
         ROW_NUMBER() OVER w AS visit_no,
         LAG(visit_date) OVER w AS prev_visit_date,
         LEAD(visit_date, 1) OVER w AS second_date,
         LEAD(visit_date, 2) OVER w AS third_date
  FROM visit_day v
  WINDOW w AS (PARTITION BY patient_id ORDER BY visit_date)
),
first_seen AS (
  SELECT patient_id, MIN(visit_date) AS first_any_appt
  FROM pc_appt
  GROUP BY patient_id
),
cohort AS (
  SELECT s.patient_id, s.clinic_id, s.visit_type, s.modality,
         s.visit_date AS first_date, s.second_date, s.third_date,
         date(s.visit_date, '+365 days') AS window_end,
         CAST(julianday(s.second_date) - julianday(s.visit_date) AS INTEGER) AS days_to_second,
         CAST(julianday(s.third_date) - julianday(s.visit_date) AS INTEGER) AS days_to_third,
         CAST(julianday(s.third_date) - julianday(s.second_date) AS INTEGER) AS days_second_to_third
  FROM seq s
  JOIN first_seen f ON f.patient_id = s.patient_id
  WHERE s.visit_no = 1
    AND s.visit_date BETWEEN '2024-07-01' AND '2024-12-31'
    AND f.first_any_appt >= '2024-07-01'
),
win AS (
  SELECT c.patient_id,
         SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS win_completed,
         SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS win_no_shows,
         SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS win_cancelled
  FROM cohort c
  LEFT JOIN pc_appt a
    ON a.patient_id = c.patient_id AND a.visit_date > c.first_date AND a.visit_date <= c.window_end
  GROUP BY c.patient_id
),
cls AS (
  SELECT c.*, w.win_completed, w.win_no_shows, w.win_cancelled,
         CASE WHEN c.days_to_second <= 365 THEN 1 ELSE 0 END AS reached_second,
         CASE WHEN c.days_to_third <= 365 THEN 1 ELSE 0 END AS established,
         CASE WHEN c.days_to_third <= 365 THEN 'established'
              WHEN c.days_to_second <= 365 THEN 'two_visits_only'
              ELSE 'one_visit_only' END AS stage
  FROM cohort c
  JOIN win w ON w.patient_id = c.patient_id
),
long AS (
  SELECT 'first_visit_type' AS dimension, visit_type AS segment, established, reached_second FROM cls
  UNION ALL SELECT 'first_modality', modality, established, reached_second FROM cls
  UNION ALL SELECT 'clinic_geography', d.geography, established, reached_second
    FROM cls c JOIN dim_clinic d ON d.clinic_id = c.clinic_id
  UNION ALL SELECT 'patient_rural', CASE p.rural_flag WHEN 1 THEN 'rural' ELSE 'non_rural' END, established, reached_second
    FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id
  UNION ALL SELECT 'age_band', p.age_band, established, reached_second FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id
  UNION ALL SELECT 'payer_type', y.payer_type, established, reached_second
    FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id JOIN dim_payer y ON y.payer_id = p.payer_id
  UNION ALL SELECT 'first_visit_at_home_clinic', CASE WHEN p.home_clinic_id = c.clinic_id THEN 'home_clinic' ELSE 'other_clinic' END,
    established, reached_second FROM cls c JOIN dim_patient p ON p.patient_id = c.patient_id
)
SELECT dimension, segment,
       COUNT(*) AS new_patients,
       SUM(reached_second) AS reached_second,
       SUM(established) AS established,
       ROUND(100.0 * SUM(reached_second) / COUNT(*), 1) AS reached_second_pct,
       ROUND(100.0 * SUM(established) / COUNT(*), 1) AS established_pct
FROM long
GROUP BY dimension, segment
ORDER BY dimension, segment;
