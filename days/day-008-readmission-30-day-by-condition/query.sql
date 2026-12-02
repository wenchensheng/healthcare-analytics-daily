-- Day 008: 30-day all-cause readmission rate by principal condition
-- Definition: index stay = an inpatient stay discharged alive and not transferred out, with a discharge
--   date on or before 2025-12-01 so the full 30-day follow-up window sits inside the data (which ends
--   2025-12-31). A stay is readmitted when the same patient has another admission, for any reason,
--   0-30 days after the index discharge date. Stays that start before the index discharge (overlaps)
--   are not counted as readmissions. Readmissions are computed from stay dates only; the generator's
--   is_index_stay column is not used to flag them (it is compared at the end as a check).
--   Readmission rate = readmitted index stays / index stays, grouped by the index stay's principal condition.
-- Data: shared/clinic.db (synthetic), fact_inpatient_stay, admissions Jan 2024-Dec 2025.

/* name: stay_check */
-- Data check: stay dates, length of stay, overlaps, and who is eligible as an index stay.
WITH ordered AS (
    SELECT
        s.*,
        LAG(discharge_date) OVER (PARTITION BY patient_id ORDER BY admission_date, stay_id) AS prev_discharge
    FROM fact_inpatient_stay AS s
)
SELECT
    COUNT(*) AS stays,
    COUNT(DISTINCT patient_id) AS patients,
    (SELECT COUNT(*) FROM (SELECT stay_id FROM fact_inpatient_stay GROUP BY 1 HAVING COUNT(*) > 1)) AS duplicate_stay_ids,
    SUM(CASE WHEN discharge_date < admission_date THEN 1 ELSE 0 END) AS discharge_before_admit,
    SUM(CASE WHEN los_days <> CAST(julianday(discharge_date) - julianday(admission_date) AS INTEGER) THEN 1 ELSE 0 END)
        AS los_mismatch,
    SUM(CASE WHEN prev_discharge IS NOT NULL AND admission_date < prev_discharge THEN 1 ELSE 0 END) AS overlapping_stays,
    SUM(CASE WHEN discharge_disposition = 'expired' THEN 1 ELSE 0 END) AS expired,
    SUM(CASE WHEN discharge_disposition = 'transfer' THEN 1 ELSE 0 END) AS transferred_out,
    SUM(CASE WHEN discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date > '2025-12-01' THEN 1 ELSE 0 END)
        AS follow_up_incomplete,
    SUM(CASE WHEN discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= '2025-12-01' THEN 1 ELSE 0 END)
        AS index_stays,
    MIN(admission_date) AS min_admission_date,
    MAX(discharge_date) AS max_discharge_date
FROM ordered;

/* name: overall */
-- Headline: share of index stays followed by any admission within 30 days of discharge.
WITH idx AS (
    SELECT * FROM fact_inpatient_stay
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= date('2025-12-31', '-30 days')
),
pairs AS (
    SELECT i.stay_id AS index_stay_id, r.stay_id AS readmit_stay_id,
           CAST(julianday(r.admission_date) - julianday(i.discharge_date) AS INTEGER) AS days_to_readmit
    FROM idx AS i
    JOIN fact_inpatient_stay AS r
      ON r.patient_id = i.patient_id
     AND r.stay_id <> i.stay_id
     AND r.admission_date >= i.discharge_date
     AND r.admission_date <= date(i.discharge_date, '+30 days')
),
first_r AS (
    SELECT index_stay_id, MIN(days_to_readmit) AS days_to_readmit FROM pairs GROUP BY index_stay_id
)
SELECT
    (SELECT COUNT(*) FROM idx) AS index_stays,
    (SELECT COUNT(DISTINCT patient_id) FROM idx) AS index_patients,
    COUNT(*) AS readmitted_stays,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM idx), 1) AS readmit_rate_pct,
    ROUND(AVG(days_to_readmit), 1) AS avg_days_to_readmit,
    ROUND(100.0 * SUM(CASE WHEN days_to_readmit <= 7 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_within_7_days,
    ROUND(100.0 * SUM(CASE WHEN days_to_readmit <= 14 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_within_14_days
FROM first_r;

/* name: by_condition */
-- Rate by the index stay's principal condition, with the gap to the all-condition rate and each
-- condition's share of all readmissions. same_condition_pct: first readmission has the same principal condition.
WITH idx AS (
    SELECT * FROM fact_inpatient_stay
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= date('2025-12-31', '-30 days')
),
pairs AS (
    SELECT i.stay_id AS index_stay_id, i.principal_condition AS index_condition,
           r.principal_condition AS readmit_condition,
           CAST(julianday(r.admission_date) - julianday(i.discharge_date) AS INTEGER) AS days_to_readmit,
           ROW_NUMBER() OVER (PARTITION BY i.stay_id ORDER BY r.admission_date, r.stay_id) AS rn
    FROM idx AS i
    JOIN fact_inpatient_stay AS r
      ON r.patient_id = i.patient_id
     AND r.stay_id <> i.stay_id
     AND r.admission_date >= i.discharge_date
     AND r.admission_date <= date(i.discharge_date, '+30 days')
),
first_r AS (SELECT * FROM pairs WHERE rn = 1),
cond AS (
    SELECT
        i.principal_condition,
        COUNT(*) AS index_stays,
        COUNT(f.index_stay_id) AS readmitted_stays,
        ROUND(AVG(i.los_days), 1) AS avg_index_los_days,
        SUM(CASE WHEN f.readmit_condition = i.principal_condition THEN 1 ELSE 0 END) AS same_condition_readmits,
        ROUND(AVG(f.days_to_readmit), 1) AS avg_days_to_readmit
    FROM idx AS i
    LEFT JOIN first_r AS f ON f.index_stay_id = i.stay_id
    GROUP BY i.principal_condition
),
tot AS (SELECT 100.0 * SUM(readmitted_stays) / SUM(index_stays) AS rate FROM cond)
SELECT
    principal_condition,
    index_stays,
    readmitted_stays,
    ROUND(100.0 * readmitted_stays / index_stays, 1) AS readmit_rate_pct,
    ROUND(100.0 * readmitted_stays / index_stays - (SELECT rate FROM tot), 1) + 0.0 AS gap_vs_all_pp,
    ROUND(100.0 * readmitted_stays / SUM(readmitted_stays) OVER (), 1) AS pct_of_all_readmits,
    ROUND(100.0 * same_condition_readmits / readmitted_stays, 1) AS same_condition_pct,
    avg_days_to_readmit,
    avg_index_los_days,
    RANK() OVER (ORDER BY 1.0 * readmitted_stays / index_stays DESC) AS rate_rank
FROM cond
ORDER BY readmit_rate_pct DESC;

/* name: by_disposition */
-- Rate by where the patient went at discharge (all conditions).
WITH idx AS (
    SELECT * FROM fact_inpatient_stay
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= date('2025-12-31', '-30 days')
),
readmitted AS (
    SELECT DISTINCT i.stay_id
    FROM idx AS i
    JOIN fact_inpatient_stay AS r
      ON r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
     AND r.admission_date >= i.discharge_date AND r.admission_date <= date(i.discharge_date, '+30 days')
)
SELECT
    i.discharge_disposition,
    COUNT(*) AS index_stays,
    COUNT(r.stay_id) AS readmitted_stays,
    ROUND(100.0 * COUNT(r.stay_id) / COUNT(*), 1) AS readmit_rate_pct
FROM idx AS i
LEFT JOIN readmitted AS r ON r.stay_id = i.stay_id
GROUP BY i.discharge_disposition
ORDER BY readmit_rate_pct DESC;

/* name: days_to_readmit */
-- When the first readmission happens: weekly bands after discharge with a running share.
WITH idx AS (
    SELECT * FROM fact_inpatient_stay
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= date('2025-12-31', '-30 days')
),
first_r AS (
    SELECT i.stay_id, MIN(CAST(julianday(r.admission_date) - julianday(i.discharge_date) AS INTEGER)) AS days_to_readmit
    FROM idx AS i
    JOIN fact_inpatient_stay AS r
      ON r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
     AND r.admission_date >= i.discharge_date AND r.admission_date <= date(i.discharge_date, '+30 days')
    GROUP BY i.stay_id
),
b AS (
    SELECT
        CASE WHEN days_to_readmit <= 7 THEN 1 WHEN days_to_readmit <= 14 THEN 2
             WHEN days_to_readmit <= 21 THEN 3 ELSE 4 END AS band_order,
        COUNT(*) AS readmitted_stays
    FROM first_r
    GROUP BY 1
)
SELECT
    band_order,
    CASE band_order WHEN 1 THEN '0-7' WHEN 2 THEN '8-14' WHEN 3 THEN '15-21' ELSE '22-30' END AS days_band,
    readmitted_stays,
    ROUND(100.0 * readmitted_stays / SUM(readmitted_stays) OVER (), 1) AS pct_of_readmits,
    ROUND(100.0 * SUM(readmitted_stays) OVER (ORDER BY band_order) / SUM(readmitted_stays) OVER (), 1) AS cumulative_pct
FROM b
ORDER BY band_order;

/* name: flag_vs_dates */
-- Check: date-based readmissions vs simply counting the generator's non-index rows (is_index_stay = 0).
WITH idx AS (
    SELECT * FROM fact_inpatient_stay
    WHERE discharge_disposition NOT IN ('expired', 'transfer') AND discharge_date <= date('2025-12-31', '-30 days')
),
readmit_stays AS (
    SELECT DISTINCT r.stay_id, r.is_index_stay
    FROM idx AS i
    JOIN fact_inpatient_stay AS r
      ON r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
     AND r.admission_date >= i.discharge_date AND r.admission_date <= date(i.discharge_date, '+30 days')
)
SELECT
    (SELECT COUNT(*) FROM fact_inpatient_stay WHERE is_index_stay = 0) AS flagged_non_index_rows,
    COUNT(*) AS readmission_stays_from_dates,
    SUM(CASE WHEN is_index_stay = 0 THEN 1 ELSE 0 END) AS from_dates_and_flagged,
    SUM(CASE WHEN is_index_stay = 1 THEN 1 ELSE 0 END) AS from_dates_not_flagged,
    (SELECT COUNT(*) FROM fact_inpatient_stay WHERE is_index_stay = 0)
        - SUM(CASE WHEN is_index_stay = 0 THEN 1 ELSE 0 END) AS flagged_not_from_dates
FROM readmit_stays;
