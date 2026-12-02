# Day 007 — Accounts receivable aging: share of unpaid balances older than 120 days

**Date:** 2026-12-01 (America/New_York) · **Skills:** SQL (`CASE` aging buckets, running share with `SUM() OVER (ORDER BY ...)`, `RANK`, window shares of grouped sums, date-math data check with `julianday`), pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Open AR by aging bucket, split pending vs denied, and share of each payer's open AR older than 120 days](chart.png)

## Business question

Day 006 asked how often payers deny claims. This day asks what is still sitting unpaid. **How much of the open claim balance is older than 120 days, is that old money waiting on payers or waiting on us, and which payers hold the oldest balances?** Aged AR is the money least likely to be collected: payer filing and appeal windows close, and every month adds follow-up cost. A revenue-cycle manager uses the answer to size work queues and decide where follow-up staff go first.

**Definition:** open AR = billed amount still unpaid on 2025-12-31 (the end of the data): every pending claim (no payer decision yet) and every denied claim (no payment, not yet appealed, corrected, or written off). Paid claims carry no balance. Age = days from service date (discharge date for hospital claims) to 2025-12-31. Headline metric: **share of open AR dollars older than 120 days**.

## Approach

1. Use `fact_claim`, `dim_payer`, and `dim_clinic` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional).
2. Check the claim table first: paid claims carry no age, open claims carry no payment, and the stored age matches `julianday('2025-12-31') - julianday(service_date)` on every open claim.
3. In [`query.sql`](query.sql), bucket open balances (0–30, 31–60, 61–90, 91–120, 121–365, over 365 days) with a running cumulative share, then split the over-120 share by claim status, claim type, payer, and site, and sort open AR into four work queues by the next action.
4. Recompute the ages, buckets, and payer shares from raw claim rows in pandas in the notebook as a cross-check, then chart the bucket stack and the payer shares.

## Results

The data check is clean: **39,998** claims with service dates from 2024-01-01 to 2025-12-31; **5,499** are open (pending or denied), no open claim carries a payment, no paid claim carries an age, and the stored age matches the service date on every open claim.

**76.1% of open AR dollars are older than 120 days: $4,088,065 of $5,370,006.** By count it is 4,306 of 5,499 claims (**78.3%**). **44.8%** of the dollars are more than a year old, and the dollar-weighted average age is **336 days**. Open AR is **13.0%** of everything billed in the two years.

| Age bucket | Open claims | Open balance | Pending $ | Denied $ | Share of open $ | Cumulative |
|---|---:|---:|---:|---:|---:|---:|
| 0-30 | 453 | $411,160 | $306,007 | $105,153 | 7.7% | 7.7% |
| 31-60 | 346 | $498,631 | $362,529 | $136,102 | 9.3% | 16.9% |
| 61-90 | 207 | $150,208 | $22,827 | $127,381 | 2.8% | 19.7% |
| 91-120 | 187 | $221,942 | $72,083 | $149,859 | 4.1% | 23.9% |
| 121-365 | 1,735 | $1,683,280 | $791,316 | $891,964 | 31.3% | 55.2% |
| over 365 | 2,571 | $2,404,785 | $1,134,828 | $1,269,958 | 44.8% | 100.0% |

**The old money is half payer, half us.** Pending claims are **50.1%** of open AR and **71.6%** of their dollars are past 120 days ($1,926,143). Denied claims are **49.9%** of open AR and **80.7%** of their dollars are past 120 days ($2,161,922), so unworked denials are **52.9%** of everything over 120 days. Hospital claims are **85.0%** of open dollars (**75.7%** over 120 days); professional claims are smaller but just as old (**78.7%**).

**By payer:**

| Payer | Open claims | Open balance | Over 120 days $ | Share over 120 | Pending share over 120 | Denied share over 120 | Share of all over-120 $ |
|---|---:|---:|---:|---:|---:|---:|---:|
| Medicaid | 1,088 | $1,072,737 | $897,097 | 83.6% | 86.6% | 80.3% | 21.9% |
| Birch HMO | 1,414 | $1,497,693 | $1,219,722 | 81.4% | 79.0% | 83.4% | 29.8% |
| Summit PPO | 1,421 | $1,467,331 | $1,061,346 | 72.3% | 66.0% | 80.4% | 26.0% |
| Self-pay | 376 | $235,116 | $165,383 | 70.3% | 73.8% | 67.4% | 4.0% |
| Medicare FFS | 1,200 | $1,097,129 | $744,517 | 67.9% | 54.5% | 80.3% | 18.2% |

Denials age the same way at every payer (about 80% past 120 days, except Self-pay). The difference is in **pending** claims: at Medicaid and Birch HMO **80.4%** of pending claims (by count) have waited more than 120 days with no decision, against **61.6%** at Medicare FFS and **59.0%** at Summit PPO. Birch HMO alone holds **29.8%** of the over-120 dollars.

By site, the share barely moves: the six primary-care clinics run from **77.0%** (Brookfield Medical Group) to **80.5%** (Oakridge Family Medicine), and Ridgeline Community Hospital is **75.7%**. This is a back-office follow-up problem, not a clinic problem.

**Work queues for the open balance:**

| Queue | Open claims | Open balance | Share of open $ |
|---|---:|---:|---:|
| Current (0–120 days) | 1,193 | $1,281,941 | 23.9% |
| Pending over 120 days: payer follow-up | 1,503 | $1,926,143 | 35.9% |
| Denied 121–365 days: appeal or correct now | 1,148 | $891,964 | 16.6% |
| Denied over 365 days: likely write-off review | 1,655 | $1,269,958 | 23.6% |

(A caveat of the synthetic data: the generator never writes off or recovers a denial, so denied balances pile up for two full years. A real AR ledger would net out adjustments, and its over-120 share would be lower. The ranking of payers and queues is the useful part.)

## Takeaway for a revenue-cycle manager

1. **Work the appealable denials first.** $891,964 in denials is 121–365 days old, often still inside a payer's appeal or corrected-claim window. Route it to the denial team by reason (Day 006 showed authorization and coding lead) before more of it crosses a year.
2. **Escalate stuck pending claims at Medicaid and Birch HMO.** 80.4% of their pending claims have no decision after 120 days. Run a claim-status follow-up on those $1,926,143 pending dollars across all payers, starting with these two, and bring the list to payer relations.
3. **Clear the year-old tail and set a target.** $1,269,958 in denials older than a year should go to a write-off review so the AR report shows money that can still be collected, then track the share of open AR over 120 days monthly by payer.
