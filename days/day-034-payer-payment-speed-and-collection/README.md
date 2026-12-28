# Day 034 — Payer payment speed and net collection ratio

**Date:** 2026-12-27 (America/New_York) · **Skills:** SQL (conditional aggregation, dollar-weighted ratios, payer joins, data checks), collection-ratio decomposition, percentiles and cross-check in pandas, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Payer payment speed and net collection](chart.png)

## Business question

Which payers pay slowly, and which return the smallest share of what we bill? If one payer collects less, is it because it pays late, pays less per claim, or never pays some claims?

**Definitions.** Days to payment = days from service to payment, on paid claims. Net collection ratio = paid dollars ÷ billed dollars across every claim. The synthetic table has no allowed (contracted) amount, so this ratio is measured against gross charges rather than the usual allowed-amount basis.

## Approach

1. Tables: `fact_claim` (39,998 synthetic claims, 2024–2025) joined to `dim_payer` (5 payers).
2. Data check first: 34,499 paid, 3,359 denied, and 2,140 pending claims. Every paid claim has a payment interval, no unpaid claim carries money, no claim is paid above its billed amount, and every claim matches a payer.
3. Payment speed is reported as the mean and the share of paid claims that took more than 45 days.
4. The net collection ratio is split into two parts: the share of billed dollars on claims that were paid, multiplied by the yield (paid ÷ billed) on those paid claims.
5. The notebook recomputes the payer ratios and mean days from raw rows in pandas and adds median and 90th-percentile days by claim type.

## Results

$41,224,106 was billed and $25,342,732 collected: a **61.5%** net collection ratio overall.

### By payer

| Payer | Claims | Mean days to pay | Paid > 45 days | Billed $ on paid claims | Yield on paid claims | Net collection | Denied (% of billed $) | Pending (% of billed $) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Medicare FFS | 11,994 | 25.7 | 12.5% | 91.1% | 70.7% | 64.4% | 4.6% | 4.3% |
| Summit PPO | 13,057 | 25.3 | 11.9% | 88.9% | 70.7% | 62.8% | 4.9% | 6.2% |
| Self-pay | 1,913 | 26.4 | 12.7% | 86.6% | 70.5% | 61.1% | 7.3% | 6.1% |
| Medicaid | 6,561 | 25.9 | 12.4% | 85.2% | 70.4% | 60.0% | 7.0% | 7.8% |
| Birch HMO | 6,473 | 25.9 | 12.1% | 77.6% | 70.9% | 55.1% | 12.4% | 10.0% |

Payment speed barely differs: the mean ranges from 25.3 to 26.4 days, and yield on paid claims from 70.4% to 70.9%. Net collection still spans 9.3 points, from 64.4% (Medicare FFS) to 55.1% (Birch HMO). The difference comes from claims that never get paid: Birch HMO has 22.4% of its billed dollars denied or still pending, against 8.9% for Medicare FFS.

### By claim type

| Claim type | Claims | Mean days to pay | Median | 90th percentile | Paid > 45 days | Yield on paid claims | Net collection |
|---|---:|---:|---:|---:|---:|---:|---:|
| Hospital | 2,806 | 31.0 | 24.0 | 59.0 | 18.5% | 70.0% | 60.9% |
| Professional | 37,192 | 25.2 | 19.0 | 49.0 | 11.8% | 75.0% | 64.9% |

Hospital claims take about 6 days longer on average, and 18.5% of them take more than 45 days. Within each claim type, every payer pays at nearly the same yield (69.7–70.2% hospital, 75.0–75.1% professional), so payer differences in net collection come from denials and pending claims, not from lower payment rates.

## Takeaway for a revenue-cycle manager

1. **Work Birch HMO's unpaid claims first.** If its billed dollars reached paid status at Medicare FFS's rate (91.1% instead of 77.6%) at its current 70.9% yield, it would bring in about $641,315 more over the two years.
2. **Do not chase payment speed by payer.** All five payers pay in about 26 days, so follow-up calls based on payer will not change cash timing much. Prioritize by claim type instead: hospital claims have the longer tail (90th percentile 59 days).
3. **Track net collection as two numbers.** Report the share of dollars reaching paid status next to the yield on paid claims, so a drop shows whether to fix denials or contract terms.

## Limits

- The data are synthetic. The generator sets payment yield by claim type and not by payer, so the flat yield across payers is built in.
- There is no allowed amount, so the ratio uses gross charges and is lower than a standard net collection ratio.
- Pending claims near the end of 2025 may still be paid; the pending share overstates final losses.
- No adjustment or write-off detail, so the billed-minus-paid gap cannot be split into contractual and bad-debt parts.
