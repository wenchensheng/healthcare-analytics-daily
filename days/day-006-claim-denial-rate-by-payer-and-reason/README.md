# Day 006 — Claim denial rate by payer and denial reason

**Date:** 2026-11-30 (America/New_York) · **Skills:** SQL (`CASE` rate logic, window shares with `SUM() OVER`, `RANK`, `MATERIALIZED` CTE join, indirect standardization), pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Denial rate by payer, and denials per 1,000 adjudicated claims by reason for each payer](chart.png)

## Business question

Days 001–005 looked at the front door: who books, who shows up. This day follows the visit to the bill. **Which payers deny the most claims, which denial reasons drive the volume, and does any payer need its own fix, or is the problem the same everywhere and just bigger at some payers?** A revenue-cycle manager uses the answer to decide where denial-prevention work goes first: scheduling and registration, coding and documentation, or billing follow-up, and which payer gets a contract or escalation conversation.

**Definition:** denial rate = denied claims ÷ adjudicated claims (paid + denied). Pending claims are excluded because they have no decision yet, the same way cancellations are excluded from the no-show rate. Denied dollars = billed amount on denied claims (what is at risk before any appeal).

## Approach

1. Use `fact_claim` and `dim_payer` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional), plus `fact_appointment` for the visit modality of professional claims.
2. Check the claim table first (statuses, payer join, reason only on denied claims), then compute the denial rate overall, by claim type, year, payer, and reason in [`query.sql`](query.sql). Group reasons by the team that usually owns the fix: front end (authorization, eligibility), mid cycle (coding, medical necessity), back end (duplicate, timely filing).
3. Cross payer and reason as denials per 1,000 adjudicated claims, measure how much each reason's share of a payer's denials varies, and compare each payer's observed denials with the count expected at the network rate for its claim-type and modality mix (indirect standardization).
4. Recompute the headline rates from raw claim rows in pandas in the notebook as a cross-check, then chart the rate by payer and the reason stack per payer.

## Results

The claim table is clean: **39,998** claims with service dates from 2024-01-01 to 2025-12-31, every claim joins to a payer, every denied claim has a reason, and no paid or pending claim carries one. **2,140** pending claims are excluded, leaving **37,858** adjudicated claims.

**The network denies 8.9% of adjudicated claims: 3,359 denials, $2,680,417 billed (7.0% of billed dollars).** The rate is flat over time (**8.8%** in 2024, **9.0%** in 2025). Professional claims are denied at **9.0%** and hospital claims at **6.9%**, but hospital denials carry **$2,185,377** of the denied dollars because each claim is much larger.

**By payer, the spread is wide:**

| Payer | Adjudicated claims | Denied | Denial rate | Share of claims | Share of denials | Denied billed $ | Observed ÷ expected |
|---|---:|---:|---:|---:|---:|---:|---:|
| Birch HMO | 5,989 | 930 | 15.5% | 15.8% | 27.7% | $828,520 | 1.75 |
| Self-pay | 1,781 | 244 | 13.7% | 4.7% | 7.3% | $127,460 | 1.54 |
| Medicaid | 6,092 | 619 | 10.2% | 16.1% | 18.4% | $508,168 | 1.15 |
| Summit PPO | 12,504 | 868 | 6.9% | 33.0% | 25.8% | $647,063 | 0.78 |
| Medicare FFS | 11,492 | 698 | 6.1% | 30.4% | 20.8% | $569,206 | 0.68 |

Birch HMO denies **2.6×** as often as Medicare FFS and sends **27.7%** of all denials from **15.8%** of claims. Its claim-type and modality mix predicts 530.2 denials; it had 930, about **400** excess denials. (Self-pay is a caveat of the synthetic data: a real self-pay account is not adjudicated by an outside payer, so read that row as a data-model artifact, not a contract question.)

**By reason, authorization leads:**

| Denial reason | Owner group | Denied | Share of denials | Per 1,000 adjudicated | Denied billed $ |
|---|---|---:|---:|---:|---:|
| authorization | front end | 945 | 28.1% | 25.0 | $851,674 |
| coding | mid cycle | 797 | 23.7% | 21.1 | $675,526 |
| eligibility | front end | 605 | 18.0% | 16.0 | $382,071 |
| medical_necessity | mid cycle | 463 | 13.8% | 12.2 | $294,323 |
| duplicate | back end | 279 | 8.3% | 7.4 | $252,652 |
| timely_filing | back end | 270 | 8.0% | 7.1 | $224,171 |

Front-end reasons (authorization + eligibility) are **46.1%** of denials and **46.0%** of denied dollars; mid cycle is **37.5%** and back end **16.3%**.

**The reason mix barely changes by payer.** No reason's share of a payer's denials varies by more than **3.2 points** across the five payers (authorization runs from 26.5% to 29.3%). So Birch HMO does not have a different problem; it has more of every problem: **42.2** authorization denials per 1,000 claims vs **17.8** at Medicare FFS, and **36.9** coding denials vs **14.6**.

**Modality matters at every payer.** Audio-only visits are denied at **14.2%**, against **8.5%** in person and **8.3%** for video; at Birch HMO audio-only reaches **19.7%**.

## Takeaway for a revenue-cycle manager

1. **Start at the front end.** Authorization and eligibility are 46.1% of denials, and authorization is the top reason at every payer. A prior-authorization check and a real-time eligibility check at scheduling and registration reduce denials for all five payers at once, not just one.
2. **Take Birch HMO to a payer review.** It denies 15.5% of claims with the same reason mix as everyone else, about 400 more denials than its claim mix predicts. That pattern points at payer rules (authorization lists, edits) rather than a single internal workflow, so bring the reason-by-reason rates to the payer relations or contracting team.
3. **Audit audio-only billing.** Audio-only claims are denied at 14.2% vs 8.5% in person. Check coverage rules and modifiers for audio-only visits by payer before those claims are submitted.
