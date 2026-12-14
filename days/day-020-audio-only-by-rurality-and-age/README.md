# Day 020 — Audio-only use and in-person versus virtual mix by rurality and age band

**Date:** 2026-12-14 (America/New_York) · **Skills:** SQL (conditional `SUM(CASE …)` / `SUM(boolean)` modality counts, shares of shares, `CASE` grouping of rurality, `COUNT(DISTINCT CASE …)` patient counts, `RANK() OVER` by clinic, `AVG` of a flag for clinic rural mix, concentration shares), Wilson 95% intervals, pandas cross-check, Python, Matplotlib

[query.sql](query.sql) · [analysis notebook](analysis.ipynb) · [chart](chart.png)

![Modality mix by rurality, audio-only share of virtual visits by age band and rurality, and clinics ranked by audio-only share](chart.png)

## Business question

Virtual care is delivered two ways: video and audio-only (phone). Audio-only matters for patients without broadband, a smartphone, or the comfort to use video, and it is often the first thing cut when virtual-care rules change. **Do rural patients and older patients use virtual care as much as everyone else, and when they do, how often is it audio-only?**

**Definitions:** Completed visits only. **Virtual** = modality `video` or `audio`. **Virtual share** = virtual ÷ completed visits. **Audio share of virtual** = audio ÷ (video + audio): of the virtual visits, how many were phone visits. **Rural** = `dim_patient.rural_flag` = 1, where the patient lives, not the clinic's geography.

## Approach

1. Use `fact_appointment`, `dim_patient` and `dim_clinic` in the shared synthetic database [`shared/clinic.db`](../../shared/clinic.db) (Amber Ridge Health — fictional). Check modalities, patient links and the rural flag.
2. In [`query.sql`](query.sql), count in-person, video and audio completed visits and compute the modality mix, the virtual share and the audio share of virtual visits by rurality, age band, rurality × age band, clinic, year and visit type.
3. Measure how concentrated audio-only visits are among rural patients and patients aged 75+.
4. In the notebook, add Wilson 95% intervals for the audio share, rebuild the rurality split in pandas (it matches the SQL) and draw the chart.

## Results

The data is clean: **49,538** appointments, **37,192** completed, **0** unexpected modalities, **0** appointments without a patient, and **0** missing rural flags. **2,125** patients are rural and **5,875** are urban or suburban.

**Across the network, 29.9% of completed visits are virtual** (11,102 of 37,192): 20.4% video and 9.5% audio-only. Audio-only is **31.8%** of virtual visits (3,528 of 11,102).

**Rural and urban patients use virtual care equally often, but rural patients use the phone much more.**

| Patient residence | Completed visits | In person | Video | Audio-only | Virtual share | Audio share of virtual | Patients | Patients with an audio visit |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Urban / suburban | 24,189 | 70.3% | 22.5% | 7.2% | 29.7% | **24.3%** | 5,769 | 1,486 |
| Rural | 13,003 | 69.9% | 16.4% | 13.7% | 30.1% | **45.4%** | 2,119 | 1,166 |

The virtual share is almost the same (30.1% rural vs 29.7%), but audio-only is **45.4%** of rural virtual visits against **24.3%** for urban and suburban patients, 1.9 times as high. **1,166** of 2,119 rural patients with a completed visit (55.0%) had at least one audio-only visit, against 1,486 of 5,769 (25.8%).

**By age, only the oldest group stands out.** The virtual share stays between 29.3% and 30.8% in every age band. The audio share of virtual visits is 28%–31% up to age 74, then jumps to **47.2%** at 75+.

| Age band | Completed visits | In person | Video | Audio-only | Virtual share | Audio share of virtual |
|---|---:|---:|---:|---:|---:|---:|
| 0–17 | 4,561 | 70.1% | 21.3% | 8.7% | 29.9% | 28.9% |
| 18–34 | 5,592 | 69.9% | 21.6% | 8.5% | 30.1% | 28.3% |
| 35–49 | 7,321 | 70.7% | 20.7% | 8.5% | 29.3% | 29.2% |
| 50–64 | 8,269 | 70.3% | 20.7% | 9.0% | 29.7% | 30.3% |
| 65–74 | 6,911 | 70.2% | 20.7% | 9.1% | 29.8% | 30.5% |
| 75+ | 4,538 | 69.2% | 16.2% | 14.5% | 30.8% | **47.2%** |

**Rural and older age add up: rural patients aged 75+ take 66.2% of their virtual visits by phone.**

| Patient residence | Age band | Completed visits | Virtual visits | Audio-only | Virtual share | Audio share of virtual | Wilson 95% interval |
|---|---|---:|---:|---:|---:|---:|---|
| Urban / suburban | 0–17 | 2,966 | 884 | 202 | 29.8% | 22.9% | 20.2%–25.7% |
| Urban / suburban | 18–34 | 3,726 | 1,117 | 236 | 30.0% | 21.1% | 18.8%–23.6% |
| Urban / suburban | 35–49 | 4,633 | 1,357 | 296 | 29.3% | 21.8% | 19.7%–24.1% |
| Urban / suburban | 50–64 | 5,352 | 1,556 | 349 | 29.1% | 22.4% | 20.4%–24.6% |
| Urban / suburban | 65–74 | 4,524 | 1,348 | 320 | 29.8% | 23.7% | 21.5%–26.1% |
| Urban / suburban | 75+ | 2,988 | 925 | 347 | 31.0% | 37.5% | 34.5%–40.7% |
| Rural | 0–17 | 1,595 | 481 | 193 | 30.2% | 40.1% | 35.8%–44.6% |
| Rural | 18–34 | 1,866 | 565 | 240 | 30.3% | 42.5% | 38.5%–46.6% |
| Rural | 35–49 | 2,688 | 787 | 329 | 29.3% | 41.8% | 38.4%–45.3% |
| Rural | 50–64 | 2,917 | 897 | 395 | 30.8% | 44.0% | 40.8%–47.3% |
| Rural | 65–74 | 2,387 | 714 | 309 | 29.9% | 43.3% | 39.7%–46.9% |
| Rural | 75+ | 1,550 | 471 | 312 | 30.4% | **66.2%** | 61.9%–70.4% |

Every rural age band's interval sits above every urban/suburban band except urban 75+, and rural 75+ (61.9%–70.4%) is clear of every other group.

**The pattern holds across clinics, years and visit types.**

| Clinic | Geography | Completed visits | Rural patients' visits | Virtual share | Audio share of virtual | Rank |
|---|---|---:|---:|---:|---:|---:|
| C06 Pine Ridge Clinic | Rural | 5,865 | 91.2% | 29.8% | 44.9% | 1 |
| C03 Cedar Hollow Clinic | Rural | 6,057 | 90.9% | 29.5% | 42.7% | 2 |
| C04 Lakeside Family Practice | Suburban | 6,502 | 9.6% | 28.8% | 27.5% | 3 |
| C02 Oakridge Family Medicine | Suburban | 6,438 | 7.8% | 29.1% | 26.4% | 4 |
| C05 Brookfield Medical Group | Urban | 5,574 | 8.4% | 32.5% | 25.5% | 5 |
| C01 Maple Street Primary Care | Urban | 6,756 | 8.2% | 29.8% | 25.3% | 6 |

- By year, the rural audio share was 45.6% in 2024 and 45.3% in 2025; the urban/suburban share was 25.6% and 23.3%.
- By visit type, the rural audio share stays between 44.0% (acute) and 47.0% (preventive), and the urban/suburban share between 24.0% and 26.7%.

**Audio-only visits are concentrated in these groups.** Rural patients account for **50.4%** of all audio-only visits (1,778 of 3,528) but only 35.0% of completed visits. Patients who are rural or aged 75+ account for **60.2%** of audio-only visits but 43.0% of completed visits.

(Caveat: the data is synthetic. The generator makes audio-only more likely for rural patients and for patients aged 75+, so these gaps are built in. The method — splitting virtual care into video and audio, and comparing shares of shares — carries over to real scheduling data.)

## Takeaway for a primary-care operations or virtual-care manager

1. **Don't read "virtual share" alone.** Rural and urban patients are equally virtual (about 30%), but rural virtual care is mostly phone-based for the oldest patients. A video-first virtual program would miss how rural patients actually connect.
2. **Protect audio-only slots at C03 Cedar Hollow and C06 Pine Ridge**, where 42.7%–44.9% of virtual visits are audio-only, and for rural patients aged 75+, where it is 66.2%. Keep phone visits bookable in the scheduling templates and in reminder scripts.
3. **Watch policy changes that affect audio-only coverage.** Rural patients and patients 75+ make up 60.2% of audio-only visits; if audio-only becomes harder to bill or offer, these are the patients whose access changes first.
