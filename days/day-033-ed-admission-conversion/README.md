# Day 033 — ED admission conversion and length of stay by chief complaint

**Date:** 2026-12-26 (America/New_York) · **Skills:** SQL (CTEs, conditional aggregation, acuity-mix expected rates, data checks), Wilson confidence intervals, pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![ED admission rate and length of stay](chart.png)

## Business question

Which chief complaints turn into admissions most often, and do admitted patients stay longer in the emergency department than discharged patients?

## Approach

1. Table: `fact_ed_visit` (8,000 synthetic visits, 2024–2025).
2. Admission rate = admitted ÷ seen visits (7,286). Left-without-being-seen visits are excluded; the 233 transfers stay in the denominator. 1,324 visits were admitted and 5,729 discharged.
3. Each complaint also gets an expected rate: the all-ED admission rate at each acuity, weighted by that complaint's acuity mix.
4. The admitted-minus-discharged length-of-stay gap is computed within each acuity, then averaged using the admitted patients' acuity mix.

## Results

### Admission rate by chief complaint

| Chief complaint | Seen visits | Admitted | Admission rate | 95% interval | Expected from acuity | LOS admitted (min) | LOS discharged (min) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Chest pain | 825 | 174 | 21.1% | 18.4–24.0% | 19.0% | 200.8 | 196.4 |
| Neuro symptom | 570 | 110 | 19.3% | 16.3–22.7% | 17.5% | 200.7 | 197.7 |
| Abdominal pain | 1,238 | 225 | 18.2% | 16.1–20.4% | 18.6% | 200.4 | 197.6 |
| Injury | 1,278 | 227 | 17.8% | 15.8–20.0% | 18.3% | 200.8 | 198.6 |
| Other | 1,578 | 281 | 17.8% | 16.0–19.8% | 18.2% | 203.2 | 197.8 |
| Fever / infection | 1,000 | 172 | 17.2% | 15.0–19.7% | 17.5% | 204.5 | 199.7 |
| Shortness of breath | 797 | 135 | 16.9% | 14.5–19.7% | 17.7% | 205.4 | 199.1 |

The rates span only 4.2 points, and every expected rate falls inside the observed interval.

### Admitted vs discharged, within acuity

| Acuity | Admitted | Discharged | Admission rate | LOS admitted (min) | LOS discharged (min) | Gap (min) |
|---|---:|---:|---:|---:|---:|---:|
| 1 | 207 | 104 | 65.1% | 203.9 | 203.7 | 0.2 |
| 2 | 480 | 550 | 45.4% | 204.0 | 201.2 | 2.8 |
| 3 | 494 | 2,270 | 17.4% | 201.2 | 199.4 | 1.8 |
| 4 | 126 | 1,862 | 6.1% | 199.9 | 198.0 | 1.9 |
| 5 | 17 | 943 | 1.7% | 177.6 | 193.2 | -15.5 |

Acuity, not complaint, separates who is admitted: 65.1% at acuity 1 against 1.7% at acuity 5. Overall, admitted patients stay 202.2 minutes against 198.2 for discharged patients, a 4.0-minute gap. Compared within the same acuity, the gap is 1.7 minutes.

## Takeaway for an emergency department manager

1. **Plan admission demand from acuity mix.** Use acuity at triage, not the complaint label, for an early estimate of how many patients will need a bed.
2. **Watch chest pain, without acting on it yet.** It is 2.1 points above its acuity-based expectation, but the interval still includes that expectation.
3. **Capture bed-request and bed-assigned times.** Total length of stay shows little difference for admitted patients, and it cannot show boarding time.

## Limits

- The data are synthetic. The generator assigns disposition from acuity and does not link it to complaint, so the flat complaint pattern is built in and says nothing about real emergency departments.
- There is no bed-request timestamp, so boarding time is not measured.
- Acuity 5 has only 17 admitted visits, so its -15.5-minute gap is unstable.
- One facility; no bed census or staffing data.
