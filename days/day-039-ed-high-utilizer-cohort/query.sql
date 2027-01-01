-- Day 039: ED use by high-utilizer patients
-- Definition: a frequent visitor has 3 or more ED visits across January 2024-December 2025.
-- Every ED arrival is counted, including left-without-being-seen visits.
-- Shares of patients use patients with at least one ED visit as the denominator.
-- Data: shared/clinic.db (synthetic)

/* name: data_check */
SELECT
    (SELECT COUNT(*) FROM fact_ed_visit) AS ed_visits,
    (SELECT COUNT(DISTINCT ed_visit_id) FROM fact_ed_visit) AS distinct_ed_visits,
    (SELECT COUNT(*) FROM fact_ed_visit v JOIN dim_patient p ON p.patient_id = v.patient_id) AS joined_visits,
    (SELECT COUNT(*) FROM dim_patient) AS dim_patients,
    (SELECT COUNT(DISTINCT patient_id) FROM dim_patient) AS distinct_dim_patients,
    (SELECT COUNT(DISTINCT patient_id) FROM fact_ed_visit) AS ed_patients,
    (SELECT COUNT(*) FROM dim_patient p WHERE NOT EXISTS
        (SELECT 1 FROM fact_ed_visit v WHERE v.patient_id = p.patient_id)) AS patients_without_ed_visits,
    (SELECT MIN(date(arrival_ts)) FROM fact_ed_visit) AS first_arrival,
    (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit) AS last_arrival,
    (SELECT COUNT(*) FROM fact_ed_visit
      WHERE ed_visit_id IS NULL OR patient_id IS NULL
         OR arrival_ts IS NULL OR datetime(arrival_ts) IS NULL
         OR chief_complaint_group IS NULL
         OR chief_complaint_group NOT IN ('abdominal_pain', 'chest_pain', 'fever_infection', 'injury',
                                          'neuro_symptom', 'other', 'shortness_of_breath')
         OR disposition IS NULL OR disposition NOT IN ('discharge', 'admit', 'transfer', 'lwbs')
         OR acuity IS NULL OR acuity NOT IN (1, 2, 3, 4, 5)) AS bad_values;

/* name: cohorts */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
)
SELECT
    cohort,
    COUNT(DISTINCT patient_id) AS patients,
    ROUND(100.0 * COUNT(DISTINCT patient_id) / (SELECT COUNT(*) FROM patient_counts), 1) AS patient_share_pct,
    COUNT(*) AS visits,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM visits), 1) AS visit_share_pct,
    ROUND(1.0 * COUNT(*) / COUNT(DISTINCT patient_id), 2) AS visits_per_patient,
    SUM(CASE WHEN acuity IN (1, 2) THEN 1 ELSE 0 END) AS high_acuity_visits,
    ROUND(100.0 * SUM(CASE WHEN acuity IN (1, 2) THEN 1 ELSE 0 END) / COUNT(*), 1) AS high_acuity_pct,
    SUM(CASE WHEN acuity IN (4, 5) THEN 1 ELSE 0 END) AS low_acuity_visits,
    ROUND(100.0 * SUM(CASE WHEN acuity IN (4, 5) THEN 1 ELSE 0 END) / COUNT(*), 1) AS low_acuity_pct
FROM visits
GROUP BY cohort
ORDER BY cohort;

/* name: by_frequency */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
bands AS (
    SELECT
        visit_count,
        CASE WHEN visit_count >= 5 THEN '5+ visits'
             WHEN visit_count = 1 THEN '1 visit'
             ELSE visit_count || ' visits' END AS frequency,
        CASE WHEN visit_count >= 5 THEN 5 ELSE visit_count END AS sort_order
    FROM patient_counts
)
SELECT
    frequency,
    COUNT(*) AS patients,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS patient_share_pct,
    SUM(visit_count) AS visits,
    ROUND(100.0 * SUM(visit_count) / SUM(SUM(visit_count)) OVER (), 1) AS visit_share_pct
FROM bands
GROUP BY frequency, sort_order
ORDER BY sort_order;

/* name: by_complaint */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
agg AS (
    SELECT
        CASE chief_complaint_group
            WHEN 'abdominal_pain' THEN 'Abdominal pain'
            WHEN 'chest_pain' THEN 'Chest pain'
            WHEN 'fever_infection' THEN 'Fever / infection'
            WHEN 'injury' THEN 'Injury'
            WHEN 'neuro_symptom' THEN 'Neuro symptom'
            WHEN 'shortness_of_breath' THEN 'Shortness of breath'
            ELSE 'Other' END AS chief_complaint,
        SUM(CASE WHEN cohort = 'Frequent (3+ visits)' THEN 1 ELSE 0 END) AS frequent_visits,
        SUM(CASE WHEN cohort = 'Other (1-2 visits)' THEN 1 ELSE 0 END) AS other_visits,
        COUNT(*) AS total_visits,
        COUNT(DISTINCT CASE WHEN cohort = 'Frequent (3+ visits)' THEN patient_id END) AS frequent_patients
    FROM visits
    GROUP BY 1
)
SELECT
    chief_complaint,
    frequent_visits,
    ROUND(100.0 * frequent_visits / SUM(frequent_visits) OVER (), 1) AS frequent_pct,
    other_visits,
    ROUND(100.0 * other_visits / SUM(other_visits) OVER (), 1) AS other_pct,
    ROUND(100.0 * ABS(frequent_visits * 1.0 / SUM(frequent_visits) OVER ()
        - other_visits * 1.0 / SUM(other_visits) OVER ()), 2) AS absolute_difference_pp,
    ROUND(100.0 * frequent_visits / total_visits, 1) AS frequent_share_of_category_pct,
    frequent_patients
FROM agg
ORDER BY frequent_visits DESC, chief_complaint;

/* name: by_disposition */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
agg AS (
    SELECT
        CASE disposition
            WHEN 'discharge' THEN 'Discharged'
            WHEN 'admit' THEN 'Admitted'
            WHEN 'lwbs' THEN 'Left without being seen'
            WHEN 'transfer' THEN 'Transferred' END AS disposition,
        SUM(CASE WHEN cohort = 'Frequent (3+ visits)' THEN 1 ELSE 0 END) AS frequent_visits,
        SUM(CASE WHEN cohort = 'Other (1-2 visits)' THEN 1 ELSE 0 END) AS other_visits,
        COUNT(*) AS total_visits,
        COUNT(DISTINCT CASE WHEN cohort = 'Frequent (3+ visits)' THEN patient_id END) AS frequent_patients
    FROM visits
    GROUP BY 1
)
SELECT
    disposition,
    frequent_visits,
    ROUND(100.0 * frequent_visits / SUM(frequent_visits) OVER (), 1) AS frequent_pct,
    other_visits,
    ROUND(100.0 * other_visits / SUM(other_visits) OVER (), 1) AS other_pct,
    ROUND(100.0 * ABS(frequent_visits * 1.0 / SUM(frequent_visits) OVER ()
        - other_visits * 1.0 / SUM(other_visits) OVER ()), 2) AS absolute_difference_pp,
    ROUND(100.0 * frequent_visits / total_visits, 1) AS frequent_share_of_category_pct,
    frequent_patients
FROM agg
ORDER BY frequent_visits DESC, disposition;

/* name: by_acuity */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
agg AS (
    SELECT
        acuity AS acuity,
        SUM(CASE WHEN cohort = 'Frequent (3+ visits)' THEN 1 ELSE 0 END) AS frequent_visits,
        SUM(CASE WHEN cohort = 'Other (1-2 visits)' THEN 1 ELSE 0 END) AS other_visits,
        COUNT(*) AS total_visits,
        COUNT(DISTINCT CASE WHEN cohort = 'Frequent (3+ visits)' THEN patient_id END) AS frequent_patients
    FROM visits
    GROUP BY 1
)
SELECT
    acuity,
    frequent_visits,
    ROUND(100.0 * frequent_visits / SUM(frequent_visits) OVER (), 1) AS frequent_pct,
    other_visits,
    ROUND(100.0 * other_visits / SUM(other_visits) OVER (), 1) AS other_pct,
    ROUND(100.0 * ABS(frequent_visits * 1.0 / SUM(frequent_visits) OVER ()
        - other_visits * 1.0 / SUM(other_visits) OVER ()), 2) AS absolute_difference_pp,
    ROUND(100.0 * frequent_visits / total_visits, 1) AS frequent_share_of_category_pct,
    frequent_patients
FROM agg
ORDER BY acuity;

/* name: by_complaint_disposition */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
)
SELECT
    CASE chief_complaint_group
        WHEN 'abdominal_pain' THEN 'Abdominal pain'
        WHEN 'chest_pain' THEN 'Chest pain'
        WHEN 'fever_infection' THEN 'Fever / infection'
        WHEN 'injury' THEN 'Injury'
        WHEN 'neuro_symptom' THEN 'Neuro symptom'
        WHEN 'shortness_of_breath' THEN 'Shortness of breath'
        ELSE 'Other' END AS chief_complaint,
    COUNT(*) AS frequent_visits,
    SUM(CASE WHEN disposition = 'discharge' THEN 1 ELSE 0 END) AS discharged,
    SUM(CASE WHEN disposition = 'admit' THEN 1 ELSE 0 END) AS admitted,
    SUM(CASE WHEN disposition = 'transfer' THEN 1 ELSE 0 END) AS transferred,
    SUM(CASE WHEN disposition = 'lwbs' THEN 1 ELSE 0 END) AS lwbs
FROM visits
WHERE cohort = 'Frequent (3+ visits)'
GROUP BY 1
ORDER BY frequent_visits DESC, chief_complaint;

/* name: by_age */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
grouped AS (
    SELECT pc.*, pc.age_band AS age_band
    FROM patient_counts AS pc
)
SELECT
    age_band,
    COUNT(*) AS ed_patients,
    SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) AS frequent_patients,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS frequent_patient_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count >= 3), 1) AS share_of_frequent_patients_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count < 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count < 3), 1) AS share_of_other_patients_pct,
    SUM(visit_count) AS visits,
    SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) AS frequent_visits,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) / SUM(visit_count), 1) AS frequent_visit_pct
FROM grouped
GROUP BY age_band
ORDER BY CASE age_band WHEN '0-17' THEN 0 WHEN '18-34' THEN 1 WHEN '35-49' THEN 2 WHEN '50-64' THEN 3 WHEN '65-74' THEN 4 ELSE 5 END;

/* name: by_chronic */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
grouped AS (
    SELECT pc.*, CASE WHEN pc.chronic_conditions = 0 THEN '0' WHEN pc.chronic_conditions = 1 THEN '1' ELSE '2+' END AS chronic_band
    FROM patient_counts AS pc
)
SELECT
    chronic_band,
    COUNT(*) AS ed_patients,
    SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) AS frequent_patients,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS frequent_patient_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count >= 3), 1) AS share_of_frequent_patients_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count < 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count < 3), 1) AS share_of_other_patients_pct,
    SUM(visit_count) AS visits,
    SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) AS frequent_visits,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) / SUM(visit_count), 1) AS frequent_visit_pct
FROM grouped
GROUP BY chronic_band
ORDER BY chronic_band;

/* name: combined_patient_groups */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
grouped AS (
    SELECT pc.*, CASE WHEN pc.age_band = '75+' THEN '75+'
             WHEN pc.age_band = '0-17' THEN '0-17'
             ELSE '18-74' END AS patient_group
    FROM patient_counts AS pc
)
SELECT
    patient_group,
    COUNT(*) AS ed_patients,
    SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) AS frequent_patients,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS frequent_patient_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count >= 3), 1) AS share_of_frequent_patients_pct,
    ROUND(100.0 * SUM(CASE WHEN visit_count < 3 THEN 1 ELSE 0 END)
        / (SELECT COUNT(*) FROM patient_counts WHERE visit_count < 3), 1) AS share_of_other_patients_pct,
    SUM(visit_count) AS visits,
    SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) AS frequent_visits,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) / SUM(visit_count), 1) AS frequent_visit_pct
FROM grouped
GROUP BY patient_group
ORDER BY CASE patient_group WHEN '0-17' THEN 0 WHEN '75+' THEN 1 ELSE 2 END;

/* name: by_year */
WITH yearly AS (
    SELECT CAST(strftime('%Y', arrival_ts) AS INTEGER) AS year, patient_id, COUNT(*) AS visit_count
    FROM fact_ed_visit
    GROUP BY 1, 2
)
SELECT
    year,
    COUNT(*) AS ed_patients,
    SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) AS frequent_patients,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS frequent_patient_pct,
    SUM(visit_count) AS visits,
    SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) AS frequent_visits,
    ROUND(100.0 * SUM(CASE WHEN visit_count >= 3 THEN visit_count ELSE 0 END) / SUM(visit_count), 1) AS frequent_visit_pct
FROM yearly
GROUP BY year
ORDER BY year;

/* name: return_visits */
WITH patient_counts AS (
    SELECT
        p.patient_id,
        p.age_band,
        p.has_diabetes + p.has_hypertension + p.has_heart_failure + p.has_copd AS chronic_conditions,
        COUNT(*) AS visit_count,
        CASE WHEN COUNT(*) >= 3 THEN 'Frequent (3+ visits)' ELSE 'Other (1-2 visits)' END AS cohort
    FROM fact_ed_visit AS v
    JOIN dim_patient AS p ON p.patient_id = v.patient_id
    GROUP BY p.patient_id
),
visits AS (
    SELECT v.*, pc.cohort, pc.age_band, pc.chronic_conditions
    FROM fact_ed_visit AS v
    JOIN patient_counts AS pc ON pc.patient_id = v.patient_id
),
ordered AS (
    SELECT
        patient_id,
        cohort,
        arrival_ts,
        LAG(arrival_ts) OVER (PARTITION BY patient_id ORDER BY arrival_ts, ed_visit_id) AS previous_arrival,
        LAG(chief_complaint_group) OVER (PARTITION BY patient_id ORDER BY arrival_ts, ed_visit_id) AS previous_complaint,
        chief_complaint_group
    FROM visits
),
returns AS (
    SELECT *, julianday(arrival_ts) - julianday(previous_arrival) AS days_since_previous
    FROM ordered
    WHERE previous_arrival IS NOT NULL
)
SELECT
    cohort,
    COUNT(*) AS return_visits,
    COUNT(DISTINCT patient_id) AS returning_patients,
    SUM(CASE WHEN days_since_previous <= 30 THEN 1 ELSE 0 END) AS returns_within_30_days,
    ROUND(100.0 * SUM(CASE WHEN days_since_previous <= 30 THEN 1 ELSE 0 END) / COUNT(*), 1) AS returns_within_30_days_pct,
    SUM(CASE WHEN chief_complaint_group = previous_complaint THEN 1 ELSE 0 END) AS same_complaint_returns,
    ROUND(100.0 * SUM(CASE WHEN chief_complaint_group = previous_complaint THEN 1 ELSE 0 END) / COUNT(*), 1) AS same_complaint_returns_pct
FROM returns
GROUP BY cohort
ORDER BY cohort;
