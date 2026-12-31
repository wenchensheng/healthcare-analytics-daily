-- Day 038: Provider panel and access balance
-- Definitions:
--   no-show rate = no-shows / (completed + no-shows).
--   virtual share = completed video and audio visits / all completed visits.
--   patients seen = distinct patients with at least one completed visit in the group (not an assigned panel).
--   Doctor (MD) and nurse practitioner (NP) credentials are used as recorded.
-- Data: shared/clinic.db (synthetic), fact_appointment, dim_provider, Jan 2024-Dec 2025.

/* name: data_check */
SELECT
    (SELECT COUNT(*) FROM fact_appointment) AS appointments,
    (SELECT COUNT(DISTINCT appointment_id) FROM fact_appointment) AS distinct_appointments,
    (SELECT COUNT(*) FROM fact_appointment AS a JOIN dim_provider AS p ON p.provider_id = a.provider_id) AS joined_appointments,
    (SELECT COUNT(*) FROM fact_appointment AS a LEFT JOIN dim_provider AS p ON p.provider_id = a.provider_id
      WHERE p.provider_id IS NULL) AS unmatched_providers,
    (SELECT COUNT(*) FROM dim_provider) AS providers,
    (SELECT COUNT(DISTINCT provider_id) FROM dim_provider) AS distinct_providers,
    (SELECT COUNT(DISTINCT provider_id) FROM fact_appointment) AS outpatient_providers,
    (SELECT COUNT(*) FROM dim_provider AS p
      WHERE NOT EXISTS (SELECT 1 FROM fact_appointment AS a WHERE a.provider_id = p.provider_id)) AS providers_without_appointments,
    (SELECT COUNT(*) FROM dim_provider AS p
      WHERE NOT EXISTS (SELECT 1 FROM fact_appointment AS a WHERE a.provider_id = p.provider_id)
        AND (p.specialty NOT IN ('Hospital Medicine', 'Emergency Medicine') OR p.daily_slot_capacity != 0)) AS unexpected_providers_without_appointments,
    (SELECT COUNT(*) FROM fact_appointment AS a JOIN dim_provider AS p ON p.provider_id = a.provider_id
      WHERE a.clinic_id IS NULL OR p.clinic_id IS NULL OR a.clinic_id != p.clinic_id) AS clinic_mismatches,
    (SELECT COUNT(*) FROM fact_appointment
      WHERE appointment_id IS NULL OR patient_id IS NULL OR visit_date IS NULL
         OR status IS NULL OR status NOT IN ('completed', 'no_show', 'cancelled')
         OR modality IS NULL OR modality NOT IN ('in_person', 'video', 'audio')
         OR visit_type IS NULL OR visit_type NOT IN ('chronic_followup', 'acute', 'preventive', 'new_patient')) AS bad_values,
    (SELECT COUNT(*) FROM dim_provider
      WHERE provider_id IS NULL OR credential IS NULL OR credential NOT IN ('MD', 'NP')
         OR specialty IS NULL OR specialty = '') AS bad_provider_values,
    (SELECT MIN(visit_date) FROM fact_appointment) AS first_visit_date,
    (SELECT MAX(visit_date) FROM fact_appointment) AS last_visit_date;

/* name: overall */
-- All outpatient appointments.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base

),
group_providers AS (
    SELECT DISTINCT provider_id
    FROM base
),
capacity AS (
    SELECT
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id

)
SELECT
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON 1 = 1;

/* name: by_credential */
-- By provider credential.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    credential,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1
),
group_providers AS (
    SELECT DISTINCT credential, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.credential,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1
)
SELECT
    c.credential,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.credential = c.credential
ORDER BY c.credential;

/* name: by_specialty */
-- By provider specialty.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    specialty,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1
),
group_providers AS (
    SELECT DISTINCT specialty, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.specialty,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1
)
SELECT
    c.specialty,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.specialty = c.specialty
ORDER BY c.completed DESC;

/* name: by_specialty_credential */
-- Cross specialty with credential. Every nurse practitioner is in Family Medicine.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    specialty,
    credential,
    provider_group,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1, 2, 3
),
group_providers AS (
    SELECT DISTINCT specialty, credential, provider_group, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.specialty,
        g.credential,
        g.provider_group,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1, 2, 3
)
SELECT
    c.specialty,
    c.credential,
    c.provider_group,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.specialty = c.specialty AND k.credential = c.credential AND k.provider_group = c.provider_group
ORDER BY CASE c.specialty WHEN 'Family Medicine' THEN 1 WHEN 'Internal Medicine' THEN 2 ELSE 3 END, c.credential;

/* name: by_clinic */
-- By clinic, where each clinic has the same four provider types.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    clinic_id,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1
),
group_providers AS (
    SELECT DISTINCT clinic_id, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.clinic_id,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1
)
SELECT
    c.clinic_id,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.clinic_id = c.clinic_id
ORDER BY c.clinic_id;

/* name: by_clinic_group */
-- Compare the highest-no-show clinic with the other five clinics combined.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    clinic_group,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1
),
group_providers AS (
    SELECT DISTINCT clinic_group, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.clinic_group,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1
)
SELECT
    c.clinic_group,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.clinic_group = c.clinic_group
ORDER BY c.clinic_group;

/* name: by_provider */
-- Individual outpatient providers, grouped by specialty and credential.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    provider_id,
    clinic_id,
    specialty,
    credential,
    provider_group,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1, 2, 3, 4, 5
),
group_providers AS (
    SELECT DISTINCT provider_id, clinic_id, specialty, credential, provider_group, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.provider_id,
        g.clinic_id,
        g.specialty,
        g.credential,
        g.provider_group,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1, 2, 3, 4, 5
)
SELECT
    c.provider_id,
    c.clinic_id,
    c.specialty,
    c.credential,
    c.provider_group,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.provider_id = c.provider_id AND k.clinic_id = c.clinic_id AND k.specialty = c.specialty AND k.credential = c.credential AND k.provider_group = c.provider_group
ORDER BY c.provider_id;

/* name: by_modality */
-- No-shows and volume by modality across all providers.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    modality,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1
)
SELECT
    c.modality,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct
FROM counts AS c

ORDER BY c.completed DESC;

/* name: by_year */
-- Check each provider group in 2024 and 2025.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    year,
    provider_group,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1, 2
),
group_providers AS (
    SELECT DISTINCT year, provider_group, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.year,
        g.provider_group,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1, 2
)
SELECT
    c.year,
    c.provider_group,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (PARTITION BY c.year), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (PARTITION BY c.year), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.year = c.year AND k.provider_group = c.provider_group
ORDER BY c.year, c.provider_group;

/* name: clinic_adjusted */
-- Indirect adjustment by clinic: expected no-shows apply each clinic's no-show rate
-- to the provider group's completed visits and no-shows at that clinic.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
clinic AS (
    SELECT
        clinic_id,
        1.0 * SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END)
          / SUM(CASE WHEN status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS no_show_rate
    FROM base
    GROUP BY clinic_id
),
adjusted AS (
    SELECT
        b.provider_group,
        SUM(CASE WHEN b.status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
        SUM(CASE WHEN b.status IN ('completed', 'no_show') THEN c.no_show_rate ELSE 0 END) AS expected_no_shows,
        SUM(CASE WHEN b.status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS eligible
    FROM base AS b
    JOIN clinic AS c ON c.clinic_id = b.clinic_id
    GROUP BY b.provider_group
)
SELECT
    provider_group,
    eligible,
    no_shows,
    ROUND(expected_no_shows, 1) AS expected_no_shows,
    ROUND(no_shows / expected_no_shows, 2) AS observed_to_expected
FROM adjusted
ORDER BY provider_group;

/* name: patient_overlap */
-- How many distinct patients were seen by more than one provider?
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
patients AS (
    SELECT patient_id, COUNT(DISTINCT provider_id) AS providers, COUNT(*) AS completed
    FROM base
    WHERE status = 'completed'
    GROUP BY patient_id
),
links AS (
    SELECT COUNT(DISTINCT provider_id || '|' || patient_id) AS provider_patient_pairs
    FROM base
    WHERE status = 'completed'
)
SELECT
    COUNT(*) AS patients_seen,
    SUM(CASE WHEN providers = 1 THEN 1 ELSE 0 END) AS seen_by_one_provider,
    SUM(CASE WHEN providers > 1 THEN 1 ELSE 0 END) AS seen_by_multiple_providers,
    ROUND(100.0 * SUM(CASE WHEN providers > 1 THEN 1 ELSE 0 END) / COUNT(*), 1) AS multiple_providers_pct,
    (SELECT provider_patient_pairs FROM links) AS provider_patient_pairs,
    ROUND(AVG(1.0 * providers), 2) AS providers_per_patient
FROM patients;

/* name: by_clinic_group_and_provider_group */
-- Each provider group at C05 and at the other five clinics.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
counts AS (
    SELECT
    clinic_group,
    provider_group,
    COUNT(DISTINCT provider_id) AS providers,
    COUNT(*) AS appointments,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN status = 'no_show' THEN 1 ELSE 0 END) AS no_shows,
    SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
    COUNT(DISTINCT CASE WHEN status = 'completed' THEN patient_id END) AS patients_seen,
    SUM(CASE WHEN status = 'completed' AND modality = 'video' THEN 1 ELSE 0 END) AS video,
    SUM(CASE WHEN status = 'completed' AND modality = 'audio' THEN 1 ELSE 0 END) AS audio,
    SUM(CASE WHEN status = 'completed' AND modality IN ('video', 'audio') THEN 1 ELSE 0 END) AS virtual
    FROM base
    GROUP BY 1, 2
),
group_providers AS (
    SELECT DISTINCT clinic_group, provider_group, provider_id
    FROM base
),
capacity AS (
    SELECT
        g.clinic_group,
        g.provider_group,
        SUM(p.daily_slot_capacity) AS daily_slots
    FROM group_providers AS g
    JOIN dim_provider AS p ON p.provider_id = g.provider_id
    GROUP BY 1, 2
)
SELECT
    c.clinic_group,
    c.provider_group,
    c.providers,
    c.appointments,
    c.completed,
    c.no_shows,
    c.cancelled,
    c.patients_seen,
    c.video,
    c.audio,
    c.virtual,
    ROUND(1.0 * c.completed / c.providers, 1) AS completed_per_provider,
    ROUND(100.0 * c.completed / SUM(c.completed) OVER (), 1) AS pct_of_completed,
    ROUND(100.0 * c.no_shows / NULLIF(c.completed + c.no_shows, 0), 1) AS no_show_rate_pct,
    ROUND(100.0 * c.no_shows / SUM(c.no_shows) OVER (), 1) AS pct_of_no_shows,
    ROUND(100.0 * c.virtual / NULLIF(c.completed, 0), 1) AS virtual_share_pct,
    ROUND(100.0 * c.video / NULLIF(c.completed, 0), 1) AS video_share_pct,
    ROUND(100.0 * c.audio / NULLIF(c.completed, 0), 1) AS audio_share_pct,
    k.daily_slots,
    ROUND(1.0 * c.completed / k.daily_slots, 1) AS completed_per_daily_slot
FROM counts AS c
JOIN capacity AS k ON k.clinic_group = c.clinic_group AND k.provider_group = c.provider_group
ORDER BY c.provider_group, c.clinic_group;

/* name: comparisons */
-- Derived comparisons between Family Medicine physicians and nurse practitioners,
-- and an illustrative estimate for C05 if it had the other clinics' no-show rate.
WITH base AS (
    SELECT
        a.appointment_id,
        a.patient_id,
        a.provider_id,
        p.clinic_id,
        p.credential,
        p.specialty,
        p.specialty || ' - ' || p.credential AS provider_group,
        CASE WHEN p.clinic_id = 'C05' THEN 'C05' ELSE 'Other five clinics' END AS clinic_group,
        CAST(substr(a.visit_date, 1, 4) AS INTEGER) AS year,
        a.visit_type,
        a.status,
        a.modality
    FROM fact_appointment AS a
    JOIN dim_provider AS p ON p.provider_id = a.provider_id
),
totals AS (
    SELECT
        SUM(CASE WHEN specialty = 'Family Medicine' AND credential = 'MD' AND status = 'completed' THEN 1 ELSE 0 END) AS fm_md,
        SUM(CASE WHEN specialty = 'Family Medicine' AND credential = 'NP' AND status = 'completed' THEN 1 ELSE 0 END) AS fm_np,
        SUM(CASE WHEN clinic_id = 'C05' AND status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS c05_eligible,
        SUM(CASE WHEN clinic_id = 'C05' AND status = 'no_show' THEN 1 ELSE 0 END) AS c05_no_shows,
        SUM(CASE WHEN clinic_id != 'C05' AND status IN ('completed', 'no_show') THEN 1 ELSE 0 END) AS other_eligible,
        SUM(CASE WHEN clinic_id != 'C05' AND status = 'no_show' THEN 1 ELSE 0 END) AS other_no_shows
    FROM base
)
SELECT
    ROUND(100.0 * (fm_md - fm_np) / fm_md, 1) AS np_completed_gap_pct,
    ROUND(1.0 * (fm_md - fm_np) / (SELECT 1.0 * COUNT(*) FROM dim_provider WHERE specialty = 'Family Medicine' AND credential = 'NP'), 1) AS np_completed_gap_per_provider,
    ROUND(100.0 * ((fm_md / (SELECT 1.0 * SUM(daily_slot_capacity) FROM dim_provider WHERE specialty = 'Family Medicine' AND credential = 'MD')) - (fm_np / (SELECT 1.0 * SUM(daily_slot_capacity) FROM dim_provider WHERE specialty = 'Family Medicine' AND credential = 'NP'))) / (fm_md / 36.0), 1) AS np_gap_per_daily_slot_pct,
    ROUND(1.0 * c05_eligible * other_no_shows / other_eligible, 1) AS c05_expected_no_shows,
    ROUND(c05_no_shows - 1.0 * c05_eligible * other_no_shows / other_eligible, 1) AS c05_excess_no_shows
FROM totals;
