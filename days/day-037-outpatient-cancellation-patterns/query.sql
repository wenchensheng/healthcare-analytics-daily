-- Day 037: Outpatient appointment cancellation patterns
-- Definitions:
--   cancellation rate = cancelled ÷ all scheduled appointments.
--   no-show share = no-shows ÷ all scheduled appointments (same denominator, for a direct comparison).
--   no-show rate (series definition) = no-shows ÷ (completed + no-shows).
--   not completed = cancelled + no-shows, divided by all scheduled appointments.
--   Lead-time bands are the same as Days 002 and 003.
-- Data: shared/clinic.db (synthetic), fact_appointment, dim_date, Jan 2024-Dec 2025.

/* name: data_check */
SELECT
    (SELECT COUNT(*) FROM fact_appointment) AS appointments,
    (SELECT COUNT(DISTINCT appointment_id) FROM fact_appointment) AS distinct_appointments,
    (SELECT COUNT(*) FROM fact_appointment AS a JOIN dim_date AS d ON d.date = a.visit_date) AS joined_appointments,
    (SELECT COUNT(*) FROM fact_appointment AS a LEFT JOIN dim_date AS d ON d.date = a.visit_date
      WHERE d.date IS NULL) AS unmatched_dates,
    (SELECT COUNT(*) FROM (SELECT date FROM dim_date GROUP BY date HAVING COUNT(*) > 1)) AS duplicate_dates,
    (SELECT COUNT(*) FROM fact_appointment
      WHERE status IS NULL OR status NOT IN ('completed', 'no_show', 'cancelled')
         OR visit_type IS NULL OR visit_type NOT IN ('chronic_followup', 'acute', 'preventive', 'new_patient')
         OR lead_days IS NULL OR lead_days < 0 OR booked_date IS NULL OR visit_date IS NULL) AS bad_values,
    (SELECT COUNT(*) FROM fact_appointment
      WHERE lead_days != CAST(julianday(visit_date) - julianday(booked_date) AS INTEGER)) AS lead_mismatches,
    (SELECT COUNT(*) FROM fact_appointment AS a JOIN dim_date AS d ON d.date = a.visit_date
      WHERE d.is_weekend = 1) AS weekend_appointments;

/* name: overall */
-- All scheduled appointments.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base;

/* name: by_lead_band */
-- By days between booking and the visit.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    lead_band,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base
GROUP BY 1
ORDER BY MIN(lead_order);

/* name: by_weekday */
-- By the weekday of the scheduled visit.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    weekday,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base
GROUP BY 1
ORDER BY MIN(weekday_num);

/* name: by_visit_type */
-- By visit type, highest cancellation rate first.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    visit_type,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base
GROUP BY 1
ORDER BY 100.0 * cancelled / appointments DESC;

/* name: by_lead_group */
-- Appointments booked up to 14 days ahead versus 15 or more days ahead.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    lead_group,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base
GROUP BY 1
ORDER BY MIN(lead_group_order);

/* name: by_visit_type_and_lead */
-- Visit type and lead-time band together. No acute visits were booked 29+ days ahead.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
)
SELECT
    visit_type,
    lead_band,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS cancellation_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*), 1) AS no_show_share_pct,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END), 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN status IN ('cancelled', 'no_show') THEN 1 ELSE 0 END) / COUNT(*), 1) AS not_completed_rate_pct,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_appointments,
    ROUND(100.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_cancellations,
    ROUND(100.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)) OVER (), 1) AS pct_of_no_shows
FROM base
GROUP BY 1, 2
ORDER BY visit_type, MIN(lead_order);

/* name: by_year */
-- Check whether the lead-time pattern holds in both years.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
),
counts AS (
    SELECT
        year,
        lead_order,
        lead_band,
        COUNT(*) AS appointments,
        SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
        SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows
    FROM base
    GROUP BY year, lead_order, lead_band
)
SELECT
    year,
    lead_band,
    appointments,
    cancelled,
    no_shows,
    ROUND(100.0 * cancelled / appointments, 1) AS cancellation_rate_pct,
    ROUND(100.0 * no_shows / appointments, 1) AS no_show_share_pct,
    ROUND(100.0 * no_shows / (appointments - cancelled), 1) AS no_show_rate_pct
FROM counts
ORDER BY year, lead_order;

/* name: visit_type_lead_adjusted */
-- Indirect adjustment: expected counts apply the network rate for each lead-time band
-- to the visit type's own appointments in that band.
WITH base AS (
    SELECT
        a.appointment_id,
        a.status,
        a.visit_type,
        d.year,
        d.weekday,
        d.weekday_num,
        CASE
            WHEN a.lead_days <= 3 THEN 1
            WHEN a.lead_days <= 7 THEN 2
            WHEN a.lead_days <= 14 THEN 3
            WHEN a.lead_days <= 28 THEN 4
            ELSE 5
        END AS lead_order,
        CASE
            WHEN a.lead_days <= 3 THEN '0-3 days'
            WHEN a.lead_days <= 7 THEN '4-7 days'
            WHEN a.lead_days <= 14 THEN '8-14 days'
            WHEN a.lead_days <= 28 THEN '15-28 days'
            ELSE '29+ days'
        END AS lead_band,
        CASE WHEN a.lead_days <= 14 THEN 1 ELSE 2 END AS lead_group_order,
        CASE WHEN a.lead_days <= 14 THEN '0-14 days' ELSE '15+ days' END AS lead_group
    FROM fact_appointment AS a
    JOIN dim_date AS d ON d.date = a.visit_date
),
band AS (
    SELECT
        lead_order,
        1.0 * SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) / COUNT(*) AS cancel_rate,
        1.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) / COUNT(*) AS no_show_share
    FROM base
    GROUP BY lead_order
),
adjusted AS (
    SELECT
        b.visit_type,
        COUNT(*) AS appointments,
        SUM(CASE WHEN b.status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
        SUM(g.cancel_rate) AS expected_cancelled,
        SUM(CASE WHEN b.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
        SUM(g.no_show_share) AS expected_no_shows
    FROM base AS b
    JOIN band AS g ON g.lead_order = b.lead_order
    GROUP BY b.visit_type
)
SELECT
    visit_type,
    appointments,
    cancelled,
    ROUND(expected_cancelled, 1) AS expected_cancelled,
    ROUND(cancelled / expected_cancelled, 2) AS cancel_observed_to_expected,
    no_shows,
    ROUND(expected_no_shows, 1) AS expected_no_shows,
    ROUND(no_shows / expected_no_shows, 2) AS no_show_observed_to_expected
FROM adjusted
ORDER BY cancel_observed_to_expected DESC;
