# Day 028 — Denial rework queue: unpaid denials with recoverable reasons (coding, authorization) vs low-yield reasons

**Date:** 2026-12-19 (America/New_York) · **Skills:** SQL (`CASE` rework groups and priority tiers, conditional `SUM` by age band, window shares with `SUM() OVER`, running cumulative share, `ROW_NUMBER` queue ranking and top-N concentration, joins to the payer dimension), pandas cross-check, Jupyter, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Denied dollars by reason and age, age mix by rework group, priority tiers, and the P1 queue by payer](chart.png)

## Business question

Day 006 showed which payers and reasons drive denials, and Day 007 showed that denied claims are half of old accounts receivable. A denial rework team cannot touch every unpaid denial at once. **Of the unpaid denials, how much sits in reasons that rework can usually recover (coding, authorization), how much sits in low-yield reasons (duplicate, timely filing), and how should the queue be ordered so staff spend their time where payment is most likely?**

**Definitions:**
- **Unpaid denial** = `claim_status = 'denied'`: **3,359** claims, all with `paid_amount = 0` and a denial reason. **Denied dollars** = billed amount on those claims (**$2,680,416.78**).
- **Age** = `ar_days`, days from service date to 2025-12-31.
- **Rework group** by denial reason:
  - **Recoverable** = authorization, coding (a retro-authorization, appeal, or corrected claim can often get these paid).
  - **Review first** = eligibility, medical necessity (sometimes recoverable, but needs a coverage or documentation check before rework).
  - **Low-yield** = duplicate, timely filing (usually reconciled or written off, rarely paid on rework).
- **Illustrative cut-off** = 365 days from service. Denials older than 365 days are treated as past a typical payer window. This is an assumption for ordering the queue, not a payer contract term.
- **Priority tiers:** P1 recoverable, 0–365 days · P2 review first, 0–365 days · P3 recoverable, over 365 days · P4 review first, over 365 days · P5 low-yield, any age.

## Approach

1. Use `fact_claim` and `dim_payer` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). The tables are generic inventions, not Epic's schema.
2. Check the denied claims first: all unpaid, all with a reason, and stored age matching the service date.
3. In [`query.sql`](query.sql), assign each denial a rework group, summarize by reason and group, split each group into age bands (0–90, 91–180, 181–365, over 365), and build the five priority tiers with a cumulative dollar share.
4. Break the P1 queue down by payer and claim type, list the 20 largest P1 claims, and measure how concentrated P1 dollars are in hospital claims.
5. In the notebook, rebuild every table in pandas, confirm **pandas matches SQL**, and draw the chart.

## Results

The check is clean: **39,998** claims, **3,359** denied, all 3,359 unpaid, none without a reason, no reason on a paid or pending claim, and 0 age mismatches.

**Recoverable reasons hold 57.0% of unpaid denial dollars: $1,527,199.70 on 1,742 claims (51.9% of denials).** Low-yield reasons hold **17.8%** ($476,823.53 on 549 claims), and review-first reasons hold 25.2% ($676,393.55 on 1,068 claims).

| Denial reason | Rework group | Denied claims | Share of claims | Denied billed $ | Share of dollars | $ within 365 days | $ over 365 days |
|---|---|---:|---:|---:|---:|---:|---:|
| authorization | Recoverable | 945 | 28.1% | $851,673.58 | 31.8% | $443,668.81 | $408,004.77 |
| coding | Recoverable | 797 | 23.7% | $675,526.12 | 25.2% | $411,246.59 | $264,279.53 |
| eligibility | Review first | 605 | 18.0% | $382,070.69 | 14.3% | $153,194.49 | $228,876.20 |
| medical_necessity | Review first | 463 | 13.8% | $294,322.86 | 11.0% | $155,203.35 | $139,119.51 |
| duplicate | Low-yield | 279 | 8.3% | $252,652.14 | 9.4% | $118,152.65 | $134,499.49 |
| timely_filing | Low-yield | 270 | 8.0% | $224,171.39 | 8.4% | $128,993.36 | $95,178.03 |

**Age is the second filter: 44.0% of recoverable dollars are already over a year old ($672,284.30 on 861 claims).**

| Rework group | Denied claims | Denied billed $ | Share of dollars | Claims within 365 | $ within 365 | Share of group $ within 365 | $ over 365 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Recoverable | 1,742 | $1,527,199.70 | 57.0% | 881 | $854,915.40 | 56.0% | $672,284.30 |
| Review first | 1,068 | $676,393.55 | 25.2% | 542 | $308,397.84 | 45.6% | $367,995.71 |
| Low-yield | 549 | $476,823.53 | 17.8% | 281 | $247,146.01 | 51.8% | $229,677.52 |

**The P1 queue — recoverable reason and 365 days or less — is 881 claims worth $854,915.40, 31.9% of all denied dollars.**

| Tier | Priority tier | Denied claims | Share of claims | Denied billed $ | Share of dollars | Cumulative |
|---|---|---:|---:|---:|---:|---:|
| P1 | Recoverable, 0-365 days | 881 | 26.2% | $854,915.40 | 31.9% | 31.9% |
| P2 | Review first, 0-365 days | 542 | 16.1% | $308,397.84 | 11.5% | 43.4% |
| P3 | Recoverable, over 365 days | 861 | 25.6% | $672,284.30 | 25.1% | 68.5% |
| P4 | Review first, over 365 days | 526 | 15.7% | $367,995.71 | 13.7% | 82.2% |
| P5 | Low-yield, any age | 549 | 16.3% | $476,823.53 | 17.8% | 100.0% |

**Inside P1, a few hospital claims carry most of the money.** Only **59** of the 881 P1 claims are hospital claims, but they hold **$726,857.70, 85.0% of P1 dollars**; the 822 professional claims hold $128,057.70. The **top 20** P1 claims, all hospital claims, are worth **$347,060.75 (40.6% of P1 dollars)**. The largest is a Birch HMO authorization denial for $24,654.17.

**By payer, Birch HMO holds the most P1 dollars ($292,109.61 on 255 claims)**, followed by Medicare FFS ($173,596.50), Medicaid ($168,380.07), Summit PPO ($164,856.53) and Self-pay ($55,972.69). Recoverable reasons are 50.8% to 66.8% of each payer's denied dollars, so the queue logic works the same way at every payer.

## Takeaway for a revenue-cycle manager

1. **Work P1 before anything else, hospital claims first.** 881 recoverable denials within 365 days hold $854,915.40. The 59 hospital claims in that tier carry 85.0% of its dollars, and the top 20 alone carry 40.6%, so a senior biller can clear a large share of the value claim by claim.
2. **Stop spending equal effort on low-yield denials.** Duplicate and timely-filing denials are $476,823.53 (17.8%). Route duplicates to reconciliation against the original claim and review timely-filing denials only for proof of timely submission; do not put them in the same queue as coding and authorization.
3. **Set an aging trigger well before 365 days.** 44.0% of recoverable dollars are already past a year. A weekly report of recoverable denials crossing 180 days would move more of them into the P1 window while an appeal is still possible.
4. **Take P3 to a write-off review.** $672,284.30 of recoverable denials are over 365 days old; decide which still have a contractual appeal path and write off the rest so AR reflects collectible balances.
