-- Day 012: a simple 14-day forecast of ED arrivals from the recent daily trend
-- Definitions:
--   Daily arrivals = ED visits by calendar date of arrival_ts. A recursive calendar fills every date, so a day
--     with zero arrivals would count as 0 rather than disappear (there are none in this data).
--   n = day index from the first date (0 ... 730). Weekday is Monday-first (Mon = 0 ... Sun = 6).
--   Five deliberately simple methods, each using only data known the day before the forecast starts:
--     1. Naive (last day): the last observed day, repeated for all 14 days.
--     2. Seasonal naive: the same weekday one week earlier (two weeks earlier for days 8-14).
--     3. 28-day moving average: mean of the last 28 days, flat.
--     4. 28-day average x weekday factor: the 28-day mean times a weekday factor, where the factor is that
--        weekday's mean divided by the overall mean on all earlier days.
--     5. 91-day linear trend x weekday factor: least-squares line through the last 91 days (13 full weeks, so
--        every weekday appears 13 times), extended forward, times the same weekday factor.
--   Backtest: 26 non-overlapping 14-day windows that tile 2025-01-02 to 2025-12-31. Fold 0 is the final holdout
--     (2025-12-18 to 2025-12-31). Each fold is forecast from its own origin, so nothing peeks ahead.
--   MAE = mean absolute error in arrivals per day. MAPE = mean of |error| / actual (no day has 0 arrivals).
--   Bias = mean of (forecast - actual): positive means the method over-forecasts.
--   Skill vs naive = 1 - MAE / MAE of the naive (last day) method.
--   Forward forecast: method 4 (lowest MAE over the 26 folds) from all data through 2025-12-31. The 80% interval
--     adds the 10th and 90th percentiles (nearest rank) of that method's 364 backtest errors (actual - forecast).
-- Data: shared/clinic.db (synthetic), fact_ed_visit. One fictional facility, 2024-01-01 to 2025-12-31.

/* name: cohort_check */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
)
SELECT
    (SELECT COUNT(*) FROM fact_ed_visit) AS ed_visits,
    MIN(d) AS first_date,
    MAX(d) AS last_date,
    COUNT(*) AS calendar_days,
    SUM(CASE WHEN arrivals = 0 THEN 1 ELSE 0 END) AS zero_arrival_days,
    SUM(arrivals) AS arrivals_in_series,
    ROUND(AVG(arrivals), 2) AS mean_arrivals_per_day,
    MIN(arrivals) AS min_arrivals_day,
    MAX(arrivals) AS max_arrivals_day,
    (SELECT COUNT(*) FROM fact_ed_visit WHERE arrival_ts IS NULL) AS null_arrival_ts
FROM daily;

/* name: daily_series */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
)
SELECT d.d AS date, nm.weekday, d.arrivals,
       ROUND(AVG(d.arrivals) OVER (ORDER BY d.n ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS ma7,
       ROUND(AVG(d.arrivals) OVER (ORDER BY d.n ROWS BETWEEN 27 PRECEDING AND CURRENT ROW), 2) AS ma28
FROM daily AS d JOIN names AS nm USING (weekday_num)
ORDER BY d.n;

/* name: monthly_trend */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
)
SELECT strftime('%Y-%m', d) AS year_month,
       COUNT(*) AS calendar_days,
       SUM(arrivals) AS arrivals,
       ROUND(AVG(arrivals), 2) AS arrivals_per_day
FROM daily
GROUP BY 1
ORDER BY 1;

/* name: trend_check */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
stats AS (
    SELECT COUNT(*) * 1.0 AS k, SUM(1.0 * n) AS sx, SUM(1.0 * arrivals) AS sy,
           SUM(1.0 * n * arrivals) AS sxy, SUM(1.0 * n * n) AS sxx
    FROM daily
)
SELECT
    ROUND((SELECT AVG(arrivals) FROM daily WHERE d < '2025-01-01'), 2) AS arrivals_per_day_2024,
    ROUND((SELECT AVG(arrivals) FROM daily WHERE d >= '2025-01-01'), 2) AS arrivals_per_day_2025,
    ROUND(100.0 * ((SELECT AVG(arrivals) FROM daily WHERE d >= '2025-01-01')
                   / (SELECT AVG(arrivals) FROM daily WHERE d < '2025-01-01') - 1), 1) AS change_2025_vs_2024_pct,
    ROUND(365 * (k * sxy - sx * sy) / (k * sxx - sx * sx), 2) AS full_period_slope_per_day_per_year,
    ROUND((SELECT MIN(arrivals_per_day) FROM (SELECT AVG(arrivals) AS arrivals_per_day FROM daily GROUP BY strftime('%Y-%m', d))), 2) AS lowest_month_per_day,
    ROUND((SELECT MAX(arrivals_per_day) FROM (SELECT AVG(arrivals) AS arrivals_per_day FROM daily GROUP BY strftime('%Y-%m', d))), 2) AS highest_month_per_day
FROM stats;

/* name: weekday_factors */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
)
SELECT nm.weekday_num, nm.weekday,
       COUNT(*) AS calendar_days,
       ROUND(AVG(d.arrivals), 2) AS arrivals_per_day,
       ROUND(AVG(d.arrivals) / (SELECT AVG(arrivals) FROM daily), 3) AS weekday_factor
FROM daily AS d JOIN names AS nm USING (weekday_num)
GROUP BY nm.weekday_num, nm.weekday
ORDER BY nm.weekday_num;

/* name: holdout_forecasts */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
)
SELECT fc.d AS date, nm.weekday, fc.horizon_day, fc.actual,
       ROUND(naive_last_day, 2) AS naive_last_day,
       ROUND(seasonal_naive_7d, 2) AS seasonal_naive_7d,
       ROUND(moving_avg_28d, 2) AS moving_avg_28d,
       ROUND(ma28_x_weekday, 2) AS ma28_x_weekday,
       ROUND(trend91_x_weekday, 2) AS trend91_x_weekday
FROM fc JOIN names AS nm USING (weekday_num)
WHERE fc.fold = 0
ORDER BY fc.n;

/* name: holdout_accuracy */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
)
SELECT method_order, method,
       COUNT(*) AS forecast_days,
       ROUND(AVG(ABS(forecast - actual)), 2) AS mae,
       ROUND(100.0 * AVG(ABS(forecast - actual) / actual), 1) AS mape_pct,
       ROUND(AVG(forecast - actual), 2) + 0.0 AS bias,
       SUM(actual) AS actual_total,
       ROUND(SUM(forecast), 1) AS forecast_total,
       ROUND(1 - AVG(ABS(forecast - actual)) / (SELECT AVG(ABS(forecast - actual)) FROM long AS b WHERE b.method_order = 1 AND b.fold = 0), 3) AS skill_vs_naive
FROM long
WHERE fold = 0
GROUP BY method_order, method
ORDER BY method_order;

/* name: rolling_accuracy */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
),
fold_mae AS (
    SELECT fold, method_order, AVG(ABS(forecast - actual)) AS mae,
           RANK() OVER (PARTITION BY fold ORDER BY AVG(ABS(forecast - actual))) AS fold_rank
    FROM long GROUP BY fold, method_order
),
wins AS (
    SELECT method_order, COUNT(*) AS folds, SUM(CASE WHEN fold_rank = 1 THEN 1 ELSE 0 END) AS folds_best,
           SUM(CASE WHEN mae < (SELECT n.mae FROM fold_mae AS n WHERE n.fold = fold_mae.fold AND n.method_order = 1) THEN 1 ELSE 0 END) AS folds_beating_naive
    FROM fold_mae GROUP BY method_order
)
SELECT l.method_order, l.method,
       w.folds,
       COUNT(*) AS forecast_days,
       ROUND(AVG(ABS(l.forecast - l.actual)), 2) AS mae,
       ROUND(100.0 * AVG(ABS(l.forecast - l.actual) / l.actual), 1) AS mape_pct,
       ROUND(AVG(l.forecast - l.actual), 2) + 0.0 AS bias,
       ROUND(1 - AVG(ABS(l.forecast - l.actual)) / (SELECT AVG(ABS(forecast - actual)) FROM long WHERE method_order = 1), 3) AS skill_vs_naive,
       w.folds_best,
       w.folds_beating_naive,
       RANK() OVER (ORDER BY AVG(ABS(l.forecast - l.actual))) AS mae_rank
FROM long AS l JOIN wins AS w USING (method_order)
GROUP BY l.method_order, l.method
ORDER BY l.method_order;

/* name: rolling_folds */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
)
SELECT fold,
       MIN(d) AS window_start,
       MAX(d) AS window_end,
       SUM(CASE WHEN method_order = 1 THEN actual END) AS actual_total,
       ROUND(AVG(CASE WHEN method_order = 1 THEN ABS(forecast - actual) END), 2) AS mae_naive_last_day,
       ROUND(AVG(CASE WHEN method_order = 2 THEN ABS(forecast - actual) END), 2) AS mae_seasonal_naive_7d,
       ROUND(AVG(CASE WHEN method_order = 3 THEN ABS(forecast - actual) END), 2) AS mae_moving_avg_28d,
       ROUND(AVG(CASE WHEN method_order = 4 THEN ABS(forecast - actual) END), 2) AS mae_ma28_x_weekday,
       ROUND(AVG(CASE WHEN method_order = 5 THEN ABS(forecast - actual) END), 2) AS mae_trend91_x_weekday
FROM long
GROUP BY fold
ORDER BY fold DESC;

/* name: interval_check */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
),
resid AS (
    SELECT fold, actual - forecast AS err,
           ROW_NUMBER() OVER (ORDER BY actual - forecast) AS rn,
           COUNT(*) OVER () AS cnt
    FROM long WHERE method_order = 4
),
resid_pre AS (
    SELECT actual - forecast AS err,
           ROW_NUMBER() OVER (ORDER BY actual - forecast) AS rn,
           COUNT(*) OVER () AS cnt
    FROM long WHERE method_order = 4 AND fold > 0
),
band AS (
    -- Nearest-rank percentiles: the k-th smallest error with k = ceil(p x count).
    SELECT (SELECT err FROM resid WHERE rn = (SELECT CAST(cnt * 0.10 AS INTEGER) + (cnt * 0.10 > CAST(cnt * 0.10 AS INTEGER)) FROM resid LIMIT 1)) AS p10,
           (SELECT err FROM resid WHERE rn = (SELECT CAST(cnt * 0.90 AS INTEGER) + (cnt * 0.90 > CAST(cnt * 0.90 AS INTEGER)) FROM resid LIMIT 1)) AS p90,
           (SELECT err FROM resid_pre WHERE rn = (SELECT CAST(cnt * 0.10 AS INTEGER) + (cnt * 0.10 > CAST(cnt * 0.10 AS INTEGER)) FROM resid_pre LIMIT 1)) AS pre_p10,
           (SELECT err FROM resid_pre WHERE rn = (SELECT CAST(cnt * 0.90 AS INTEGER) + (cnt * 0.90 > CAST(cnt * 0.90 AS INTEGER)) FROM resid_pre LIMIT 1)) AS pre_p90
)
SELECT 'All 26 folds (used for the forward interval)' AS basis,
       (SELECT COUNT(*) FROM resid) AS error_days,
       ROUND(b.p10, 2) AS err_p10, ROUND(b.p90, 2) AS err_p90,
       (SELECT COUNT(*) FROM long WHERE method_order = 4) AS days_checked,
       ROUND(100.0 * (SELECT AVG(CASE WHEN actual - forecast BETWEEN b.p10 AND b.p90 THEN 1.0 ELSE 0 END) FROM long WHERE method_order = 4), 1) AS coverage_pct
FROM band AS b
UNION ALL
SELECT 'Folds 1-25 only, checked on the final holdout',
       (SELECT COUNT(*) FROM resid_pre),
       ROUND(b.pre_p10, 2), ROUND(b.pre_p90, 2),
       (SELECT COUNT(*) FROM long WHERE method_order = 4 AND fold = 0),
       ROUND(100.0 * (SELECT AVG(CASE WHEN actual - forecast BETWEEN b.pre_p10 AND b.pre_p90 THEN 1.0 ELSE 0 END) FROM long WHERE method_order = 4 AND fold = 0), 1)
FROM band AS b;

/* name: forecast_14d */
WITH RECURSIVE cal(d) AS (
    SELECT MIN(date(arrival_ts)) FROM fact_ed_visit
    UNION ALL
    SELECT date(d, '+1 day') FROM cal WHERE d < (SELECT MAX(date(arrival_ts)) FROM fact_ed_visit)
),
counts AS (
    SELECT date(arrival_ts) AS d, COUNT(*) AS arrivals FROM fact_ed_visit GROUP BY 1
),
daily AS (
    SELECT cal.d,
           CAST(julianday(cal.d) - julianday((SELECT MIN(d) FROM cal)) AS INTEGER) AS n,
           (CAST(strftime('%w', cal.d) AS INTEGER) + 6) % 7 AS weekday_num,
           COALESCE(c.arrivals, 0) AS arrivals
    FROM cal LEFT JOIN counts AS c ON c.d = cal.d
),
origins(fold, o) AS (
    SELECT 0, (SELECT MAX(n) FROM daily) - 13
    UNION ALL
    SELECT fold + 1, o - 14 FROM origins WHERE fold < 25
),
train AS (
    -- Everything known the day before the origin. Trend inputs use x = n - o over the last 91 days (13 full weeks).
    SELECT og.fold, og.o,
           MAX(CASE WHEN d.n = og.o - 1 THEN d.arrivals END) AS last_value,
           AVG(CASE WHEN d.n >= og.o - 28 THEN d.arrivals END) AS ma28,
           AVG(d.arrivals) AS train_mean,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 END) AS tn,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) END) AS sx,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * d.arrivals END) AS sy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * d.arrivals END) AS sxy,
           SUM(CASE WHEN d.n >= og.o - 91 THEN 1.0 * (d.n - og.o) * (d.n - og.o) END) AS sxx
    FROM origins AS og JOIN daily AS d ON d.n < og.o
    GROUP BY og.fold, og.o
),
trend AS (
    SELECT fold, (tn * sxy - sx * sy) / (tn * sxx - sx * sx) AS slope FROM train
),
wd_factor AS (
    -- Weekday factor = that weekday's mean / the overall mean, on all days before the origin.
    SELECT og.fold, d.weekday_num, AVG(d.arrivals) / t.train_mean AS factor
    FROM origins AS og
    JOIN daily AS d ON d.n < og.o
    JOIN train AS t ON t.fold = og.fold
    GROUP BY og.fold, d.weekday_num
),
fc AS (
    SELECT og.fold, og.o, h.d, h.n, h.weekday_num, h.n - og.o + 1 AS horizon_day, h.arrivals AS actual,
           1.0 * t.last_value AS naive_last_day,
           1.0 * (SELECT s.arrivals FROM daily AS s WHERE s.n = h.n - 7 * ((h.n - og.o) / 7 + 1)) AS seasonal_naive_7d,
           t.ma28 AS moving_avg_28d,
           t.ma28 * f.factor AS ma28_x_weekday,
           ((t.sy - tr.slope * t.sx) / t.tn + tr.slope * (h.n - og.o)) * f.factor AS trend91_x_weekday
    FROM origins AS og
    JOIN daily AS h ON h.n BETWEEN og.o AND og.o + 13
    JOIN train AS t ON t.fold = og.fold
    JOIN trend AS tr ON tr.fold = og.fold
    JOIN wd_factor AS f ON f.fold = og.fold AND f.weekday_num = h.weekday_num
),
long AS (
    SELECT fold, d, n, horizon_day, actual, 1 AS method_order, 'Naive (last day)' AS method, naive_last_day AS forecast FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 2, 'Seasonal naive (same weekday last week)', seasonal_naive_7d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 3, '28-day moving average', moving_avg_28d FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 4, '28-day average x weekday factor', ma28_x_weekday FROM fc
    UNION ALL SELECT fold, d, n, horizon_day, actual, 5, '91-day linear trend x weekday factor', trend91_x_weekday FROM fc
),
resid AS (
    SELECT fold, actual - forecast AS err,
           ROW_NUMBER() OVER (ORDER BY actual - forecast) AS rn,
           COUNT(*) OVER () AS cnt
    FROM long WHERE method_order = 4
),
resid_pre AS (
    SELECT actual - forecast AS err,
           ROW_NUMBER() OVER (ORDER BY actual - forecast) AS rn,
           COUNT(*) OVER () AS cnt
    FROM long WHERE method_order = 4 AND fold > 0
),
band AS (
    -- Nearest-rank percentiles: the k-th smallest error with k = ceil(p x count).
    SELECT (SELECT err FROM resid WHERE rn = (SELECT CAST(cnt * 0.10 AS INTEGER) + (cnt * 0.10 > CAST(cnt * 0.10 AS INTEGER)) FROM resid LIMIT 1)) AS p10,
           (SELECT err FROM resid WHERE rn = (SELECT CAST(cnt * 0.90 AS INTEGER) + (cnt * 0.90 > CAST(cnt * 0.90 AS INTEGER)) FROM resid LIMIT 1)) AS p90,
           (SELECT err FROM resid_pre WHERE rn = (SELECT CAST(cnt * 0.10 AS INTEGER) + (cnt * 0.10 > CAST(cnt * 0.10 AS INTEGER)) FROM resid_pre LIMIT 1)) AS pre_p10,
           (SELECT err FROM resid_pre WHERE rn = (SELECT CAST(cnt * 0.90 AS INTEGER) + (cnt * 0.90 > CAST(cnt * 0.90 AS INTEGER)) FROM resid_pre LIMIT 1)) AS pre_p90
),
names(weekday_num, weekday) AS (
    VALUES (0, 'Mon'), (1, 'Tue'), (2, 'Wed'), (3, 'Thu'), (4, 'Fri'), (5, 'Sat'), (6, 'Sun')
),
horizon(h, d) AS (
    SELECT 1, date((SELECT MAX(d) FROM daily), '+1 day')
    UNION ALL
    SELECT h + 1, date(d, '+1 day') FROM horizon WHERE h < 14
),
base AS (
    SELECT AVG(CASE WHEN n >= (SELECT MAX(n) FROM daily) - 27 THEN arrivals END) AS ma28,
           AVG(arrivals) AS overall_mean
    FROM daily
),
fwd_factor AS (
    SELECT weekday_num, AVG(arrivals) / (SELECT overall_mean FROM base) AS factor FROM daily GROUP BY weekday_num
),
pt AS (
    SELECT hz.h, hz.d, (CAST(strftime('%w', hz.d) AS INTEGER) + 6) % 7 AS weekday_num,
           (SELECT ma28 FROM base) * f.factor AS point
    FROM horizon AS hz JOIN fwd_factor AS f ON f.weekday_num = (CAST(strftime('%w', hz.d) AS INTEGER) + 6) % 7
)
SELECT pt.h AS horizon_day, pt.d AS date, nm.weekday,
       ROUND((SELECT ma28 FROM base), 2) AS base_ma28,
       ROUND(f.factor, 3) AS weekday_factor,
       ROUND(pt.point, 1) AS forecast,
       ROUND(MAX(0, pt.point + b.p10), 1) AS lower_80,
       ROUND(pt.point + b.p90, 1) AS upper_80
FROM pt
JOIN names AS nm USING (weekday_num)
JOIN fwd_factor AS f USING (weekday_num)
CROSS JOIN band AS b
ORDER BY pt.h;
