# Public data files

## `cms_medicare_telehealth_national.csv`

National rows from the public **CMS Medicare Telehealth Trends** file published by the Centers for Medicare & Medicaid Services:

- Dataset page: https://data.cms.gov/summary-statistics-on-use-and-payments/medicare-medicaid-service-type-reports/medicare-telehealth-trends
- File: `TMEDTREND_PUBLIC_260914.csv` (https://data.cms.gov/sites/default/files/2026-09/TMEDTREND_PUBLIC_260914.csv), SHA-256 `09e80f29d3b5825a88c1d04a2a71681142dadb5f06eb90805e9397afee3f37c0`

**Extract rules** (a plain subset, no recalculation):

- keep rows where `Bene_Geo_Desc` = `National` (annual and quarterly)
- drop suppressed cells (blank counts): the `rurality` = `Unknown` and `race` = `Other/Unknown` rows
- one row per period and breakdown: `dimension` is `all`, `age`, `sex`, `race`, `rurality`, `dual_status` or `entitlement`

| Column | Meaning |
|---|---|
| `period` | Year (`2024`) or quarter (`2024-Q1`) |
| `period_type` | `annual` or `quarter` |
| `year`, `quarter_num` | Year, and quarter number (0 for annual rows) |
| `dimension`, `segment` | Breakdown and its value |
| `eligible_users` | Beneficiaries with at least one service on the CMS telehealth services list, in person or virtual |
| `telehealth_users` | Of those, beneficiaries with at least one telehealth service |
| `pct_telehealth` | `telehealth_users` ÷ `eligible_users`, as a fraction |

The data is aggregate and public, with no patient-level records. CMS works of the U.S. government are public domain. Used by Day 019.
