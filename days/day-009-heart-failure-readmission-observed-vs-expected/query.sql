-- Day 009: Heart-failure readmissions, observed rate vs a simple age-band expected rate
-- Definition: index stay = an inpatient stay discharged alive and not transferred out, with a discharge
--   date on or before 2025-12-01 so the full 30-day window is inside the data (same rule as Day 008).
--   Readmitted = the same patient has another admission, for any cause, 0-30 days after the index
--   discharge date, computed from stay dates.
-- Expected rate: indirect standardization by age band. Each heart-failure (HF) index stay is assigned the
--   30-day readmission rate of NON-heart-failure index stays in the same age band (the reference group).
--   Expected readmissions = sum of those rates over HF stays. O/E ratio = observed / expected.
--   This is a teaching version, not the CMS HF readmission measure (which uses Medicare 65+ claims,
--   hierarchical models, many risk factors, and planned-readmission exclusions).
-- Data: shared/clinic.db (synthetic), fact_inpatient_stay joined to dim_patient for age band.

/* name: cohort_check */
-- Join coverage, HF cohort size, and two things worth knowing before standardizing.
WITH idx AS (
    SELECT s.stay_id, s.patient_id, s.principal_condition, p.patient_id AS matched_patient,
           p.age_band, p.has_heart_failure
    FROM fact_inpatient_stay AS s
    LEFT JOIN dim_patient AS p ON p.patient_id = s.patient_id
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
)
SELECT
    COUNT(*) AS index_stays,
    SUM(CASE WHEN matched_patient IS NULL THEN 1 ELSE 0 END) AS stays_without_patient_row,
    SUM(CASE WHEN age_band IS NULL THEN 1 ELSE 0 END) AS stays_without_age_band,
    SUM(CASE WHEN principal_condition = 'heart_failure' THEN 1 ELSE 0 END) AS hf_index_stays,
    COUNT(DISTINCT CASE WHEN principal_condition = 'heart_failure' THEN patient_id END) AS hf_patients,
    ROUND(100.0 * SUM(CASE WHEN principal_condition = 'heart_failure' THEN 1 ELSE 0 END) / COUNT(*), 1) AS hf_pct_of_index_stays,
    ROUND(100.0 * SUM(CASE WHEN principal_condition = 'heart_failure' AND age_band IN ('65-74', '75+') THEN 1 ELSE 0 END)
          / SUM(CASE WHEN principal_condition = 'heart_failure' THEN 1 ELSE 0 END), 1) AS hf_pct_age_65_plus,
    ROUND(100.0 * SUM(CASE WHEN principal_condition <> 'heart_failure' AND age_band IN ('65-74', '75+') THEN 1 ELSE 0 END)
          / SUM(CASE WHEN principal_condition <> 'heart_failure' THEN 1 ELSE 0 END), 1) AS other_pct_age_65_plus,
    SUM(CASE WHEN principal_condition = 'heart_failure' AND has_heart_failure = 0 THEN 1 ELSE 0 END) AS hf_stays_without_chronic_flag,
    ROUND(100.0 * SUM(CASE WHEN principal_condition = 'heart_failure' AND has_heart_failure = 0 THEN 1 ELSE 0 END)
          / SUM(CASE WHEN principal_condition = 'heart_failure' THEN 1 ELSE 0 END), 1) AS hf_pct_without_chronic_flag,
    SUM(CASE WHEN principal_condition = 'heart_failure' AND age_band = '0-17' THEN 1 ELSE 0 END) AS hf_stays_age_0_17
FROM idx;

/* name: age_band_rates */
-- Reference rate (non-HF stays) and observed HF rate in each age band, with expected HF readmissions.
WITH idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, p.age_band,
           CASE WHEN s.principal_condition = 'heart_failure' THEN 1 ELSE 0 END AS is_hf
    FROM fact_inpatient_stay AS s
    JOIN dim_patient AS p ON p.patient_id = s.patient_id
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
flagged AS (
    SELECT i.*,
           CASE WHEN EXISTS (
               SELECT 1 FROM fact_inpatient_stay AS r
               WHERE r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
                 AND r.admission_date >= i.discharge_date
                 AND r.admission_date <= date(i.discharge_date, '+30 days')
           ) THEN 1 ELSE 0 END AS readmitted
    FROM idx AS i
),
band AS (
    SELECT
        age_band,
        SUM(1 - is_hf) AS ref_stays,
        SUM(CASE WHEN is_hf = 0 THEN readmitted ELSE 0 END) AS ref_readmits,
        SUM(is_hf) AS hf_stays,
        SUM(CASE WHEN is_hf = 1 THEN readmitted ELSE 0 END) AS hf_readmits
    FROM flagged
    GROUP BY age_band
)
SELECT
    age_band,
    ref_stays,
    ref_readmits,
    ROUND(100.0 * ref_readmits / ref_stays, 1) AS ref_rate_pct,
    hf_stays,
    hf_readmits,
    ROUND(100.0 * hf_readmits / hf_stays, 1) AS hf_rate_pct,
    ROUND(1.0 * hf_stays * ref_readmits / ref_stays, 2) AS hf_expected_readmits,
    ROUND(hf_readmits - 1.0 * hf_stays * ref_readmits / ref_stays, 2) AS hf_excess_readmits,
    ROUND(1.0 * hf_readmits / (1.0 * hf_stays * ref_readmits / ref_stays), 2) AS hf_oe_ratio
FROM band
ORDER BY CASE age_band WHEN '0-17' THEN 1 WHEN '18-34' THEN 2 WHEN '35-49' THEN 3
                       WHEN '50-64' THEN 4 WHEN '65-74' THEN 5 ELSE 6 END;

/* name: hf_summary */
-- Headline: HF observed vs age-band expected, plus the crude all-condition and reference rates.
WITH idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, p.age_band,
           CASE WHEN s.principal_condition = 'heart_failure' THEN 1 ELSE 0 END AS is_hf
    FROM fact_inpatient_stay AS s
    JOIN dim_patient AS p ON p.patient_id = s.patient_id
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
flagged AS (
    SELECT i.*,
           CASE WHEN EXISTS (
               SELECT 1 FROM fact_inpatient_stay AS r
               WHERE r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
                 AND r.admission_date >= i.discharge_date
                 AND r.admission_date <= date(i.discharge_date, '+30 days')
           ) THEN 1 ELSE 0 END AS readmitted
    FROM idx AS i
),
ref AS (
    SELECT age_band, AVG(readmitted) AS ref_rate FROM flagged WHERE is_hf = 0 GROUP BY age_band
),
hf AS (
    SELECT f.readmitted, r.ref_rate AS expected
    FROM flagged AS f JOIN ref AS r ON r.age_band = f.age_band
    WHERE f.is_hf = 1
)
SELECT
    COUNT(*) AS hf_index_stays,
    SUM(readmitted) AS observed_readmits,
    ROUND(100.0 * SUM(readmitted) / COUNT(*), 1) AS observed_rate_pct,
    ROUND(SUM(expected), 1) AS expected_readmits,
    ROUND(100.0 * SUM(expected) / COUNT(*), 1) AS expected_rate_pct,
    ROUND(SUM(readmitted) / SUM(expected), 2) AS oe_ratio,
    ROUND(SUM(readmitted) - SUM(expected), 1) AS excess_readmits,
    ROUND(100.0 * SUM(readmitted) / COUNT(*) - 100.0 * SUM(expected) / COUNT(*), 1) AS excess_rate_pp,
    (SELECT ROUND(100.0 * AVG(readmitted), 1) FROM flagged WHERE is_hf = 0) AS reference_crude_rate_pct,
    (SELECT ROUND(100.0 * AVG(readmitted), 1) FROM flagged) AS all_condition_rate_pct
FROM hf;

/* name: sensitivity */
-- Does the answer depend on the reference group or on the odd pediatric HF stays?
WITH idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, p.age_band,
           CASE WHEN s.principal_condition = 'heart_failure' THEN 1 ELSE 0 END AS is_hf
    FROM fact_inpatient_stay AS s
    JOIN dim_patient AS p ON p.patient_id = s.patient_id
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
flagged AS (
    SELECT i.*,
           CASE WHEN EXISTS (
               SELECT 1 FROM fact_inpatient_stay AS r
               WHERE r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
                 AND r.admission_date >= i.discharge_date
                 AND r.admission_date <= date(i.discharge_date, '+30 days')
           ) THEN 1 ELSE 0 END AS readmitted
    FROM idx AS i
),
ref_other AS (SELECT age_band, AVG(readmitted) AS rate FROM flagged WHERE is_hf = 0 GROUP BY age_band),
ref_all AS (SELECT age_band, AVG(readmitted) AS rate FROM flagged GROUP BY age_band),
ref_flat AS (SELECT AVG(readmitted) AS rate FROM flagged WHERE is_hf = 0),
methods AS (
    SELECT 1 AS method_order, 'Age band, non-HF reference (main)' AS method,
           f.readmitted, o.rate AS expected
    FROM flagged AS f JOIN ref_other AS o ON o.age_band = f.age_band WHERE f.is_hf = 1
    UNION ALL
    SELECT 2, 'Age band, all-condition reference (HF included)', f.readmitted, a.rate
    FROM flagged AS f JOIN ref_all AS a ON a.age_band = f.age_band WHERE f.is_hf = 1
    UNION ALL
    SELECT 3, 'Adults only (18+), non-HF reference', f.readmitted, o.rate
    FROM flagged AS f JOIN ref_other AS o ON o.age_band = f.age_band WHERE f.is_hf = 1 AND f.age_band <> '0-17'
    UNION ALL
    SELECT 4, 'No age adjustment (crude non-HF rate)', f.readmitted, (SELECT rate FROM ref_flat)
    FROM flagged AS f WHERE f.is_hf = 1
)
SELECT
    method_order,
    method,
    COUNT(*) AS hf_stays,
    SUM(readmitted) AS observed_readmits,
    ROUND(SUM(expected), 1) AS expected_readmits,
    ROUND(100.0 * SUM(expected) / COUNT(*), 1) AS expected_rate_pct,
    ROUND(SUM(readmitted) / SUM(expected), 2) AS oe_ratio
FROM methods
GROUP BY method_order, method
ORDER BY method_order;

/* name: oe_by_segment */
-- HF observed vs age-expected by discharge year, discharge disposition, and whether the patient record
-- carries the chronic heart-failure flag. Age is the only adjustment, so a segment's O/E shows what age
-- does not explain.
WITH idx AS (
    SELECT s.stay_id, s.patient_id, s.discharge_date, s.discharge_disposition, p.age_band, p.has_heart_failure,
           CASE WHEN s.principal_condition = 'heart_failure' THEN 1 ELSE 0 END AS is_hf
    FROM fact_inpatient_stay AS s
    JOIN dim_patient AS p ON p.patient_id = s.patient_id
    WHERE s.discharge_disposition NOT IN ('expired', 'transfer')
      AND s.discharge_date <= date('2025-12-31', '-30 days')
),
flagged AS (
    SELECT i.*,
           CASE WHEN EXISTS (
               SELECT 1 FROM fact_inpatient_stay AS r
               WHERE r.patient_id = i.patient_id AND r.stay_id <> i.stay_id
                 AND r.admission_date >= i.discharge_date
                 AND r.admission_date <= date(i.discharge_date, '+30 days')
           ) THEN 1 ELSE 0 END AS readmitted
    FROM idx AS i
),
ref AS (SELECT age_band, AVG(readmitted) AS ref_rate FROM flagged WHERE is_hf = 0 GROUP BY age_band),
hf AS (
    SELECT f.*, r.ref_rate AS expected
    FROM flagged AS f JOIN ref AS r ON r.age_band = f.age_band
    WHERE f.is_hf = 1
),
seg AS (
    SELECT 1 AS segment_order, 'discharge_year' AS segment_type, strftime('%Y', discharge_date) AS segment, readmitted, expected FROM hf
    UNION ALL
    SELECT 2, 'disposition', discharge_disposition, readmitted, expected FROM hf
    UNION ALL
    SELECT 3, 'chronic_hf_flag', CASE WHEN has_heart_failure = 1 THEN 'flagged' ELSE 'not_flagged' END, readmitted, expected FROM hf
)
SELECT
    segment_order,
    segment_type,
    segment,
    COUNT(*) AS hf_stays,
    SUM(readmitted) AS observed_readmits,
    ROUND(SUM(expected), 1) AS expected_readmits,
    ROUND(100.0 * SUM(readmitted) / COUNT(*), 1) AS observed_rate_pct,
    ROUND(100.0 * SUM(expected) / COUNT(*), 1) AS expected_rate_pct,
    ROUND(SUM(readmitted) / SUM(expected), 2) AS oe_ratio
FROM seg
GROUP BY segment_order, segment_type, segment
ORDER BY segment_order, segment;
