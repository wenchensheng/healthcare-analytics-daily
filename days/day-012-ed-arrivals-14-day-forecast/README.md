# Day 012 — A simple 14-day forecast of ED arrivals from the recent daily trend

**Date:** 2026-12-06 (America/New_York) · **Skills:** SQL (recursive calendar CTE, window moving averages, least-squares slope from aggregates, rolling-origin backtest with a recursive origins CTE, `UNION ALL` method table, `RANK`, nearest-rank percentiles with `ROW_NUMBER`), MAE / MAPE / bias, pandas cross-check, empirical prediction intervals, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Daily ED arrivals with the holdout check, a 14-day forecast with an 80% interval, and backtest error by method](chart.png)

## Business question

ED schedules, on-call cover and supply orders are set a week or two ahead. **How many patients should the ED expect each day over the next 14 days, how far off is that forecast likely to be, and is a simple method better than "same as yesterday"?**

**Definitions:** daily arrivals = ED visits by calendar date of arrival. **MAE** = mean absolute error in arrivals per day. **MAPE** = mean of |error| ÷ actual. **Bias** = mean of (forecast − actual), so a positive value means over-forecasting. **Skill vs naive** = 1 − MAE ÷ MAE of the naive method.

## Approach

1. Use `fact_ed_visit` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional): one facility, 2024–2025. Build a gap-free daily series with a recursive calendar CTE, then check for a trend (monthly averages, year over year, a least-squares slope) and a weekday pattern.
2. In [`query.sql`](query.sql), compare five deliberately simple methods, each using only data known the day before the forecast starts:
   1. **Naive (last day):** the last observed day, repeated for 14 days.
   2. **Seasonal naive:** the same weekday one week earlier (two weeks earlier for days 8–14).
   3. **28-day moving average:** flat.
   4. **28-day average × weekday factor:** the factor is that weekday's mean ÷ the overall mean on all earlier days.
   5. **91-day linear trend × weekday factor:** a least-squares line through the last 13 full weeks, extended forward.
3. Score them on the final 14 days of 2025 (holdout), then on a **rolling-origin backtest**: 26 non-overlapping 14-day windows that tile 2025, each forecast from its own origin.
4. Refit the best method on all data through 2025-12-31 and forecast 2026-01-01 to 2026-01-14. The 80% interval adds the 10th and 90th percentiles of that method's backtest errors.
5. In the notebook, rebuild the series from raw rows and recompute all five methods for all 26 windows in pandas (the MAEs match the SQL), then draw the chart.

## Results

The series is complete: **8,000** visits across **731** calendar days, **0** days without an arrival. The ED averages **10.94** arrivals a day, ranging from 2 to 28, so day-to-day noise is large relative to the mean.

**There is no trend to project.** Arrivals averaged **11.03** a day in 2024 and **10.86** in 2025 (**-1.5%**); the least-squares slope over both years is **-0.22** arrivals a day per year, and monthly averages wander between **10.17** and **12.65** without a direction. The structure is the week:

| Weekday | Days | Arrivals per day | Weekday factor |
|---|---:|---:|---:|
| Mon | 105 | 14.91 | 1.363 |
| Tue | 105 | 11.00 | 1.005 |
| Wed | 105 | 10.85 | 0.991 |
| Thu | 104 | 11.38 | 1.039 |
| Fri | 104 | 10.55 | 0.964 |
| Sat | 104 | 9.12 | 0.833 |
| Sun | 104 | 8.77 | 0.801 |

**Holdout (2025-12-18 to 2025-12-31, 159 arrivals).** Every method fit through 2025-12-17:

| Method | MAE (arrivals/day) | MAPE | Bias | 14-day total forecast | Skill vs naive |
|---|---:|---:|---:|---:|---:|
| Naive (last day) | 3.93 | 33.5% | -3.36 | 112.0 | 0.000 |
| Seasonal naive (same weekday last week) | 2.79 | 27.4% | -0.36 | 154.0 | 0.291 |
| 28-day moving average | 2.21 | 25.2% | 0.21 | 162.0 | 0.436 |
| 28-day average x weekday factor | 2.34 | 24.1% | 0.21 | 161.9 | 0.404 |
| 91-day linear trend x weekday factor | 2.33 | 24.0% | 0.20 | 161.8 | 0.407 |

The naive guess started from an 8-arrival day and under-forecast the fortnight by 47 visits. The flat 28-day average had the lowest MAE on this one window, but 14 days is a small sample, so the choice rests on the rolling backtest.

**Rolling backtest (26 windows, 364 days of 2025):**

| Method | MAE (arrivals/day) | MAPE | Bias | Skill vs naive | Windows best | Windows beating naive |
|---|---:|---:|---:|---:|---:|---:|
| Naive (last day) | 3.84 | 42.5% | -0.09 | 0.000 | 3 | 0 |
| Seasonal naive (same weekday last week) | 3.77 | 42.9% | 0.07 | 0.017 | 0 | 13 |
| 28-day moving average | 3.08 | 36.0% | 0.01 | 0.198 | 2 | 20 |
| 28-day average x weekday factor | 2.68 | 30.9% | 0.00 | 0.301 | 13 | 23 |
| 91-day linear trend x weekday factor | 2.69 | 31.1% | 0.05 | 0.297 | 8 | 23 |

**The 28-day average × weekday factor is the most accurate method over 2025: MAE 2.68 arrivals a day vs 3.84 for the naive guess, a 30% cut.** It was the best method in **13** of 26 windows and beat naive in **23**. "Same weekday last week" barely beats naive (3.77), because a single past day carries all of that day's noise. Adding a 91-day trend gives **2.69**, no better, which fits a series with no trend.

**Forward forecast (2026-01-01 to 2026-01-14).** The base is the last 28 days' mean, **11.50** arrivals a day, times each weekday factor. The 80% interval adds the backtest error percentiles (**-4.15** to **+4.23** arrivals), which cover **80.2%** of the 364 backtest days.

| Date | Weekday | Forecast | 80% interval |
|---|---|---:|---:|
| 2026-01-01 | Thu | 12.0 | 7.8–16.2 |
| 2026-01-02 | Fri | 11.1 | 6.9–15.3 |
| 2026-01-03 | Sat | 9.6 | 5.4–13.8 |
| 2026-01-04 | Sun | 9.2 | 5.1–13.4 |
| 2026-01-05 | Mon | 15.7 | 11.5–19.9 |
| 2026-01-06 | Tue | 11.6 | 7.4–15.8 |
| 2026-01-07 | Wed | 11.4 | 7.3–15.6 |

The second week repeats the same values (the method is flat apart from the weekday factor). Over the 14 days the forecast totals **161.2** arrivals.

**How honest is the interval?** Fitting the percentiles on windows 1–25 only and checking them on the final holdout covers **71.4%** of the 14 days (10 of 14), a little under the nominal 80%. With only 14 days that is within normal variation, but treat the band as approximate.

(A caveat of the synthetic data: the generator has no holidays, flu season or other annual pattern, which is why Christmas Day 2025 looks like an ordinary Thursday. A real ED forecast needs holiday flags and at least a year-over-year seasonal check. The method carries over; the specific numbers are not clinical or staffing findings.)

## Takeaway for an ED or health-system operations manager

1. **Do not forecast from yesterday.** "Same as yesterday" missed by 3.84 arrivals a day across 2025; a 28-day average × weekday factor missed by 2.68, 30% less, and needs nothing more than a spreadsheet.
2. **Plan to the weekday, not a trend line.** Volume here is flat year over year; the week is the signal. Expect about 15.7 arrivals on the next two Mondays against 9.2 on Sundays, and staff to that pattern.
3. **Use the interval for flex cover.** On a typical day actual arrivals land within about ±4 of the forecast 80% of the time, so a 15.7 Monday can plausibly run anywhere from 11.5 to 19.9. Size on-call or swing cover to the top of that band, refresh the forecast weekly, and add holiday flags before relying on it around holidays.
