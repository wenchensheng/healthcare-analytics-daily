/* name: data_check */
SELECT COUNT(*) AS visits,
       SUM(disposition <> 'lwbs') AS seen_visits,
       SUM(disposition = 'admit') AS admitted,
       SUM(disposition = 'discharge') AS discharged,
       SUM(disposition = 'transfer') AS transferred,
       SUM(chief_complaint_group IS NULL) AS missing_complaint,
       SUM(disposition <> 'lwbs' AND (los_minutes IS NULL OR los_minutes < door_to_provider_minutes)) AS bad_los
FROM fact_ed_visit;

/* name: by_complaint */
-- Admission rate = admits / seen visits (LWBS excluded; transfers stay in the denominator).
-- Expected rate applies the all-ED admission rate at each acuity to that complaint's acuity mix.
WITH seen AS (
    SELECT * FROM fact_ed_visit WHERE disposition <> 'lwbs'
),
acuity_rate AS (
    SELECT acuity, AVG(disposition = 'admit') AS rate FROM seen GROUP BY acuity
)
SELECT s.chief_complaint_group AS complaint,
       COUNT(*) AS seen_visits,
       SUM(s.disposition = 'admit') AS admitted,
       ROUND(100.0 * AVG(s.disposition = 'admit'), 1) AS admit_pct,
       ROUND(100.0 * AVG(a.rate), 1) AS expected_admit_pct,
       ROUND(AVG(CASE WHEN s.disposition = 'admit' THEN s.los_minutes END), 1) AS admit_los,
       ROUND(AVG(CASE WHEN s.disposition = 'discharge' THEN s.los_minutes END), 1) AS discharge_los
FROM seen s
JOIN acuity_rate a ON a.acuity = s.acuity
GROUP BY s.chief_complaint_group
ORDER BY admit_pct DESC, complaint;

/* name: los_by_acuity */
-- Admitted vs discharged within each acuity level.
SELECT acuity,
       SUM(disposition = 'admit') AS admitted,
       SUM(disposition = 'discharge') AS discharged,
       ROUND(100.0 * AVG(disposition = 'admit'), 1) AS admit_pct,
       ROUND(AVG(CASE WHEN disposition = 'admit' THEN los_minutes END), 1) AS admit_los,
       ROUND(AVG(CASE WHEN disposition = 'discharge' THEN los_minutes END), 1) AS discharge_los,
       ROUND(AVG(CASE WHEN disposition = 'admit' THEN los_minutes END)
           - AVG(CASE WHEN disposition = 'discharge' THEN los_minutes END), 1) AS gap_minutes
FROM fact_ed_visit
WHERE disposition <> 'lwbs'
GROUP BY acuity
ORDER BY acuity;

/* name: los_gap */
-- Crude gap vs gap standardised to the admitted patients' acuity mix.
WITH a AS (
    SELECT acuity,
           SUM(disposition = 'admit') AS n_admit,
           AVG(CASE WHEN disposition = 'admit' THEN los_minutes END) AS admit_los,
           AVG(CASE WHEN disposition = 'discharge' THEN los_minutes END) AS discharge_los
    FROM fact_ed_visit WHERE disposition <> 'lwbs'
    GROUP BY acuity
),
crude AS (
    SELECT AVG(CASE WHEN disposition = 'admit' THEN los_minutes END) AS admit_los,
           AVG(CASE WHEN disposition = 'discharge' THEN los_minutes END) AS discharge_los
    FROM fact_ed_visit
)
SELECT ROUND(c.admit_los, 1) AS admit_los,
       ROUND(c.discharge_los, 1) AS discharge_los,
       ROUND(c.admit_los - c.discharge_los, 1) AS crude_gap,
       ROUND(SUM(a.n_admit * (a.admit_los - a.discharge_los)) / SUM(a.n_admit), 1) AS same_acuity_gap
FROM a CROSS JOIN crude c
GROUP BY c.admit_los, c.discharge_los;
