from __future__ import annotations

from pathlib import Path

import math
import pandas as pd
import pytest

from shared.sqlutil import run_sql_file, split_named_queries


def _result_map(sql_path: Path, db_path: Path) -> dict[str, pd.DataFrame]:
    out = {}
    for name, cols, rows in run_sql_file(sql_path, db_path):
        out[name] = pd.DataFrame(rows, columns=cols)
    return out


def test_every_day_has_required_files(day_dirs: list[Path]) -> None:
    assert day_dirs, "Expected at least one day folder"
    for day in day_dirs:
        assert (day / "README.md").exists(), f"{day.name} missing README.md"
        assert (day / "query.sql").exists(), f"{day.name} missing query.sql"
        sql = (day / "query.sql").read_text(encoding="utf-8")
        assert split_named_queries(sql), f"{day.name} query.sql has no runnable statements"


def test_every_day_sql_runs(day_dirs: list[Path], db_path: Path) -> None:
    for day in day_dirs:
        results = run_sql_file(day / "query.sql", db_path)
        assert results, f"{day.name}: no query results"
        for name, cols, rows in results:
            assert name, "query is missing a name"
            assert cols, f"{day.name}/{name} returned no columns"


def test_day001_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-001-monthly-no-show-by-visit-type"
    r = _result_map(day / "query.sql", db_path)

    overall = r["overall"].iloc[0]
    assert int(overall["eligible_visits"]) == 45090
    assert int(overall["no_shows"]) == 7898
    assert float(overall["no_show_rate_pct"]) == 17.5
    assert int(r["cancelled_excluded"].iloc[0]["cancelled_visits"]) == 4448

    by_year = r["by_year"].set_index("year")["no_show_rate_pct"].astype(float)
    assert by_year.loc["2024"] == 18.1
    assert by_year.loc["2025"] == 17.0

    by_type = r["by_visit_type"].set_index("visit_type")["no_show_rate_pct"].astype(float)
    assert by_type.loc["new_patient"] == 24.1
    assert by_type.loc["preventive"] == 20.8
    assert by_type.loc["chronic_followup"] == 17.4
    assert by_type.loc["acute"] == 12.5

    by_mod = r["by_modality"].set_index("modality")["no_show_rate_pct"].astype(float)
    assert by_mod.loc["in_person"] == 20.2
    assert by_mod.loc["video"] == 11.1
    assert by_mod.loc["audio"] == 8.8

    groups = r["c05_vs_peers"].set_index("clinic_group")["no_show_rate_pct"].astype(float)
    assert groups.loc["C05 Brookfield"] == 25.7
    assert groups.loc["Peer clinics"] == 15.9

    monthly = r["monthly_overall"].set_index("year_month")
    assert float(monthly.loc["2024-03", "ma3_rate_pct"]) == 18.8
    assert float(monthly.loc["2025-12", "ma3_rate_pct"]) == 16.9
    assert float(monthly.loc["2025-08", "no_show_rate_pct"]) == 15.1
    assert len(monthly) == 24

    vshare = r["virtual_share_by_year"].set_index("year")["virtual_share_pct"].astype(float)
    assert vshare.loc["2024"] == 27.9
    assert vshare.loc["2025"] == 31.8


def test_day001_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-001-monthly-no-show-by-visit-type"
    readme = (day / "README.md").read_text(encoding="utf-8")
    # Key figures that a reader would check against the queries.
    required = [
        "17.5%",
        "45,090",
        "7,898",
        "4,448",
        "18.1%",
        "17.0%",
        "24.1%",
        "20.8%",
        "17.4%",
        "12.5%",
        "20.2%",
        "11.1%",
        "8.8%",
        "25.7%",
        "15.9%",
        "27.9%",
        "31.8%",
        "18.8%",
        "16.9%",
        "15.1%",
        "16.2 days",
        "54.0%",
        "21.1%",
        "10.8%",
    ]
    missing = [item for item in required if item not in readme]
    assert not missing, f"Day 001 README is missing numbers: {missing}"


def test_day001_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / "day-001-monthly-no-show-by-visit-type" / "chart.png"
    # run_all.py writes the chart; this test allows the collection to happen
    # before that, but fails if the suite is run after a full build without it.
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day001_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / "day-001-monthly-no-show-by-visit-type" / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 001 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 001 notebook"


def test_template_exists(repo_root: Path) -> None:
    tmpl = repo_root / "days" / "_template"
    for name in ("README.md", "query.sql", "analysis.ipynb"):
        assert (tmpl / name).exists(), f"template missing {name}"


def test_backlog_has_forty_five_topics(repo_root: Path) -> None:
    text = (repo_root / "BACKLOG.md").read_text(encoding="utf-8")
    items = [line for line in text.splitlines() if line.startswith("- [")]
    assert len(items) == 45, f"BACKLOG.md should list 45 days, found {len(items)}"
    assert items[0].startswith("- [x]"), "Day 001 should be checked off"
    assert items[1].startswith("- [x]"), "Day 002 should be checked off"
    assert items[2].startswith("- [x]"), "Day 003 should be checked off"
    assert items[3].startswith("- [x]"), "Day 004 should be checked off"
    assert items[4].startswith("- [x]"), "Day 005 should be checked off"
    assert items[5].startswith("- [x]"), "Day 006 should be checked off"
    assert items[6].startswith("- [x]"), "Day 007 should be checked off"
    assert items[7].startswith("- [x]"), "Day 008 should be checked off"
    assert items[8].startswith("- [x]"), "Day 009 should be checked off"
    assert items[9].startswith("- [x]"), "Day 010 should be checked off"
    assert items[10].startswith("- [x]"), "Day 011 should be checked off"
    assert items[11].startswith("- [x]"), "Day 012 should be checked off"
    assert items[12].startswith("- [x]"), "Day 013 should be checked off"
    assert items[13].startswith("- [x]"), "Day 014 should be checked off"
    assert items[14].startswith("- [x]"), "Day 015 should be checked off"
    assert items[15].startswith("- [x]"), "Day 016 should be checked off"
    assert items[16].startswith("- [x]"), "Day 017 should be checked off"
    assert items[17].startswith("- [x]"), "Day 018 should be checked off"
    assert items[18].startswith("- [x]"), "Day 019 should be checked off"
    assert items[19].startswith("- [x]"), "Day 020 should be checked off"
    assert items[20].startswith("- [x]"), "Day 021 should be checked off"
    assert items[21].startswith("- [x]"), "Day 022 should be checked off"
    assert items[22].startswith("- [x]"), "Day 023 should be checked off"
    assert items[23].startswith("- [x]"), "Day 024 should be checked off"
    assert items[24].startswith("- [x]"), "Day 025 should be checked off"
    assert items[25].startswith("- [x]"), "Day 026 should be checked off"
    assert all(items[i].startswith("- [x]") for i in range(39)), "Days 001-039 should be checked off"
    assert sum(1 for line in items if line.startswith("- [ ]")) == 6
    assert "Days 001–039 are done" in text


def test_every_day_is_indexed_in_root_readme(repo_root: Path, day_dirs: list[Path]) -> None:
    readme = (repo_root / "README.md").read_text(encoding="utf-8")
    missing = [d.name for d in day_dirs if f"(days/{d.name}/)" not in readme]
    assert not missing, f"Day folders missing from the root README index: {missing}"


DAY002 = "day-002-long-lead-bookings-by-clinic-modality"


def test_day002_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY002
    r = _result_map(day / "query.sql", db_path)

    overall = r["overall"].iloc[0]
    assert int(overall["scheduled_visits"]) == 49538
    assert int(overall["booked_over_14_days"]) == 14909
    assert float(overall["pct_over_14_days"]) == 30.1
    assert float(overall["avg_lead_days"]) == 10.5

    check = r["lead_days_check"].iloc[0]
    assert int(check["mismatched_rows"]) == 0
    assert int(check["booked_after_visit"]) == 0
    assert int(check["max_lead_days"]) == 47

    by_mod = r["by_modality"].set_index("modality")
    assert float(by_mod.loc["in_person", "pct_over_14_days"]) == 40.2
    assert float(by_mod.loc["video", "pct_over_14_days"]) == 3.5
    assert float(by_mod.loc["audio", "pct_over_14_days"]) == 2.2
    assert int(by_mod["scheduled_visits"].sum()) == 49538

    pct = r["lead_percentiles_by_modality"].set_index("modality")
    assert int(pct.loc["in_person", "median_lead_days"]) == 12
    assert int(pct.loc["in_person", "p90_lead_days"]) == 23

    by_clinic = r["by_clinic"].set_index("clinic_id")["pct_over_14_days"].astype(float)
    assert by_clinic.loc["C05"] == 65.5
    assert by_clinic.idxmax() == "C05"
    assert len(by_clinic) == 6

    cm = r["clinic_by_modality"]
    assert len(cm) == 18
    peers_virtual = cm[(cm["clinic_id"] != "C05") & (cm["modality"] != "in_person")]
    assert int(peers_virtual["booked_over_14_days"].sum()) == 0
    c05 = cm[cm["clinic_id"] == "C05"].set_index("modality")["pct_over_14_days"].astype(float)
    assert c05.loc["in_person"] == 84.2
    assert c05.loc["video"] == 18.8
    assert c05.loc["audio"] == 15.3

    groups = r["in_person_c05_vs_peers"].set_index("clinic_group")
    assert float(groups.loc["C05 Brookfield", "pct_over_14_days"]) == 84.2
    assert float(groups.loc["Peer clinics", "pct_over_14_days"]) == 31.5
    assert float(groups.loc["C05 Brookfield", "avg_lead_days"]) == 22.9
    assert float(groups.loc["Peer clinics", "avg_lead_days"]) == 10.4

    vt = r["in_person_c05_vs_peers_by_visit_type"].set_index(["visit_type", "clinic_group"])
    assert float(vt.loc[("acute", "C05 Brookfield"), "pct_over_14_days"]) == 49.8
    assert float(vt.loc[("acute", "Peer clinics"), "pct_over_14_days"]) == 0.0

    ns = r["in_person_no_show_by_booking_window"].set_index("booking_window")["no_show_rate_pct"].astype(float)
    assert ns.loc["over_14_days"] == 25.8
    assert ns.loc["14_days_or_less"] == 16.5

    bands = r["lead_band_by_modality"]
    for mod, share in bands.groupby("modality")["pct_of_modality"].sum().items():
        assert abs(float(share) - 100.0) < 0.3, f"{mod} lead bands should sum to ~100%"


def test_day002_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY002
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    overall = r["overall"].iloc[0]
    required = [
        f"{int(overall['scheduled_visits']):,}",
        f"{int(overall['booked_over_14_days']):,}",
        pct(overall["pct_over_14_days"]),
        f"{float(overall['avg_lead_days']):.1f} days",
    ]
    pcts = r["lead_percentiles_by_modality"].set_index("modality")
    for _, row in r["by_modality"].iterrows():
        required += [
            f"{int(row['scheduled_visits']):,}",
            f"{int(row['booked_over_14_days']):,}",
            pct(row["pct_over_14_days"]),
            f"{float(row['avg_lead_days']):.1f} days",
            f"{int(pcts.loc[row['modality'], 'median_lead_days'])} days",
            f"{int(pcts.loc[row['modality'], 'p90_lead_days'])} days",
        ]
    for _, row in r["by_clinic"].iterrows():
        required += [f"{int(row['scheduled_visits']):,}", pct(row["pct_over_14_days"])]
    required += [pct(v) for v in r["clinic_by_modality"]["pct_over_14_days"]]
    for _, row in r["in_person_c05_vs_peers"].iterrows():
        required += [pct(row["pct_over_14_days"]), f"{float(row['avg_lead_days']):.1f} days"]
    yr = r["by_year_modality"].query("modality == 'in_person'")
    required += [pct(v) for v in yr["pct_over_14_days"]]
    vt = r["in_person_c05_vs_peers_by_visit_type"].query("visit_type == 'acute'")
    required += [pct(v) for v in vt["pct_over_14_days"]]
    required += [pct(v) for v in r["in_person_no_show_by_booking_window"]["no_show_rate_pct"]]

    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 002 README is missing numbers: {missing}"


def test_day002_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY002 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day002_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY002 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 002 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 002 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 002 notebook has error outputs"


DAY003 = "day-003-no-show-by-lead-time-and-payer"


def test_day003_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY003
    r = _result_map(day / "query.sql", db_path)

    check = r["payer_join_check"].iloc[0]
    assert int(check["scheduled_visits"]) == 49538
    assert int(check["no_patient_match"]) == 0
    assert int(check["no_payer_match"]) == 0
    assert int(check["duplicate_patients"]) == 0

    overall = r["overall"].iloc[0]
    assert int(overall["eligible_visits"]) == 45090
    assert int(overall["no_shows"]) == 7898
    assert float(overall["no_show_rate_pct"]) == 17.5

    band = r["by_lead_band"].set_index("lead_band")
    assert len(band) == 5
    assert int(band["eligible_visits"].sum()) == 45090
    assert int(band["no_shows"].sum()) == 7898
    assert abs(float(band["pct_of_eligible"].sum()) - 100.0) < 0.3
    rates = band["no_show_rate_pct"].astype(float)
    assert rates.loc["1: 0-3 days"] == 10.6
    assert rates.loc["2: 4-7 days"] == 13.0
    assert rates.loc["3: 8-14 days"] == 18.4
    assert rates.loc["4: 15-28 days"] == 24.5
    assert rates.loc["5: 29+ days"] == 34.6
    assert rates.is_monotonic_increasing, "no-show rate should rise with lead time"

    ip = r["in_person_by_lead_band"].set_index("lead_band")["no_show_rate_pct"].astype(float)
    assert ip.loc["1: 0-3 days"] == 12.5
    assert ip.loc["5: 29+ days"] == 34.6
    assert ip.is_monotonic_increasing

    payer = r["by_payer"].set_index("payer_name")
    assert len(payer) == 5
    assert int(payer["eligible_visits"].sum()) == 45090
    assert float(payer.loc["Medicaid", "no_show_rate_pct"]) == 20.7
    assert float(payer.loc["Self-pay", "no_show_rate_pct"]) == 19.7
    assert float(payer.loc["Birch HMO", "no_show_rate_pct"]) == 18.6
    assert float(payer.loc["Summit PPO", "no_show_rate_pct"]) == 17.2
    assert float(payer.loc["Medicare FFS", "no_show_rate_pct"]) == 15.1
    # Lead-time mix is nearly identical across payers.
    assert float(payer["pct_over_14_days"].max() - payer["pct_over_14_days"].min()) < 2.5

    pb = r["payer_by_lead_band"]
    assert len(pb) == 25
    assert int(pb["eligible_visits"].sum()) == 45090
    cell = pb.set_index(["payer_name", "lead_band"])
    assert float(cell.loc[("Medicaid", "4: 15-28 days"), "no_show_rate_pct"]) == 28.4
    for name, grp in pb.groupby("payer_name"):
        assert grp.sort_values("lead_band")["no_show_rate_pct"].is_monotonic_increasing, name

    spread = r["payer_spread_by_lead_band"].set_index("lead_band")["spread_pp"].astype(float)
    assert spread.min() == 5.0
    assert spread.max() == 6.5

    oe = r["payer_observed_vs_expected"].set_index("payer_name")
    assert float(oe.loc["Medicaid", "observed_to_expected"]) == 1.18
    assert float(oe.loc["Medicare FFS", "observed_to_expected"]) == 0.86
    assert int(oe["observed_no_shows"].sum()) == 7898
    assert abs(float(oe["expected_no_shows"].sum()) - 7898) < 1.0


def test_day003_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY003
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    check = r["payer_join_check"].iloc[0]
    overall = r["overall"].iloc[0]
    required = [
        f"{int(check['scheduled_visits']):,}",
        f"{int(overall['eligible_visits']):,}",
        f"{int(overall['no_shows']):,}",
        pct(overall["no_show_rate_pct"]),
    ]
    for _, row in r["by_lead_band"].iterrows():
        required += [
            f"{int(row['eligible_visits']):,}",
            f"{int(row['no_shows']):,}",
            pct(row["no_show_rate_pct"]),
            pct(row["pct_of_eligible"]),
        ]
    required += [pct(v) for v in r["in_person_by_lead_band"]["no_show_rate_pct"]]
    payer = r["by_payer"]
    for _, row in payer.iterrows():
        required += [
            row["payer_name"],
            f"{int(row['eligible_visits']):,}",
            f"{int(row['no_shows']):,}",
            pct(row["no_show_rate_pct"]),
            f"{float(row['avg_lead_days']):.1f} days",
            pct(row["pct_over_14_days"]),
        ]
    for _, row in r["payer_observed_vs_expected"].iterrows():
        required += [
            f"{float(row['observed_to_expected']):.2f}",
            f"{int(row['observed_no_shows']):,}",
        ]
    oe = r["payer_observed_vs_expected"].set_index("payer_name")
    required += [
        f"{float(oe.loc['Medicaid', 'expected_no_shows']):,.1f}",
        f"{float(oe.loc['Medicare FFS', 'expected_no_shows']):,.1f}",
    ]
    for _, row in r["payer_spread_by_lead_band"].iterrows():
        required += [
            pct(row["lowest_rate_pct"]),
            pct(row["highest_rate_pct"]),
            f"{float(row['spread_pp']):.1f} pts",
        ]
    pb = r["payer_by_lead_band"].set_index(["payer_name", "lead_band"])
    required += [
        pct(pb.loc[("Medicaid", "4: 15-28 days"), "no_show_rate_pct"]),
        pct(pb.loc[("Self-pay", "4: 15-28 days"), "no_show_rate_pct"]),
        f"{int(pb.loc[('Medicaid', '4: 15-28 days'), 'eligible_visits']):,} visits",
    ]
    # Derived gaps quoted in the text.
    rates = payer.set_index("payer_name")["no_show_rate_pct"].astype(float)
    band = r["by_lead_band"].set_index("lead_band")["no_show_rate_pct"].astype(float)
    required += [
        f"{rates.loc['Medicaid'] - rates.loc['Medicare FFS']:.1f}-point gap",
        f"{band.iloc[-1] - band.iloc[0]:.1f}-point climb",
        f"{float(payer['avg_lead_days'].min()):.1f}–{float(payer['avg_lead_days'].max()):.1f} days",
        f"{pct(payer['pct_over_14_days'].min())}–{pct(payer['pct_over_14_days'].max())}",
    ]

    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 003 README is missing numbers: {missing}"


def test_day003_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY003 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day003_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY003 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 003 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 003 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 003 notebook has error outputs"


DAY004 = "day-004-clinic-no-show-outlier-z-score"


def test_day004_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY004
    r = _result_map(day / "query.sql", db_path)

    check = r["clinic_month_check"].iloc[0]
    assert int(check["clinics"]) == 6
    assert int(check["months"]) == 24
    assert int(check["clinic_months"]) == 144
    assert int(check["null_clinic_visits"]) == 0
    assert int(check["unmatched_clinic_visits"]) == 0

    overall = r["overall"].iloc[0]
    assert int(overall["eligible_visits"]) == 45090
    assert int(overall["no_shows"]) == 7898
    assert float(overall["no_show_rate_pct"]) == 17.5

    clinic = r["by_clinic"].set_index("clinic_id")
    assert len(clinic) == 6
    assert int(clinic["eligible_visits"].sum()) == 45090
    assert int(clinic["no_shows"].sum()) == 7898
    assert int(clinic.loc["C05", "rate_rank"]) == 1
    assert float(clinic.loc["C05", "no_show_rate_pct"]) == 25.7
    assert float(clinic.loc["C05", "gap_vs_network_pp"]) == 8.2
    assert float(clinic.loc["C05", "gap_vs_peers_pp"]) == 9.8

    cm = r["clinic_monthly"]
    assert len(cm) == 144
    assert int(cm["eligible_visits"].sum()) == 45090
    assert int(cm["no_shows"].sum()) == 7898
    # Monthly ranks are a full permutation of 1..6 within each month.
    for month, grp in cm.groupby("year_month"):
        assert sorted(grp["rank_in_month"]) == [1, 2, 3, 4, 5, 6], month
    # Recompute the z-scores independently from the raw counts.
    net = cm.groupby("year_month")[["eligible_visits", "no_shows"]].transform("sum")
    p = cm["no_shows"] / cm["eligible_visits"]
    p_net = net["no_shows"] / net["eligible_visits"]
    peer_n = net["eligible_visits"] - cm["eligible_visits"]
    p_peer = (net["no_shows"] - cm["no_shows"]) / peer_n
    z = (p - p_peer) / (p_net * (1 - p_net) * (1 / cm["eligible_visits"] + 1 / peer_n)) ** 0.5
    assert float((z - cm["z_vs_peers"].astype(float)).abs().max()) <= 0.006

    sc = r["clinic_scorecard"].set_index("clinic_id")
    assert sc.index[0] == "C05"
    c05 = sc.loc["C05"]
    assert int(c05["months"]) == 24
    assert int(c05["months_above_network"]) == 24
    assert int(c05["months_z_ge_2"]) == 24
    assert int(c05["months_ranked_first"]) == 24
    assert int(c05["longest_run_above"]) == 24
    assert float(c05["min_z"]) == 2.03
    assert float(c05["mean_z"]) == 4.19
    assert float(c05["max_z"]) == 6.01
    others = sc.drop(index="C05")
    assert int(others["months_z_ge_2"].sum()) == 0
    assert int(others["months_ranked_first"].sum()) == 0
    assert float(others["max_z"].max()) == 1.51
    # The streak can never exceed the months above network.
    assert (sc["longest_run_above"] <= sc["months_above_network"]).all()

    yr = r["clinic_by_year"].set_index(["clinic_id", "year"])
    assert float(yr.loc[("C05", "2024"), "no_show_rate_pct"]) == 26.5
    assert float(yr.loc[("C05", "2025"), "no_show_rate_pct"]) == 25.0
    assert float(yr.loc[("C05", "2025"), "gap_vs_peers_pp"]) == 9.6

    oe = r["clinic_observed_vs_expected"].set_index("clinic_id")
    assert oe.index[0] == "C05"
    assert float(oe.loc["C05", "observed_to_expected"]) == 1.14
    assert float(oe.loc["C05", "expected_rate_pct"]) == 22.6
    assert int(oe["observed_no_shows"].sum()) == 7898
    assert abs(float(oe["expected_no_shows"].sum()) - 7898) < 1.0
    assert float(oe.drop(index="C05")["observed_to_expected"].max()) < 1.0


def test_day004_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY004
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def pts(v) -> str:
        return f"{float(v):+.1f} pts".replace("+-", "-")

    check = r["clinic_month_check"].iloc[0]
    overall = r["overall"].iloc[0]
    required = [
        f"**{int(check['clinics'])}** clinics",
        f"**{int(check['months'])}** months",
        f"**{int(check['clinic_months'])}** clinic-months",
        f"{int(check['min_visits_per_clinic_month'])}–{int(check['max_visits_per_clinic_month'])} eligible visits",
        f"{int(overall['eligible_visits']):,}",
        f"{int(overall['no_shows']):,}",
        pct(overall["no_show_rate_pct"]),
    ]
    for _, row in r["by_clinic"].iterrows():
        required += [
            f"| {int(row['rate_rank'])} | {row['clinic_id']} {row['clinic_name']} | "
            f"{int(row['eligible_visits']):,} | {int(row['no_shows']):,} | **{pct(row['no_show_rate_pct'])}** | "
            f"{pts(row['gap_vs_network_pp'])} | {pts(row['gap_vs_peers_pp'])} |"
        ]
    for _, row in r["clinic_scorecard"].iterrows():
        required += [
            f"{int(row['months_above_network'])} of {int(row['months'])}",
            f"| {int(row['months_z_le_neg2'])} | {int(row['months_ranked_first'])} | {int(row['longest_run_above'])} | "
            f"{float(row['min_gap_pp']):+.1f} to {pts(row['max_gap_pp'])} |",
            f"{float(row['mean_z']):.2f}",
        ]
    sc = r["clinic_scorecard"].set_index("clinic_id")
    required += [
        f"**{float(sc.loc['C05', 'min_z']):.2f}**",
        f"**{float(sc.loc['C05', 'max_z']):.2f}**",
        f"**{float(sc.drop(index='C05')['max_z'].max()):.2f}**",
    ]
    cm = r["clinic_monthly"]
    c05 = cm[cm["clinic_id"] == "C05"]
    others = cm[cm["clinic_id"] != "C05"]
    best = c05.loc[c05["no_show_rate_pct"].idxmin()]
    worst_z = c05.loc[c05["z_vs_peers"].idxmax()]
    required += [
        f"best month at **{pct(best['no_show_rate_pct'])}**",
        f"{pct(worst_z['no_show_rate_pct'])} against a {pct(worst_z['network_rate_pct'])} network",
        f"higher than {int((others['no_show_rate_pct'] < best['no_show_rate_pct']).sum())} of the {len(others)} clinic-months",
    ]
    yr = r["clinic_by_year"].set_index(["clinic_id", "year"])
    required += [
        f"**{pct(yr.loc[('C05', '2024'), 'no_show_rate_pct'])}** in 2024",
        f"**{pct(yr.loc[('C05', '2025'), 'no_show_rate_pct'])}** in 2025",
        f"**{float(yr.loc[('C05', '2025'), 'gap_vs_peers_pp']):.1f}** points above its peers in 2025",
        f"**{float(yr.loc[('C05', '2024'), 'gap_vs_peers_pp']):.1f}** in 2024",
    ]
    oe = r["clinic_observed_vs_expected"].set_index("clinic_id")
    o5 = oe.loc["C05"]
    rest = oe.drop(index="C05")["observed_to_expected"].astype(float)
    net_rate = float(overall["no_show_rate_pct"])
    required += [
        f"**{float(o5['expected_no_shows']):,.1f}**",
        f"**{pct(o5['expected_rate_pct'])}**",
        f"**{int(o5['observed_no_shows']):,}**",
        f"**{float(o5['observed_to_expected']):.2f}**",
        f"**{rest.min():.2f}** and **{rest.max():.2f}**",
        f"{float(o5['expected_rate_pct']) - net_rate:.1f} of C05's "
        f"{float(o5['observed_rate_pct']) - net_rate:.1f}-point gap",
    ]

    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 004 README is missing numbers: {missing}"


def test_day004_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY004 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day004_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY004 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 004 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 004 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 004 notebook has error outputs"


DAY005 = "day-005-appointment-extract-data-quality-audit"


def test_day005_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY005
    r = _result_map(day / "query.sql", db_path)

    prof = r["extract_profile"].iloc[0]
    assert int(prof["extract_rows"]) == 8120
    assert int(prof["distinct_appointments"]) == 8000
    assert int(prof["extra_rows_from_duplicates"]) == 120
    assert int(prof["distinct_status_labels"]) == 6
    assert int(prof["distinct_modality_labels"]) == 6

    cs = r["check_summary"].set_index("check_name")
    flagged = cs["rows_flagged"].astype(int)
    assert flagged.loc["duplicate_copy"] == 120
    assert flagged.loc["null_clinic"] == 80
    assert flagged.loc["reversed_dates"] == 78
    assert flagged.loc["out_of_window_visit"] == 41
    assert flagged.loc["nonstandard_status"] == 60
    assert flagged.loc["nonstandard_modality"] == 60
    assert flagged.loc["lead_days_mismatch"] == 118
    assert flagged.loc["any_check_1_to_6"] == 429
    assert float(cs.loc["any_check_1_to_6", "pct_of_rows"]) == 5.3

    dpr = r["defects_per_row"].set_index("defects")["extract_rows"].astype(int)
    assert int(dpr.sum()) == 8120
    assert int(dpr.drop(index=0).sum()) == flagged.loc["any_check_1_to_6"]

    dup = r["duplicate_detail"].set_index("duplicate_kind")
    assert int(dup["extra_rows"].sum()) == 120
    assert int(dup.loc["identical copies", "appointment_ids"]) == 114
    assert int(dup.loc["copies disagree", "appointment_ids"]) == 6

    lm = r["label_map"]
    assert lm["standard_label"].notna().all(), "every raw label must map to a standard code"
    variants = lm[lm["is_variant"] == 1].groupby("field")["extract_rows"].sum()
    assert int(variants.loc["status"]) == flagged.loc["nonstandard_status"]
    assert int(variants.loc["modality"]) == flagged.loc["nonstandard_modality"]
    assert int(lm.groupby("field")["extract_rows"].sum().loc["status"]) == 8120

    nc = r["null_clinic_recovery"]
    assert int(nc["null_clinic_rows"].sum()) == 80
    assert nc["recovered_clinic_id"].notna().all()
    assert (nc["rule_agreement_on_nonnull_rows_pct"].astype(float) == 100.0).all()

    rec = r["source_reconciliation"].set_index("field")
    assert int(rec.loc["any field", "mismatches_raw"]) == 309
    assert int(rec["mismatches_after_cleaning"].sum()) == 0
    assert int(rec.loc["any field", "quarantined_rows"]) == 40

    qr = r["quarantine_review"].iloc[0]
    assert qr["raw_visit_date"] == "2026-03-15"
    assert int(qr["quarantined_rows"]) == 40
    assert int(qr["proposal_matches_source"]) == 40

    k = r["kpi_impact"].set_index("version")
    assert int(k.loc["raw extract", "eligible_visits"]) == 7356
    assert int(k.loc["trusted source", "eligible_visits"]) == 7297
    assert int(k.loc["raw extract", "visit_months"]) == 26
    assert int(k.loc["trusted source", "visit_months"]) == 24
    assert int(k.loc["raw extract", "rows_without_clinic"]) == 80
    assert (k["no_show_rate_pct"].astype(float) == 17.1).all()
    cols = ["rows_used", "eligible_visits", "no_shows", "completed_in_person", "completed_virtual",
            "rows_without_clinic", "visit_months"]
    # With the lead-day repair, the cleaned extract matches the source on every KPI.
    assert (k.loc["cleaned + lead-day repair", cols] == k.loc["trusted source", cols]).all()


def test_day005_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY005
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    prof = r["extract_profile"].iloc[0]
    cs = r["check_summary"].set_index("check_name")
    anyc = cs.loc["any_check_1_to_6"]
    required = [
        f"**{int(prof['extract_rows']):,}** rows",
        f"**{int(prof['distinct_appointments']):,}** distinct appointment IDs",
        f"from {prof['min_visit_date']} to {prof['max_visit_date']}",
        f"**{int(anyc['rows_flagged'])} of {int(prof['extract_rows']):,} rows ({pct(anyc['pct_of_rows'])})",
    ]
    labels = {
        "duplicate_copy": "Duplicate appointment ID (extra copy)",
        "null_clinic": "Null clinic ID",
        "reversed_dates": "Visit date before booked date",
        "out_of_window_visit": "Visit date outside 2024–2025",
        "nonstandard_status": "Non-standard status label",
        "nonstandard_modality": "Non-standard modality label",
        "lead_days_mismatch": "`lead_days` ≠ visit − booked (cross-check)",
    }
    for name, label in labels.items():
        row = cs.loc[name]
        required.append(f"| {label} | {int(row['rows_flagged'])} | {pct(row['pct_of_rows'])} |")
    dpr = r["defects_per_row"].set_index("defects")["extract_rows"]
    required += [f"{int(dpr.loc[1])} fail one and {int(dpr.loc[2])} fail two"]

    dup = r["duplicate_detail"].set_index("duplicate_kind")
    dis = dup.loc["copies disagree"]
    required += [
        f"{int(dup.loc['identical copies', 'appointment_ids'])} of the {int(dup['appointment_ids'].sum())} duplicated IDs",
        f"**{int(dis['appointment_ids'])}** disagree with themselves ({int(dis['differ_on_dates'])} on dates, "
        f"{int(dis['differ_on_status'])} on status, {int(dis['differ_on_modality'])} on modality)",
    ]
    for _, row in r["label_map"][r["label_map"]["is_variant"] == 1].iterrows():
        required.append(f"`{row['raw_label']}` ({int(row['extract_rows'])})")

    nc = r["null_clinic_recovery"]
    required += [
        f"all {int(nc['null_clinic_rows'].sum())} are recoverable",
        f"({pct(nc['rule_agreement_on_nonnull_rows_pct'].iloc[0])})",
    ]
    qr = r["quarantine_review"].iloc[0]
    required += [
        f"{int(cs.loc['out_of_window_visit', 'rows_flagged'])} visit dates fall outside the window",
        f"The other **{int(qr['quarantined_rows'])}** all read {qr['raw_visit_date']}",
        f"the {int(cs.loc['lead_days_mismatch', 'rows_flagged'])} `lead_days` mismatches are exactly the "
        f"{int(cs.loc['reversed_dates', 'rows_flagged'])} reversed rows plus the {int(qr['quarantined_rows'])} impossible dates",
        f"in {int(qr['proposal_in_window'])} of {int(qr['quarantined_rows'])} cases",
        f"matches the source in **{int(qr['proposal_matches_source'])} of {int(qr['quarantined_rows'])}**",
    ]
    rec = r["source_reconciliation"].set_index("field")
    k = r["kpi_impact"].set_index("version")
    required += [
        f"**{int(rec.loc['any field', 'mismatches_raw'])}** of the {int(prof['distinct_appointments']):,} de-duplicated rows",
        f"({int(rec.loc['clinic_id', 'mismatches_raw'])} on clinic, {int(rec.loc['booked_date', 'mismatches_raw'])} on booked date, "
        f"{int(rec.loc['visit_date', 'mismatches_raw'])} on visit date, {int(rec.loc['status', 'mismatches_raw'])} on status, "
        f"{int(rec.loc['modality', 'mismatches_raw'])} on modality)",
        f"**{int(rec.loc['any field', 'mismatches_after_cleaning'])}** of the "
        f"{int(k.loc['cleaned extract', 'rows_used']):,} kept rows disagree, with "
        f"**{int(rec.loc['any field', 'quarantined_rows'])}** quarantined",
    ]
    names = {
        "raw extract": "Raw extract",
        "cleaned extract": "Cleaned (quarantine excluded)",
        "cleaned + lead-day repair": "Cleaned + lead-day repair",
        "trusted source": "Trusted source",
    }
    for version, label in names.items():
        row = k.loc[version]
        required.append(
            f"| {label} | {int(row['rows_used']):,} | {int(row['eligible_visits']):,} | {int(row['no_shows']):,} | "
            f"{pct(row['no_show_rate_pct'])} | {int(row['completed_virtual']):,} | {pct(row['virtual_share_pct'])} | "
            f"{int(row['rows_without_clinic'])} | {int(row['visit_months'])} |"
        )
    raw, src = k.loc["raw extract"], k.loc["trusted source"]
    required += [
        f"**{pct(src['no_show_rate_pct'])}** in every version",
        f"overstates eligible visits by **{int(raw['eligible_visits']) - int(src['eligible_visits'])}** "
        f"({int(raw['eligible_visits']):,} vs {int(src['eligible_visits']):,})",
        f"leaves **{int(raw['rows_without_clinic'])}** visits with no clinic",
        f"adds **{int(raw['visit_months']) - int(src['visit_months'])}** phantom months "
        f"({int(raw['visit_months'])} instead of {int(src['visit_months'])})",
    ]

    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 005 README is missing numbers: {missing}"


def test_day005_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY005 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day005_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY005 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 005 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 005 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 005 notebook has error outputs"


DAY006 = "day-006-claim-denial-rate-by-payer-and-reason"


def test_day006_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY006
    r = _result_map(day / "query.sql", db_path)

    chk = r["claim_check"].iloc[0]
    assert int(chk["claims"]) == 39998
    assert int(chk["pending"]) == 2140
    assert int(chk["paid"]) + int(chk["denied"]) + int(chk["pending"]) == int(chk["claims"])
    for col in ("no_payer_match", "denied_without_reason", "reason_on_non_denied",
                "denied_with_payment", "duplicate_claim_ids"):
        assert int(chk[col]) == 0, col

    ov = r["overall"].iloc[0]
    assert int(ov["adjudicated_claims"]) == 37858
    assert int(ov["denied_claims"]) == 3359
    assert float(ov["denial_rate_pct"]) == 8.9
    assert float(ov["denied_billed_amount"]) == 2680417
    assert float(ov["denied_dollar_pct"]) == 7.0

    yr = r["by_year"].set_index("year")["denial_rate_pct"].astype(float)
    assert yr.loc["2024"] == 8.8 and yr.loc["2025"] == 9.0
    ct = r["by_claim_type"].set_index("claim_type")
    assert int(ct["denied_claims"].sum()) == 3359
    assert float(ct.loc["professional", "denial_rate_pct"]) == 9.0
    assert float(ct.loc["hospital", "denial_rate_pct"]) == 6.9

    bp = r["by_payer"].set_index("payer_name")
    assert int(bp["adjudicated_claims"].sum()) == 37858
    assert int(bp["denied_claims"].sum()) == 3359
    assert bp.index[0] == "Birch HMO" and bp.index[-1] == "Medicare FFS"
    rates = bp["denial_rate_pct"].astype(float)
    assert rates.loc["Birch HMO"] == 15.5
    assert rates.loc["Self-pay"] == 13.7
    assert rates.loc["Medicaid"] == 10.2
    assert rates.loc["Summit PPO"] == 6.9
    assert rates.loc["Medicare FFS"] == 6.1
    assert float(bp.loc["Birch HMO", "pct_of_denials"]) == 27.7

    br = r["by_reason"].set_index("denial_reason")
    assert int(br["denied_claims"].sum()) == 3359
    assert br.index[0] == "authorization"
    assert float(br.loc["authorization", "pct_of_denials"]) == 28.1
    og = r["by_owner_group"].set_index("owner_group")
    assert float(og.loc["front end (access / registration)", "pct_of_denials"]) == 46.1

    pr = r["payer_by_reason"]
    assert int(pr["denied_claims"].sum()) == 3359
    top = pr.sort_values("denied_claims", ascending=False).groupby("payer_name").head(1)
    assert (top["denial_reason"] == "authorization").all(), "authorization should lead at every payer"
    assert float(r["reason_share_spread"]["spread_pts"].astype(float).max()) == 3.2

    bm = r["by_modality"].set_index("modality")["denial_rate_pct"].astype(float)
    assert bm.loc["audio"] == 14.2 and bm.loc["in_person"] == 8.5 and bm.loc["video"] == 8.3

    oe = r["payer_observed_vs_expected"].set_index("payer_name")
    assert int(oe["observed_denials"].sum()) == 3359
    assert abs(float(oe["expected_denials"].sum()) - 3359) < 1.0
    assert float(oe.loc["Birch HMO", "observed_to_expected"]) == 1.75
    assert int(oe.loc["Birch HMO", "excess_denials"]) == 400


def test_day006_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY006
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def usd(v) -> str:
        return f"${float(v):,.0f}"

    chk = r["claim_check"].iloc[0]
    ov = r["overall"].iloc[0]
    yr = r["by_year"].set_index("year")
    ct = r["by_claim_type"].set_index("claim_type")
    required = [
        f"**{int(chk['claims']):,}** claims with service dates from {chk['min_service_date']} to {chk['max_service_date']}",
        f"**{int(chk['pending']):,}** pending claims are excluded, leaving **{int(ov['adjudicated_claims']):,}** adjudicated",
        f"denies {pct(ov['denial_rate_pct'])} of adjudicated claims: {int(ov['denied_claims']):,} denials, "
        f"{usd(ov['denied_billed_amount'])} billed ({pct(ov['denied_dollar_pct'])} of billed dollars)",
        f"(**{pct(yr.loc['2024', 'denial_rate_pct'])}** in 2024, **{pct(yr.loc['2025', 'denial_rate_pct'])}** in 2025)",
        f"Professional claims are denied at **{pct(ct.loc['professional', 'denial_rate_pct'])}** and hospital claims at "
        f"**{pct(ct.loc['hospital', 'denial_rate_pct'])}**",
        f"**{usd(ct.loc['hospital', 'denied_billed_amount'])}** of the denied dollars",
    ]
    bp = r["by_payer"].set_index("payer_name")
    oe = r["payer_observed_vs_expected"].set_index("payer_name")
    for name, row in bp.iterrows():
        required.append(
            f"| {name} | {int(row['adjudicated_claims']):,} | {int(row['denied_claims']):,} | {pct(row['denial_rate_pct'])} | "
            f"{pct(row['pct_of_adjudicated'])} | {pct(row['pct_of_denials'])} | {usd(row['denied_billed_amount'])} | "
            f"{float(oe.loc[name, 'observed_to_expected']):.2f} |"
        )
    b, m = bp.loc["Birch HMO"], bp.loc["Medicare FFS"]
    ratio = (int(b["denied_claims"]) / int(b["adjudicated_claims"])) / (int(m["denied_claims"]) / int(m["adjudicated_claims"]))
    required += [
        f"denies **{ratio:.1f}×** as often as Medicare FFS and sends **{pct(b['pct_of_denials'])}** of all denials from "
        f"**{pct(b['pct_of_adjudicated'])}** of claims",
        f"predicts {float(oe.loc['Birch HMO', 'expected_denials']):.1f} denials; it had "
        f"{int(oe.loc['Birch HMO', 'observed_denials'])}, about **{int(oe.loc['Birch HMO', 'excess_denials'])}** excess",
    ]
    owner_short = {"front end (access / registration)": "front end", "mid cycle (documentation / coding)": "mid cycle",
                   "back end (billing / follow-up)": "back end"}
    for name, row in r["by_reason"].set_index("denial_reason").iterrows():
        required.append(
            f"| {name} | {owner_short[row['owner_group']]} | {int(row['denied_claims'])} | {pct(row['pct_of_denials'])} | "
            f"{float(row['denials_per_1000_adjudicated']):.1f} | {usd(row['denied_billed_amount'])} |"
        )
    og = r["by_owner_group"].set_index("owner_group")
    fe, mc, be = (og.loc[k] for k in owner_short)
    required += [
        f"are **{pct(fe['pct_of_denials'])}** of denials and **{pct(fe['pct_of_denied_dollars'])}** of denied dollars; "
        f"mid cycle is **{pct(mc['pct_of_denials'])}** and back end **{pct(be['pct_of_denials'])}**",
        f"Authorization and eligibility are {pct(fe['pct_of_denials'])} of denials",
    ]
    sp = r["reason_share_spread"].set_index("denial_reason")
    pr = r["payer_by_reason"].set_index(["payer_name", "denial_reason"])["denials_per_1000_adjudicated"]
    required += [
        f"varies by more than **{float(sp['spread_pts'].max()):.1f} points**",
        f"(authorization runs from {pct(sp.loc['authorization', 'min_pct_of_payer_denials'])} to "
        f"{pct(sp.loc['authorization', 'max_pct_of_payer_denials'])})",
        f"**{float(pr.loc[('Birch HMO', 'authorization')]):.1f}** authorization denials per 1,000 claims vs "
        f"**{float(pr.loc[('Medicare FFS', 'authorization')]):.1f}** at Medicare FFS",
        f"**{float(pr.loc[('Birch HMO', 'coding')]):.1f}** coding denials vs **{float(pr.loc[('Medicare FFS', 'coding')]):.1f}**",
        f"denies {pct(b['denial_rate_pct'])} of claims with the same reason mix",
        f"about {int(oe.loc['Birch HMO', 'excess_denials'])} more denials",
    ]
    bm = r["by_modality"].set_index("modality")["denial_rate_pct"]
    pm = r["payer_by_modality"].set_index(["payer_name", "modality"])["denial_rate_pct"]
    required += [
        f"Audio-only visits are denied at **{pct(bm.loc['audio'])}**, against **{pct(bm.loc['in_person'])}** in person and "
        f"**{pct(bm.loc['video'])}** for video",
        f"at Birch HMO audio-only reaches **{pct(pm.loc[('Birch HMO', 'audio')])}**",
        f"Audio-only claims are denied at {pct(bm.loc['audio'])} vs {pct(bm.loc['in_person'])} in person",
    ]
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 006 README is missing numbers: {missing}"


def test_day006_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY006 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day006_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY006 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 006 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 006 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 006 notebook has error outputs"


DAY007 = "day-007-ar-aging-over-120-days"


def test_day007_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY007
    r = _result_map(day / "query.sql", db_path)

    chk = r["claim_check"].iloc[0]
    assert int(chk["claims"]) == 39998
    assert int(chk["open_claims"]) == 5499
    assert int(chk["open_claims"]) + int(chk["paid_claims"]) == int(chk["claims"])
    for col in ("paid_with_age", "open_with_payment", "open_without_age", "age_mismatch", "bad_billed_amount"):
        assert int(chk[col]) == 0, col

    ov = r["overall"].iloc[0]
    assert int(ov["open_claims"]) == 5499
    assert float(ov["open_balance"]) == 5370006
    assert float(ov["balance_over_120"]) == 4088065
    assert float(ov["pct_balance_over_120"]) == 76.1
    assert float(ov["pct_balance_over_365"]) == 44.8

    bk = r["by_bucket"]
    assert list(bk["age_bucket"]) == ["0-30", "31-60", "61-90", "91-120", "121-365", "over 365"]
    assert int(bk["open_claims"].sum()) == 5499
    assert abs(float(bk["open_balance"].sum()) - 5370006) <= 3
    assert float(bk["cumulative_pct"].iloc[-1]) == 100.0
    assert round(100 - float(bk.loc[bk["age_bucket"] == "91-120", "cumulative_pct"].iloc[0]), 1) == 76.1

    st = r["by_status"].set_index("claim_status")
    assert int(st["open_claims"].sum()) == 5499
    assert float(st.loc["pending", "pct_balance_over_120"]) == 71.6
    assert float(st.loc["denied", "pct_balance_over_120"]) == 80.7
    assert abs(float(st["balance_over_120"].sum()) - 4088065) <= 1

    bp = r["by_payer"].set_index("payer_name")
    assert int(bp["open_claims"].sum()) == 5499
    assert bp.index[0] == "Medicaid" and bp.index[-1] == "Medicare FFS"
    assert float(bp.loc["Medicaid", "pct_balance_over_120"]) == 83.6
    assert float(bp.loc["Birch HMO", "pct_of_all_over_120"]) == 29.8

    ps = r["pending_stuck_by_payer"].set_index("payer_name")
    assert int(ps["pending_claims"].sum()) == int(st.loc["pending", "open_claims"])
    assert float(ps.loc["Medicaid", "pct_pending_claims_over_120"]) == 80.4

    wl = r["worklist"]
    assert int(wl["open_claims"].sum()) == 5499
    assert abs(float(wl["pct_of_open_balance"].sum()) - 100.0) < 0.2
    assert int(r["by_clinic"]["open_claims"].sum()) == 5499


def test_day007_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY007
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def usd(v) -> str:
        return f"${float(v):,.0f}"

    chk = r["claim_check"].iloc[0]
    ov = r["overall"].iloc[0]
    required = [
        f"**{int(chk['claims']):,}** claims with service dates from {chk['min_service_date']} to {chk['max_service_date']}; "
        f"**{int(chk['open_claims']):,}** are open",
        f"**{pct(ov['pct_balance_over_120'])} of open AR dollars are older than 120 days: "
        f"{usd(ov['balance_over_120'])} of {usd(ov['open_balance'])}.**",
        f"{int(ov['claims_over_120']):,} of {int(ov['open_claims']):,} claims (**{pct(ov['pct_claims_over_120'])}**)",
        f"**{pct(ov['pct_balance_over_365'])}** of the dollars are more than a year old",
        f"**{int(ov['dollar_weighted_age_days'])} days**",
        f"Open AR is **{pct(ov['open_pct_of_all_billed'])}** of everything billed",
    ]
    for _, row in r["by_bucket"].iterrows():
        required.append(
            f"| {row['age_bucket']} | {int(row['open_claims']):,} | {usd(row['open_balance'])} | {usd(row['pending_balance'])} | "
            f"{usd(row['denied_balance'])} | {pct(row['pct_of_open_balance'])} | {pct(row['cumulative_pct'])} |"
        )
    st = r["by_status"].set_index("claim_status")
    ct = r["by_claim_type"].set_index("claim_type")
    required += [
        f"Pending claims are **{pct(st.loc['pending', 'pct_of_open_balance'])}** of open AR and "
        f"**{pct(st.loc['pending', 'pct_balance_over_120'])}** of their dollars are past 120 days "
        f"({usd(st.loc['pending', 'balance_over_120'])})",
        f"Denied claims are **{pct(st.loc['denied', 'pct_of_open_balance'])}** of open AR and "
        f"**{pct(st.loc['denied', 'pct_balance_over_120'])}** of their dollars are past 120 days "
        f"({usd(st.loc['denied', 'balance_over_120'])})",
        f"unworked denials are **{pct(st.loc['denied', 'pct_of_all_over_120'])}** of everything over 120 days",
        f"Hospital claims are **{pct(ct.loc['hospital', 'pct_of_open_balance'])}** of open dollars "
        f"(**{pct(ct.loc['hospital', 'pct_balance_over_120'])}** over 120 days)",
        f"(**{pct(ct.loc['professional', 'pct_balance_over_120'])}**)",
    ]
    for name, row in r["by_payer"].set_index("payer_name").iterrows():
        required.append(
            f"| {name} | {int(row['open_claims']):,} | {usd(row['open_balance'])} | {usd(row['balance_over_120'])} | "
            f"{pct(row['pct_balance_over_120'])} | {pct(row['pending_pct_over_120'])} | {pct(row['denied_pct_over_120'])} | "
            f"{pct(row['pct_of_all_over_120'])} |"
        )
    ps = r["pending_stuck_by_payer"].set_index("payer_name")["pct_pending_claims_over_120"]
    bp = r["by_payer"].set_index("payer_name")
    required += [
        f"at Medicaid and Birch HMO **{pct(ps.loc['Medicaid'])}** of pending claims",
        f"against **{pct(ps.loc['Medicare FFS'])}** at Medicare FFS and **{pct(ps.loc['Summit PPO'])}** at Summit PPO",
        f"Birch HMO alone holds **{pct(bp.loc['Birch HMO', 'pct_of_all_over_120'])}** of the over-120 dollars",
        f"{pct(ps.loc['Birch HMO'])} of their pending claims have no decision after 120 days",
    ]
    assert ps.loc["Medicaid"] == ps.loc["Birch HMO"]
    clin = r["by_clinic"].set_index("clinic_name")
    pc = clin[clin["site_type"] == "primary_care"]["pct_balance_over_120"].astype(float)
    required += [
        f"run from **{pct(pc.min())}** ({pc.idxmin()}) to **{pct(pc.max())}** ({pc.idxmax()})",
        f"Ridgeline Community Hospital is **{pct(clin.loc['Ridgeline Community Hospital', 'pct_balance_over_120'])}**",
    ]
    labels = {
        "1 current (0-120 days)": "Current (0–120 days)",
        "2 pending over 120 days: payer follow-up": "Pending over 120 days: payer follow-up",
        "3 denied 121-365 days: appeal or correct now": "Denied 121–365 days: appeal or correct now",
        "4 denied over 365 days: likely write-off review": "Denied over 365 days: likely write-off review",
    }
    wl = r["worklist"].set_index("queue")
    for key, label in labels.items():
        row = wl.loc[key]
        required.append(
            f"| {label} | {int(row['open_claims']):,} | {usd(row['open_balance'])} | {pct(row['pct_of_open_balance'])} |"
        )
    required += [
        f"{usd(wl.loc['3 denied 121-365 days: appeal or correct now', 'open_balance'])} in denials is 121–365 days old",
        f"those {usd(wl.loc['2 pending over 120 days: payer follow-up', 'open_balance'])} pending dollars",
        f"{usd(wl.loc['4 denied over 365 days: likely write-off review', 'open_balance'])} in denials older than a year",
    ]
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 007 README is missing numbers: {missing}"


def test_day007_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY007 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day007_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY007 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 007 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 007 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 007 notebook has error outputs"


DAY008 = "day-008-readmission-30-day-by-condition"


def test_day008_query_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY008
    r = _result_map(day / "query.sql", db_path)

    chk = r["stay_check"].iloc[0]
    assert int(chk["stays"]) == 2806
    assert int(chk["patients"]) == 2014
    for col in ("duplicate_stay_ids", "discharge_before_admit", "los_mismatch"):
        assert int(chk[col]) == 0, col
    assert int(chk["overlapping_stays"]) == 6
    assert int(chk["index_stays"]) == 2511
    assert int(chk["stays"]) == (
        int(chk["index_stays"]) + int(chk["expired"]) + int(chk["transferred_out"]) + int(chk["follow_up_incomplete"])
    )

    ov = r["overall"].iloc[0]
    assert int(ov["index_stays"]) == 2511
    assert int(ov["readmitted_stays"]) == 351
    assert float(ov["readmit_rate_pct"]) == 14.0
    assert float(ov["pct_within_7_days"]) == 17.4

    bc = r["by_condition"].set_index("principal_condition")
    assert int(bc["index_stays"].sum()) == 2511
    assert int(bc["readmitted_stays"].sum()) == 351
    assert bc.index[0] == "heart_failure" and bc.index[-1] == "joint_replacement"
    assert float(bc.loc["heart_failure", "readmit_rate_pct"]) == 21.2
    assert float(bc.loc["heart_failure", "gap_vs_all_pp"]) == 7.2
    assert float(bc.loc["joint_replacement", "readmit_rate_pct"]) == 4.5
    assert abs(float(bc["pct_of_all_readmits"].sum()) - 100.0) < 0.2
    assert list(bc["rate_rank"]) == list(range(1, 8))

    disp = r["by_disposition"]
    assert int(disp["index_stays"].sum()) == 2511
    assert int(disp["readmitted_stays"].sum()) == 351

    bands = r["days_to_readmit"]
    assert list(bands["days_band"]) == ["0-7", "8-14", "15-21", "22-30"]
    assert int(bands["readmitted_stays"].sum()) == 351
    assert float(bands["cumulative_pct"].iloc[-1]) == 100.0
    assert float(bands["cumulative_pct"].iloc[1]) == float(ov["pct_within_14_days"])

    fv = r["flag_vs_dates"].iloc[0]
    assert int(fv["from_dates_and_flagged"]) + int(fv["from_dates_not_flagged"]) == int(fv["readmission_stays_from_dates"])
    assert int(fv["from_dates_and_flagged"]) + int(fv["flagged_not_from_dates"]) == int(fv["flagged_non_index_rows"])
    assert int(fv["from_dates_not_flagged"]) == 52


def test_day008_readmissions_match_pandas(repo_root: Path, db_path: Path) -> None:
    """Independent recomputation of the date-window logic from raw stay rows."""
    import sqlite3

    r = _result_map(repo_root / "days" / DAY008 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        stays = pd.read_sql(
            "SELECT * FROM fact_inpatient_stay", conn, parse_dates=["admission_date", "discharge_date"]
        )
    idx = stays[~stays["discharge_disposition"].isin(["expired", "transfer"]) & (stays["discharge_date"] <= "2025-12-01")]
    pairs = idx.merge(stays, on="patient_id", suffixes=("", "_r"))
    pairs = pairs[pairs["stay_id"] != pairs["stay_id_r"]]
    gap = (pairs["admission_date_r"] - pairs["discharge_date"]).dt.days
    pairs = pairs[(gap >= 0) & (gap <= 30)]
    got = idx.assign(readmitted=idx["stay_id"].isin(pairs["stay_id"])).groupby("principal_condition")["readmitted"].sum()
    expected = r["by_condition"].set_index("principal_condition")["readmitted_stays"]
    assert (got.sort_index() == expected.sort_index()).all()


def test_day008_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY008
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    chk = r["stay_check"].iloc[0]
    ov = r["overall"].iloc[0]
    required = [
        f"**{int(chk['stays']):,}** stays for **{int(chk['patients']):,}** patients, admissions from "
        f"{chk['min_admission_date']} to {chk['max_discharge_date']}",
        f"**{int(chk['overlapping_stays'])}** stays overlap",
        f"{int(chk['expired'])} deaths, {int(chk['transferred_out'])} transfers out, and "
        f"{int(chk['follow_up_incomplete'])} discharges after 2025-12-01",
        f"**{int(chk['index_stays']):,}** index stays remain",
        f"**{pct(ov['readmit_rate_pct'])} of index stays were readmitted within 30 days: "
        f"{int(ov['readmitted_stays']):,} of {int(ov['index_stays']):,}.**",
        f"**{float(ov['avg_days_to_readmit']):.1f}** days after discharge",
        f"**{pct(ov['pct_within_7_days'])}** of readmissions happen in the first week and "
        f"**{pct(ov['pct_within_14_days'])}** within two weeks",
    ]
    labels = {
        "heart_failure": "Heart failure", "copd": "COPD", "sepsis": "Sepsis", "pneumonia": "Pneumonia",
        "other_medical": "Other medical", "other_surgical": "Other surgical", "joint_replacement": "Joint replacement",
    }
    bc = r["by_condition"].set_index("principal_condition")
    for key, row in bc.iterrows():
        required.append(
            f"| {labels[key]} | {int(row['index_stays']):,} | {int(row['readmitted_stays']):,} | {pct(row['readmit_rate_pct'])} | "
            f"{float(row['gap_vs_all_pp']):+.1f} pp | {pct(row['pct_of_all_readmits'])} | {pct(row['same_condition_pct'])} |"
        )
    hf, copd = bc.loc["heart_failure"], bc.loc["copd"]
    top2_index_share = 100 * (int(hf["index_stays"]) + int(copd["index_stays"])) / int(ov["index_stays"])
    top2_readmit_share = 100 * (int(hf["readmitted_stays"]) + int(copd["readmitted_stays"])) / int(ov["readmitted_stays"])
    required += [
        f"**Heart failure leads at {pct(hf['readmit_rate_pct'])}, {float(hf['gap_vs_all_pp']):.1f} points above the hospital.**",
        f"**{top2_index_share:.1f}%** of index stays but **{top2_readmit_share:.1f}%** of readmissions",
        f"{pct(hf['same_condition_pct'])} of heart-failure readmissions come back as heart failure",
        f"joint replacement at **{pct(bc.loc['joint_replacement', 'readmit_rate_pct'])}** and other surgical at "
        f"**{pct(bc.loc['other_surgical', 'readmit_rate_pct'])}**",
        f"but {top2_readmit_share:.1f}% of 30-day returns",
    ]
    disp = r["by_disposition"].set_index("discharge_disposition")["readmit_rate_pct"]
    required.append(
        f"Home {pct(disp.loc['home'])}, home with services {pct(disp.loc['home_with_services'])}, "
        f"skilled nursing {pct(disp.loc['snf'])}"
    )
    bands = r["days_to_readmit"]
    for _, row in bands.iterrows():
        required.append(
            f"| {row['days_band']} | {int(row['readmitted_stays'])} | {pct(row['pct_of_readmits'])} | {pct(row['cumulative_pct'])} |"
        )
    required += [
        f"Only {pct(bands['pct_of_readmits'].iloc[0])} of returns happen in days 0–7; "
        f"{pct(bands['pct_of_readmits'].iloc[-1])} come in days 22–30",
    ]
    fv = r["flag_vs_dates"].iloc[0]
    required += [
        f"The generator marks {int(fv['flagged_non_index_rows'])} rows",
        f"The date logic finds **{int(fv['readmission_stays_from_dates'])}** readmission stays: "
        f"{int(fv['from_dates_and_flagged'])} of them carry that marker, **{int(fv['from_dates_not_flagged'])}** do not",
        f"**{int(fv['flagged_not_from_dates'])}** marked rows are excluded",
    ]
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 008 README is missing numbers: {missing}"


def test_day008_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY008 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day008_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY008 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 008 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 008 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 008 notebook has error outputs"


DAY009 = "day-009-heart-failure-readmission-observed-vs-expected"


def _byar(o: int, e: float, z: float = 1.96) -> tuple[float, float]:
    import math

    lo = o * (1 - 1 / (9 * o) - z / (3 * math.sqrt(o))) ** 3 / e
    hi = (o + 1) * (1 - 1 / (9 * (o + 1)) + z / (3 * math.sqrt(o + 1))) ** 3 / e
    return lo, hi


def test_day009_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY009 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["index_stays"]) == 2511
    assert int(chk["stays_without_patient_row"]) == 0
    assert int(chk["stays_without_age_band"]) == 0
    assert int(chk["hf_index_stays"]) == 449
    assert int(chk["hf_stays_without_chronic_flag"]) == 342

    ab = r["age_band_rates"]
    assert list(ab["age_band"]) == ["0-17", "18-34", "35-49", "50-64", "65-74", "75+"]
    assert int(ab["hf_stays"].sum()) == 449
    assert int(ab["ref_stays"].sum()) + 449 == 2511
    assert (ab["hf_rate_pct"] > ab["ref_rate_pct"]).all()

    s = r["hf_summary"].iloc[0]
    assert int(s["observed_readmits"]) == 95
    assert float(s["observed_rate_pct"]) == 21.2
    assert float(s["expected_readmits"]) == 55.8
    assert float(s["expected_rate_pct"]) == 12.4
    assert float(s["oe_ratio"]) == 1.70
    assert float(s["all_condition_rate_pct"]) == 14.0
    assert abs(float(ab["hf_expected_readmits"].sum()) - float(s["expected_readmits"])) < 0.1
    assert int(ab["hf_readmits"].sum()) == int(s["observed_readmits"])

    sens = r["sensitivity"]
    assert float(sens.iloc[0]["oe_ratio"]) == float(s["oe_ratio"])
    assert (sens["oe_ratio"] > 1.4).all()

    seg = r["oe_by_segment"]
    for seg_type in ("discharge_year", "disposition", "chronic_hf_flag"):
        part = seg[seg["segment_type"] == seg_type]
        assert int(part["hf_stays"].sum()) == 449, seg_type
        assert int(part["observed_readmits"].sum()) == 95, seg_type


def test_day009_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Independent recomputation of observed and age-band expected HF readmissions."""
    import sqlite3

    r = _result_map(repo_root / "days" / DAY009 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        stays = pd.read_sql("SELECT * FROM fact_inpatient_stay", conn, parse_dates=["admission_date", "discharge_date"])
        pat = pd.read_sql("SELECT patient_id, age_band FROM dim_patient", conn)
    idx = stays[~stays["discharge_disposition"].isin(["expired", "transfer"]) & (stays["discharge_date"] <= "2025-12-01")]
    idx = idx.merge(pat, on="patient_id")
    pairs = idx.merge(stays[["patient_id", "stay_id", "admission_date"]], on="patient_id", suffixes=("", "_r"))
    pairs = pairs[pairs["stay_id"] != pairs["stay_id_r"]]
    gap = (pairs["admission_date_r"] - pairs["discharge_date"]).dt.days
    pairs = pairs[(gap >= 0) & (gap <= 30)]
    idx = idx.assign(readmitted=idx["stay_id"].isin(pairs["stay_id"]))
    is_hf = idx["principal_condition"] == "heart_failure"
    ref = idx[~is_hf].groupby("age_band")["readmitted"].mean()
    hf = idx[is_hf]
    o, e = int(hf["readmitted"].sum()), float(hf["age_band"].map(ref).sum())
    s = r["hf_summary"].iloc[0]
    assert o == int(s["observed_readmits"])
    assert round(e, 1) == float(s["expected_readmits"])
    assert round(o / e, 2) == float(s["oe_ratio"])


def test_day009_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY009
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    chk = r["cohort_check"].iloc[0]
    s = r["hf_summary"].iloc[0]
    lo, hi = _byar(int(s["observed_readmits"]), float(s["expected_readmits"]))
    required = [
        f"all **{int(chk['index_stays']):,}** index stays find a patient row",
        f"**{int(chk['hf_index_stays'])}** of them (**{pct(chk['hf_pct_of_index_stays'])}**) are heart-failure stays, "
        f"for **{int(chk['hf_patients'])}** patients",
        f"**{pct(chk['hf_pct_age_65_plus'])}** are age 65+, vs **{pct(chk['other_pct_age_65_plus'])}** of other stays",
        f"**Heart failure: {int(s['observed_readmits'])} readmissions vs {float(s['expected_readmits']):.1f} expected for age "
        f"— an O/E ratio of {float(s['oe_ratio']):.2f}.**",
        f"The observed rate is **{pct(s['observed_rate_pct'])}**; the age-band expected rate is **{pct(s['expected_rate_pct'])}**, "
        f"a gap of **{float(s['excess_rate_pp']):.1f}** points, or about **{float(s['excess_readmits']):.1f}** extra readmissions",
        f"**{lo:.2f} to {hi:.2f}**",
        f"the age-adjusted expected rate (**{pct(s['expected_rate_pct'])}**) is the same as the flat non-HF rate "
        f"(**{pct(s['reference_crude_rate_pct'])}**)",
        f"**{int(chk['hf_stays_without_chronic_flag'])}** of the {int(chk['hf_index_stays'])} HF stays "
        f"(**{pct(chk['hf_pct_without_chronic_flag'])}**)",
        f"{int(chk['hf_stays_age_0_17'])} pediatric HF stays",
    ]
    for _, row in r["age_band_rates"].iterrows():
        required.append(
            f"| {row['age_band']} | {int(row['ref_stays'])} | {pct(row['ref_rate_pct'])} | {int(row['hf_stays'])} | "
            f"{int(row['hf_readmits'])} | {pct(row['hf_rate_pct'])} | {float(row['hf_expected_readmits']):.2f} | "
            f"{float(row['hf_oe_ratio']):.2f} |"
        )
    for _, row in r["sensitivity"].iterrows():
        required.append(
            f"| {row['method']} | {int(row['hf_stays'])} | {int(row['observed_readmits'])} | "
            f"{float(row['expected_readmits']):.1f} | {pct(row['expected_rate_pct'])} | {float(row['oe_ratio']):.2f} |"
        )
    sens = r["sensitivity"].set_index("method_order")
    required += [
        f"leaves the ratio at {float(sens.loc[3, 'oe_ratio']):.2f}",
        f"pulls the ratio down to {float(sens.loc[2, 'oe_ratio']):.2f}",
    ]
    labels = {"2024": "Discharged 2024", "2025": "Discharged 2025", "home": "Home", "home_with_services": "Home with services",
              "snf": "Skilled nursing", "flagged": "Chronic HF flag on record", "not_flagged": "No chronic HF flag"}
    seg = r["oe_by_segment"].set_index("segment")
    for key, row in seg.iterrows():
        slo, shi = _byar(int(row["observed_readmits"]), float(row["expected_readmits"]))
        required.append(
            f"| {labels[key]} | {int(row['hf_stays'])} | {int(row['observed_readmits'])} | {float(row['expected_readmits']):.1f} | "
            f"{pct(row['observed_rate_pct'])} | {pct(row['expected_rate_pct'])} | {float(row['oe_ratio']):.2f} ({slo:.2f}–{shi:.2f}) |"
        )
    required += [
        f"The ratio went from {float(seg.loc['2024', 'oe_ratio']):.2f} in 2024 to {float(seg.loc['2025', 'oe_ratio']):.2f} in 2025",
        f"home with services have the highest ratio ({float(seg.loc['home_with_services', 'oe_ratio']):.2f})",
        f"They come back at {pct(seg.loc['home_with_services', 'observed_rate_pct'])}",
        f"At an O/E of {float(s['oe_ratio']):.2f}, roughly {round(float(s['excess_readmits']))} HF readmissions",
    ]
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 009 README is missing numbers: {missing}"


def test_day009_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY009 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day009_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY009 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 009 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 009 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 009 notebook has error outputs"


DAY010 = "day-010-ed-door-to-provider-and-lwbs-by-hour"


def test_day010_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY010 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["ed_visits"]) == 8000
    assert int(chk["lwbs_visits"]) == 714
    assert float(chk["lwbs_rate_pct"]) == 8.9
    assert int(chk["lwbs_without_provider_ts"]) + int(chk["lwbs_with_provider_ts"]) == 714
    assert int(chk["seen_visits"]) == 7286
    assert int(chk["seen_without_provider_ts"]) == 0
    assert int(chk["door_to_provider_mismatch"]) == 0

    h = r["hourly"]
    assert list(h["hour"]) == list(range(24))
    assert int(h["visits"].sum()) == 8000
    assert int(h["lwbs_visits"].sum()) == 714
    assert int(h["seen_visits"].sum()) == 7286
    assert float(h.loc[h["hour"] == 19, "lwbs_rate_pct"].iloc[0]) == 13.7
    assert float(h.loc[h["hour"] == 5, "lwbs_rate_pct"].iloc[0]) == 2.3
    assert float(h.loc[h["hour"] == 18, "median_door_to_provider"].iloc[0]) == 94.0
    assert int(h.loc[h["median_door_to_provider"].idxmax(), "hour"]) == 18

    dp = r["daypart"]
    assert int(dp["visits"].sum()) == 8000
    assert int(dp["lwbs_visits"].sum()) == 714
    assert abs(float(dp.loc[dp["part_order"] == 4, "lwbs_vs_afternoon_rate"].iloc[0])) < 0.05

    a = r["acuity_mix"]
    assert int(a["visits"].sum()) == 8000
    assert a["lwbs_rate_pct"].is_monotonic_increasing
    adj = r["hourly_acuity_adjusted"]
    assert int(adj["observed_lwbs"].sum()) == 714
    assert abs(float(adj["expected_lwbs"].sum()) - 714) < 1.0

    t = r["lwbs_vs_seen_timing"].iloc[0]
    assert float(t["lwbs_median_minutes_to_departure"]) < float(t["seen_median_door_to_provider"])


def test_day010_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Hourly median, p90 and LWBS counts recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY010 / "query.sql", db_path)
    h = r["hourly"].set_index("hour")
    with sqlite3.connect(db_path) as conn:
        ed = pd.read_sql("SELECT arrival_ts, disposition, door_to_provider_minutes FROM fact_ed_visit", conn)
    ed["hour"] = pd.to_datetime(ed["arrival_ts"]).dt.hour
    seen = ed[ed["disposition"] != "lwbs"]
    for hour, g in seen.groupby("hour"):
        vals = np.sort(g["door_to_provider_minutes"].to_numpy())
        assert float(h.loc[hour, "median_door_to_provider"]) == float(np.median(vals))
        assert int(h.loc[hour, "p90_door_to_provider"]) == int(vals[int(np.ceil(0.9 * len(vals))) - 1])
    lwbs = ed[ed["disposition"] == "lwbs"].groupby("hour").size()
    assert (lwbs.reindex(h.index).fillna(0).astype(int) == h["lwbs_visits"]).all()


def test_day010_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    import numpy as np

    day = repo_root / "days" / DAY010
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    chk = r["cohort_check"].iloc[0]
    h = r["hourly"].set_index("hour")
    t = r["lwbs_vs_seen_timing"].iloc[0]
    corr = float(np.corrcoef(h["median_door_to_provider"], h["lwbs_rate_pct"])[0, 1])
    dp = r["daypart"].set_index("part_order")
    adj = r["hourly_acuity_adjusted"].set_index("hour")
    ac = r["acuity_mix"].set_index("acuity")
    excess = float(dp.loc[3, "lwbs_vs_afternoon_rate"] + dp.loc[5, "lwbs_vs_afternoon_rate"])

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return 100 * (c - w), 100 * (c + w)

    lo0, hi0 = wilson(int(h.loc[0, "lwbs_visits"]), int(h.loc[0, "visits"]))
    required = [
        f"**{int(chk['lwbs_visits'])}** of **{int(chk['ed_visits']):,}** visits (**{pct(chk['lwbs_rate_pct'])}**)",
        f"**{int(chk['lwbs_with_provider_ts'])}** LWBS visits do carry a provider timestamp and **{int(chk['lwbs_without_provider_ts'])}** do not",
        f"the **{int(chk['seen_visits']):,}** seen visits",
        f"**{int(chk['provider_before_triage'])}** visits have a provider time before the triage time",
        f"**{h.loc[10, 'median_door_to_provider']:.0f} minutes at 10:00**",
        f"({h.loc[15, 'median_door_to_provider']:.0f} minutes at 15:00)",
        f"**{h.loc[18, 'median_door_to_provider']:.0f} minutes at 18:00**",
        f"**{pct(h.loc[5, 'lwbs_rate_pct'])} at 05:00** to **{pct(h.loc[19, 'lwbs_rate_pct'])} at 19:00**",
        f"at 18:00 (**{pct(h.loc[18, 'lwbs_rate_pct'])}**), 09:00 (**{pct(h.loc[9, 'lwbs_rate_pct'])}**) and 10:00 (**{pct(h.loc[10, 'lwbs_rate_pct'])}**)",
        f"a correlation of **{corr:.2f}**",
        f"about **{excess:.1f}** more LWBS visits",
        f"stays between **{adj['expected_rate_pct'].min():.1f}%** and **{adj['expected_rate_pct'].max():.1f}%**",
        f"LWBS rises from **{pct(ac.loc[1, 'lwbs_rate_pct'])}** at acuity 1 to **{pct(ac.loc[5, 'lwbs_rate_pct'])}** at acuity 5",
        f"from **{ac.loc[1, 'mean_door_to_provider_seen']:.1f}** to **{ac.loc[5, 'mean_door_to_provider_seen']:.1f}** minutes",
        f"19:00 (**{float(adj.loc[19, 'oe_ratio']):.2f}**) and 18:00 (**{float(adj.loc[18, 'oe_ratio']):.2f}**)",
        f"median of **{float(t['lwbs_median_minutes_to_departure']):.0f} minutes**, and **{pct(t['lwbs_pct_gone_within_90'])}** had left within 90 minutes",
        f"median seen patient reached a provider at **{float(t['seen_median_door_to_provider']):.0f} minutes**",
        f"runs from about {lo0:.1f}% to {hi0:.1f}%",
        f"LWBS reaches {pct(ac.loc[4, 'lwbs_rate_pct'])} at acuity 4 and {pct(ac.loc[5, 'lwbs_rate_pct'])} at acuity 5, versus {pct(ac.loc[1, 'lwbs_rate_pct'])} at acuity 1",
        f"LWBS patients left at {float(t['lwbs_median_minutes_to_departure']):.0f} minutes",
    ]
    names = {1: "Overnight 00-05", 2: "Early 06-08", 3: "Morning 09-11", 4: "Afternoon 12-16", 5: "Evening 17-19", 6: "Late 20-23"}
    for k, row in dp.iterrows():
        required.append(
            f"| {names[k]} | {int(row['visits'])} | {int(row['lwbs_visits'])} | {pct(row['lwbs_rate_pct'])} | "
            f"{float(row['median_door_to_provider']):.1f} | {pct(row['pct_seen_within_60'])} | {float(row['lwbs_vs_afternoon_rate']):.1f} |"
        )
    for k, row in ac.iterrows():
        required.append(
            f"| {k} | {int(row['visits'])} | {pct(row['pct_of_visits'])} | {pct(row['lwbs_rate_pct'])} | "
            f"{float(row['mean_door_to_provider_seen']):.1f} |"
        )
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 010 README is missing numbers: {missing}"


def test_day010_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY010 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day010_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY010 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 010 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 010 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 010 notebook has error outputs"


DAY011 = "day-011-ed-arrival-heatmap-weekday-hour"


def test_day011_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY011 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["ed_visits"]) == 8000
    assert int(chk["calendar_days"]) == 731
    assert int(chk["zero_arrival_days"]) == 0
    assert int(chk["null_arrival_ts"]) == 0

    wd = r["weekday"].set_index("weekday")
    assert int(wd["visits"].sum()) == 8000
    assert int(wd["calendar_days"].sum()) == 731
    assert list(wd["calendar_days"]) == [105, 105, 105, 104, 104, 104, 104]
    assert float(wd.loc["Mon", "arrivals_per_day"]) == 14.91
    assert wd["arrivals_per_day"].idxmax() == "Mon"

    hm = r["heatmap"]
    assert len(hm) == 168
    assert int(hm["visits"].sum()) == 8000
    assert int(hm["lwbs_visits"].sum()) == int(r["weekday"]["lwbs_visits"].sum())
    assert int((hm["visits_2024"] + hm["visits_2025"]).sum()) == 8000
    assert int(hm["is_peak"].sum()) == 15
    top = hm.loc[hm["volume_rank"] == 1].iloc[0]
    assert (top["weekday"], int(top["hour"]), float(top["arrivals_per_hour"])) == ("Mon", 10, 1.171)

    pk = r["peak_cells"]
    assert len(pk) == 15
    assert (pk["arrivals_per_hour"] >= 0.8).all()
    assert int((pk["weekday"] == "Mon").sum()) == 8

    band = r["intensity_band"]
    assert int(band["hours_per_week"].sum()) == 168
    assert int(band["visits"].sum()) == 8000
    assert int(band.loc[band["band_order"] == 4, "hours_per_week"].iloc[0]) == 15

    cap = r["capacity_scenarios"].set_index("scenario_order")
    assert list(cap["cells_needing_second_provider"]) == [56, 15, 4, 0]
    assert int(cap.loc[2, "added_provider_hours_per_week"]) == 15

    opt = r["schedule_options"].set_index("option_order")
    assert int(opt.loc[1, "peak_cells_covered"]) == 15 and int(opt.loc[1, "added_provider_hours_per_week"]) == 15
    assert int(opt.loc[2, "added_provider_hours_per_week"]) == 23
    assert int(opt.loc[2, "peak_cells_covered"]) == 12
    assert int(opt.loc[4, "added_provider_hours_per_week"]) == 84


def test_day011_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """All 168 cell averages recomputed from raw rows with a pandas calendar."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY011 / "query.sql", db_path)
    hm = r["heatmap"].set_index(["weekday_num", "hour"])
    with sqlite3.connect(db_path) as conn:
        ed = pd.read_sql("SELECT arrival_ts FROM fact_ed_visit", conn, parse_dates=["arrival_ts"])
    cal = pd.Series(pd.date_range(ed["arrival_ts"].min().normalize(), ed["arrival_ts"].max().normalize(), freq="D"))
    ndays = cal.dt.day_of_week.value_counts().sort_index()
    idx = pd.MultiIndex.from_product([range(7), range(24)])
    counts = ed.groupby([ed["arrival_ts"].dt.day_of_week, ed["arrival_ts"].dt.hour]).size().reindex(idx, fill_value=0)
    days = counts.index.get_level_values(0).map(ndays).to_numpy()
    assert (counts.to_numpy() == hm["visits"].to_numpy()).all()
    assert np.allclose((counts / days).round(3).to_numpy(), hm["arrivals_per_hour"].to_numpy())
    assert int((counts.to_numpy() * 10 >= 8 * days).sum()) == int(hm["is_peak"].sum())


def test_day011_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    import numpy as np

    day = repo_root / "days" / DAY011
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    chk = r["cohort_check"].iloc[0]
    wd = r["weekday"].set_index("weekday")
    hm = r["heatmap"]
    pk = r["peak_cells"]
    band = r["intensity_band"].set_index("band_order")
    cap = r["capacity_scenarios"].set_index("scenario_order")
    opt = r["schedule_options"].set_index("option_order")
    top = hm.loc[hm["arrivals_per_hour"].idxmax()]
    low = hm.loc[hm["arrivals_per_hour"].idxmin()]
    full = {"Mon": "Monday", "Tue": "Tuesday", "Wed": "Wednesday", "Thu": "Thursday", "Fri": "Friday", "Sat": "Saturday", "Sun": "Sunday"}

    yr_corr = float(np.corrcoef(hm["arrivals_per_hour_2024"], hm["arrivals_per_hour_2025"])[0, 1])
    p24 = set(hm.loc[hm["visits_2024"] * 10 >= 8 * hm["days_2024"], ["weekday", "hour"]].itertuples(index=False))
    p25 = set(hm.loc[hm["visits_2025"] * 10 >= 8 * hm["days_2025"], ["weekday", "hour"]].itertuples(index=False))

    def byar_lo(k, z=1.96):
        return k * (1 - 1 / (9 * k) - z / (3 * np.sqrt(k))) ** 3

    clear = [int(h) for k, d, h in zip(pk["visits"], pk["calendar_days"], pk["hour"]) if byar_lo(k) / d > 0.80]
    clear_rows = pk[[byar_lo(k) / d > 0.80 for k, d in zip(pk["visits"], pk["calendar_days"])]]
    assert set(clear_rows["weekday"]) == {"Mon"}
    clear_txt = ", ".join(f"{h:02d}:00" for h in sorted(clear)[:-1]) + f" and {sorted(clear)[-1]:02d}:00"

    missed = hm[(hm["is_peak"] == 1) & ~(
        ((hm["weekday_num"] == 0) & hm["hour"].between(9, 19))
        | (hm["weekday_num"].between(1, 4) & hm["hour"].between(17, 19))
    )]
    assert len(missed) == int(opt.loc[2, "peak_cells_total"] - opt.loc[2, "peak_cells_covered"])

    required = [
        f"**{int(chk['ed_visits']):,}** visits across **{int(chk['calendar_days'])}** calendar days, **{int(chk['zero_arrival_days'])}** days without an arrival",
        f"averages **{float(chk['mean_arrivals_per_day']):.2f}** arrivals a day (range {int(chk['min_arrivals_day'])} to {int(chk['max_arrivals_day'])}), or **{float(chk['mean_arrivals_per_hour']):.3f}** an hour",
        f"occur **{int(wd.loc['Mon', 'calendar_days'])}** times in the range and the other weekdays **{int(wd.loc['Sun', 'calendar_days'])}**",
        f"Monday averages **{float(wd.loc['Mon', 'arrivals_per_day']):.2f}** arrivals, **{float(wd.loc['Mon', 'index_vs_average_day']):.2f}×** an average day",
        f"Sunday averages **{float(wd.loc['Sun', 'arrivals_per_day']):.2f}** (**{float(wd.loc['Sun', 'index_vs_average_day']):.2f}×**)",
        f"**{full[top['weekday']]} {int(top['hour']):02d}:00 at {float(top['arrivals_per_hour']):.2f} arrivals an hour** (**{float(pk.iloc[0]['times_average_hour']):.2f}×** the average hour)",
        f"**{full[low['weekday']]} {int(low['hour']):02d}:00 at {float(low['arrivals_per_hour']):.2f}**",
        f"**{int(hm['is_peak'].sum())} of the 168 weekly hours are peak cells, and {int((pk['weekday'] == 'Mon').sum())} of them fall on Monday**",
        f"hold **{pct(band.loc[4, 'pct_of_arrivals'])}** of arrivals in **{pct(band.loc[4, 'pct_of_week'])}** of the week",
        f"Their LWBS rate is **{pct(band.loc[4, 'lwbs_rate_pct'])}**, twice the **{pct(band.loc[1, 'lwbs_rate_pct'])}** in the quietest hours",
        f"median wait is **{float(band.loc[4, 'median_door_to_provider']):.1f}** minutes against **{float(band.loc[1, 'median_door_to_provider']):.1f}**",
        f"at **{pct(band.loc[3, 'lwbs_rate_pct'])}** LWBS and an **{float(band.loc[3, 'median_door_to_provider']):.1f}**-minute median wait",
        f"calls for **{int(cap.loc[2, 'added_provider_hours_per_week'])}** extra provider-hours a week",
        f"adds **{int(opt.loc[2, 'added_provider_hours_per_week'])}** provider-hours and covers **{int(opt.loc[2, 'peak_cells_covered'])}** of the {int(opt.loc[2, 'peak_cells_total'])} peak cells",
        f"at {missed['arrivals_per_hour'].min():.2f} to {missed['arrivals_per_hour'].max():.2f} an hour",
        f"covers **{int(opt.loc[4, 'peak_cells_covered'])}** but costs **{int(opt.loc[4, 'added_provider_hours_per_week'])}** hours",
        f"at **{float(opt.loc[4, 'arrivals_per_added_provider_hour']):.2f}** arrivals per added hour against **{float(opt.loc[2, 'arrivals_per_added_provider_hour']):.2f}**",
        f"reads {pct(opt.loc[1, 'pct_of_weekly_arrivals_covered'])} for the peak cells where the visit-count table reads {pct(band.loc[4, 'pct_of_arrivals'])}",
        f"cell-by-cell correlation of **{yr_corr:.2f}**",
        f"There were **{len(p24)}** peak cells in 2024 and **{len(p25)}** in 2025, but only **{len(p24 & p25)}** appear in both years",
        f"only **{len(clear)}** of the 15 peak cells are clearly above 0.80: Monday {clear_txt}",
        f"LWBS rate (**{pct(wd.loc['Mon', 'lwbs_rate_pct'])}**, tied for the lowest of the week)",
        f"An average of {float(chk['mean_arrivals_per_day']):.2f} arrivals a day hides a range from {float(low['arrivals_per_hour']):.2f} to {float(top['arrivals_per_hour']):.2f} arrivals an hour",
        f"that is {int(opt.loc[2, 'added_provider_hours_per_week'])} extra provider-hours a week covering {int(opt.loc[2, 'peak_cells_covered'])} of the {int(opt.loc[2, 'peak_cells_total'])} peak hours",
        f"ranges from {int(cap.loc[3, 'added_provider_hours_per_week'])} to {int(cap.loc[1, 'added_provider_hours_per_week'])} hours a week",
        f"(now {pct(opt.loc[2, 'lwbs_rate_in_covered_hours_pct'])})",
    ]
    assert float(wd.loc["Mon", "lwbs_rate_pct"]) == float(wd["lwbs_rate_pct"].min())
    for name, row in wd.iterrows():
        required.append(
            f"| {name} | {int(row['calendar_days'])} | {int(row['visits']):,} | {float(row['arrivals_per_day']):.2f} | "
            f"{float(row['index_vs_average_day']):.2f} | {pct(row['lwbs_rate_pct'])} | {float(row['median_door_to_provider']):.1f} |"
        )
    for _, row in pk.head(4).iterrows():
        required.append(
            f"| {int(row['peak_rank'])} | {row['weekday']} {int(row['hour']):02d}:00 | {float(row['arrivals_per_hour']):.3f} | "
            f"{float(row['times_average_hour']):.2f} | {int(row['one_provider_utilization_pct'])}% | {pct(row['lwbs_rate_pct'])} | "
            f"{float(row['median_door_to_provider']):.1f} |"
        )
    for _, row in band.iterrows():
        required.append(
            f"| {row['intensity_band']} | {int(row['hours_per_week'])} | {pct(row['pct_of_week'])} | {int(row['visits']):,} | "
            f"{pct(row['pct_of_arrivals'])} | {float(row['mean_arrivals_per_hour']):.2f} | {pct(row['lwbs_rate_pct'])} | "
            f"{float(row['median_door_to_provider']):.1f} | {pct(row['pct_seen_within_60'])} |"
        )
    for _, row in opt.iterrows():
        required.append(
            f"| {row['option_name']} | {int(row['added_provider_hours_per_week'])} | {int(row['peak_cells_covered'])} of {int(row['peak_cells_total'])} | "
            f"{pct(row['pct_of_weekly_arrivals_covered'])} | {float(row['arrivals_per_added_provider_hour']):.2f} | {pct(row['lwbs_rate_in_covered_hours_pct'])} |"
        )
    for _, row in cap.iterrows():
        required.append(
            f"| {float(row['capacity_per_provider_hour']):.2f} | {float(row['second_provider_threshold_per_hour']):.1f} | "
            f"{int(row['cells_needing_second_provider'])} | {pct(row['pct_of_arrivals_in_those_cells'])} | {int(row['added_provider_hours_per_week'])} |"
        )
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 011 README is missing numbers: {missing}"


def test_day011_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY011 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day011_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY011 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 011 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 011 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 011 notebook has error outputs"


DAY012 = "day-012-ed-arrivals-14-day-forecast"


def test_day012_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY012 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["ed_visits"]) == 8000
    assert int(chk["arrivals_in_series"]) == 8000
    assert int(chk["calendar_days"]) == 731
    assert int(chk["zero_arrival_days"]) == 0
    assert int(chk["null_arrival_ts"]) == 0

    daily = r["daily_series"]
    assert len(daily) == 731 and int(daily["arrivals"].sum()) == 8000
    assert int(r["monthly_trend"]["arrivals"].sum()) == 8000
    assert len(r["monthly_trend"]) == 24

    wf = r["weekday_factors"].set_index("weekday")
    assert int(wf["calendar_days"].sum()) == 731
    assert float(wf.loc["Mon", "weekday_factor"]) == 1.363

    hold = r["holdout_forecasts"]
    assert len(hold) == 14
    assert (hold["date"].min(), hold["date"].max()) == ("2025-12-18", "2025-12-31")

    ha = r["holdout_accuracy"].set_index("method_order")
    assert (ha["forecast_days"] == 14).all()
    assert int(ha.loc[1, "actual_total"]) == int(hold["actual"].sum()) == 159
    assert float(ha.loc[1, "mae"]) == 3.93

    ra = r["rolling_accuracy"].set_index("method_order")
    assert (ra["folds"] == 26).all() and (ra["forecast_days"] == 364).all()
    assert int(ra.loc[ra["mae_rank"] == 1].index[0]) == 4, "forward forecast assumes method 4 wins the backtest"
    assert float(ra.loc[4, "mae"]) == 2.68 and float(ra.loc[1, "mae"]) == 3.84
    assert int(ra["folds_best"].sum()) >= 26

    folds = r["rolling_folds"]
    assert len(folds) == 26
    assert (folds["window_start"].min(), folds["window_end"].max()) == ("2025-01-02", "2025-12-31")
    assert int(folds["actual_total"].sum()) == int(daily.loc[daily["date"] >= "2025-01-02", "arrivals"].sum())

    ic = r["interval_check"]
    assert list(ic["error_days"]) == [364, 350]
    assert float(ic.iloc[0]["coverage_pct"]) == 80.2

    fc = r["forecast_14d"]
    assert len(fc) == 14
    assert (fc["date"].iloc[0], fc["date"].iloc[-1]) == ("2026-01-01", "2026-01-14")
    assert (fc["lower_80"] <= fc["forecast"]).all() and (fc["forecast"] <= fc["upper_80"]).all()
    assert round(float(fc["forecast"].sum()), 1) == 161.2


def test_day012_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Backtest MAE for all five methods and the forward forecast recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY012 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        ed = pd.read_sql("SELECT arrival_ts FROM fact_ed_visit", conn, parse_dates=["arrival_ts"])
    s = ed.groupby(ed["arrival_ts"].dt.normalize()).size()
    s = s.reindex(pd.date_range(s.index.min(), s.index.max(), freq="D"), fill_value=0).astype(float)

    def methods(train: pd.Series, idx: pd.DatetimeIndex) -> list[np.ndarray]:
        f = (train.groupby(train.index.day_of_week).mean() / train.mean()).reindex(idx.day_of_week).to_numpy()
        ma28 = train.iloc[-28:].mean()
        t = train.iloc[-91:]
        slope, intercept = np.polyfit(np.arange(-len(t), 0), t.to_numpy(), 1)
        step = np.arange(len(idx))
        return [
            np.repeat(train.iloc[-1], len(idx)),
            train.to_numpy()[len(train) + step - 7 * (step // 7 + 1)],
            np.repeat(ma28, len(idx)),
            ma28 * f,
            (intercept + slope * step) * f,
        ]

    errs: list[list[np.ndarray]] = [[] for _ in range(5)]
    for fold in range(26):
        o = len(s) - 14 - 14 * fold
        actual = s.iloc[o:o + 14]
        for i, fc in enumerate(methods(s.iloc[:o], actual.index)):
            errs[i].append(fc - actual.to_numpy())
    mae = [np.abs(np.concatenate(e)).mean() for e in errs]
    ra = r["rolling_accuracy"].sort_values("method_order")
    assert np.allclose(np.round(mae, 2), ra["mae"].to_numpy())
    hold_mae = [np.abs(e[0]).mean() for e in errs]
    assert np.allclose(np.round(hold_mae, 2), r["holdout_accuracy"].sort_values("method_order")["mae"].to_numpy())

    # Forward forecast and its 80% band (nearest-rank percentiles of actual - forecast for method 4).
    resid = np.sort(-np.concatenate(errs[3]))
    p10, p90 = resid[int(np.ceil(0.10 * len(resid))) - 1], resid[int(np.ceil(0.90 * len(resid))) - 1]
    idx = pd.date_range(s.index.max() + pd.Timedelta(days=1), periods=14, freq="D")
    point = methods(s, idx)[3]
    fc = r["forecast_14d"]
    assert np.allclose(point.round(1), fc["forecast"].to_numpy())
    assert np.allclose((point + p10).clip(min=0).round(1), fc["lower_80"].to_numpy())
    assert np.allclose((point + p90).round(1), fc["upper_80"].to_numpy())


def test_day012_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY012
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def f2(v) -> str:
        return f"{float(v) + 0.0:.2f}"

    chk = r["cohort_check"].iloc[0]
    tc = r["trend_check"].iloc[0]
    wf = r["weekday_factors"].set_index("weekday")
    hold = r["holdout_forecasts"]
    ha = r["holdout_accuracy"].set_index("method_order")
    ra = r["rolling_accuracy"].set_index("method_order")
    ic = r["interval_check"]
    fc = r["forecast_14d"]
    mon = fc[fc["weekday"] == "Mon"].iloc[0]
    sun = fc[fc["weekday"] == "Sun"].iloc[0]
    skill = f"{100 * float(ra.loc[4, 'skill_vs_naive']):.0f}%"
    pre = ic.iloc[1]
    inside = round(float(pre["coverage_pct"]) * int(pre["days_checked"]) / 100)

    required = [
        f"**{int(chk['ed_visits']):,}** visits across **{int(chk['calendar_days'])}** calendar days, **{int(chk['zero_arrival_days'])}** days without an arrival",
        f"averages **{float(chk['mean_arrivals_per_day']):.2f}** arrivals a day, ranging from {int(chk['min_arrivals_day'])} to {int(chk['max_arrivals_day'])}",
        f"Arrivals averaged **{f2(tc['arrivals_per_day_2024'])}** a day in 2024 and **{f2(tc['arrivals_per_day_2025'])}** in 2025 (**{pct(tc['change_2025_vs_2024_pct'])}**)",
        f"slope over both years is **{f2(tc['full_period_slope_per_day_per_year'])}** arrivals a day per year",
        f"between **{f2(tc['lowest_month_per_day'])}** and **{f2(tc['highest_month_per_day'])}**",
        f"**Holdout ({hold['date'].min()} to {hold['date'].max()}, {int(hold['actual'].sum())} arrivals).**",
        f"under-forecast the fortnight by {int(ha.loc[1, 'actual_total'] - ha.loc[1, 'forecast_total'])} visits",
        f"started from an {int(hold['naive_last_day'].iloc[0])}-arrival day",
        f"MAE {f2(ra.loc[4, 'mae'])} arrivals a day vs {f2(ra.loc[1, 'mae'])} for the naive guess, a {skill} cut",
        f"best method in **{int(ra.loc[4, 'folds_best'])}** of 26 windows and beat naive in **{int(ra.loc[4, 'folds_beating_naive'])}**",
        f"barely beats naive ({f2(ra.loc[2, 'mae'])})",
        f"Adding a 91-day trend gives **{f2(ra.loc[5, 'mae'])}**",
        f"the last 28 days' mean, **{f2(fc['base_ma28'].iloc[0])}** arrivals a day",
        f"(**{f2(ic.iloc[0]['err_p10'])}** to **+{f2(ic.iloc[0]['err_p90'])}** arrivals), which cover **{pct(ic.iloc[0]['coverage_pct'])}** of the {int(ic.iloc[0]['days_checked'])} backtest days",
        f"the forecast totals **{float(fc['forecast'].sum()):.1f}** arrivals",
        f"covers **{pct(pre['coverage_pct'])}** of the {int(pre['days_checked'])} days ({inside} of {int(pre['days_checked'])})",
        f"missed by {f2(ra.loc[1, 'mae'])} arrivals a day across 2025; a 28-day average × weekday factor missed by {f2(ra.loc[4, 'mae'])}, {skill} less",
        f"Expect about {float(mon['forecast']):.1f} arrivals on the next two Mondays against {float(sun['forecast']):.1f} on Sundays",
        f"a {float(mon['forecast']):.1f} Monday can plausibly run anywhere from {float(mon['lower_80']):.1f} to {float(mon['upper_80']):.1f}",
    ]
    for name, row in wf.iterrows():
        required.append(f"| {name} | {int(row['calendar_days'])} | {float(row['arrivals_per_day']):.2f} | {float(row['weekday_factor']):.3f} |")
    for _, row in ha.iterrows():
        required.append(
            f"| {row['method']} | {f2(row['mae'])} | {pct(row['mape_pct'])} | {f2(row['bias'])} | "
            f"{float(row['forecast_total']):.1f} | {float(row['skill_vs_naive']):.3f} |"
        )
    for _, row in ra.iterrows():
        required.append(
            f"| {row['method']} | {f2(row['mae'])} | {pct(row['mape_pct'])} | {f2(row['bias'])} | "
            f"{float(row['skill_vs_naive']):.3f} | {int(row['folds_best'])} | {int(row['folds_beating_naive'])} |"
        )
    for _, row in fc.head(7).iterrows():
        required.append(
            f"| {row['date']} | {row['weekday']} | {float(row['forecast']):.1f} | {float(row['lower_80']):.1f}–{float(row['upper_80']):.1f} |"
        )
    # The second week repeats the first.
    assert fc["forecast"].iloc[:7].tolist() == fc["forecast"].iloc[7:].tolist()
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 012 README is missing numbers: {missing}"


def test_day012_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY012 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day012_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY012 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 012 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 012 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 012 notebook has error outputs"


DAY013 = "day-013-late-missed-medication-admin-by-shift"


def test_day013_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY013 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["scheduled_doses"]) == 20410
    assert int(chk["given_doses"] + chk["late_doses"] + chk["missed_doses"] + chk["refused_doses"]) == 20410
    for col in ("doses_without_order", "doses_on_cancelled_orders", "given_without_time", "missed_with_time",
                "minutes_mismatch", "late_within_60", "given_after_60"):
        assert int(chk[col]) == 0, col
    assert int(chk["facilities"]) == 1

    h = r["hourly"]
    assert list(h["hour"]) == list(range(24))
    assert int(h["doses"].sum()) == 20410
    night = h[h["shift_8h"] == "night"]
    assert sorted(night["hour"]) == [0, 1, 2, 3, 4, 5, 6, 23]
    assert float(night["late_or_missed_pct"].min()) > float(h[h["shift_8h"] != "night"]["late_or_missed_pct"].max())

    s = r["shift_summary"].set_index("shift")
    assert int(s["doses"].sum()) == 20410
    assert int(s["late_or_missed"].sum()) == int(chk["late_doses"] + chk["missed_doses"])
    assert float(s.loc["night", "late_or_missed_pct"]) == 25.5
    assert float(s.loc["day", "late_or_missed_pct"]) == 10.4
    assert float(s.loc["night", "ratio_vs_daytime"]) == 2.44
    assert abs(float(s.loc["day", "excess_vs_daytime_rate"] + s.loc["evening", "excess_vs_daytime_rate"])) < 0.2
    assert abs(float(s["share_of_late_or_missed_pct"].sum()) - 100) < 0.2

    d = r["shift_definitions"]
    for scheme, g in d.groupby("scheme"):
        assert int(g["doses"].sum()) == 20410, scheme
    seg = r["night_gap_by_segment"].set_index("segment")
    assert int(seg.loc["High-alert drugs", "night_doses"] + seg.loc["Other drugs", "night_doses"]) == int(seg.loc["All doses", "night_doses"])
    assert int(seg.loc["2024", "daytime_doses"] + seg.loc["2025", "daytime_doses"]) == int(seg.loc["All doses", "daytime_doses"])
    assert (seg["night_ratio"] > 2.0).all()

    dc = r["night_by_drug_class"]
    assert int(dc["night_doses"].sum()) == int(s.loc["night", "doses"])
    lm = r["late_minutes"]
    assert int(lm["late_doses"].sum()) == int(chk["late_doses"])
    wb = r["weekly_burden"].iloc[0]
    assert abs(float(wb["excess_two_years"]) - float(s.loc["night", "excess_vs_daytime_rate"])) <= 1


def test_day013_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Shift rates, segment counts and late-dose medians recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY013 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        a = pd.read_sql(
            "SELECT a.scheduled_at, a.admin_status, a.minutes_from_schedule, o.is_high_alert "
            "FROM fact_medication_admin a JOIN fact_medication_order o ON o.med_order_id = a.med_order_id",
            conn,
            parse_dates=["scheduled_at"],
        )
    a["hour"] = a["scheduled_at"].dt.hour
    a["failed"] = a["admin_status"].isin(["late", "missed"])
    a["shift"] = np.select([(a["hour"] >= 23) | (a["hour"] < 7), a["hour"] < 15], ["night", "day"], "evening")
    s = r["shift_summary"].set_index("shift")
    for shift, g in a.groupby("shift"):
        assert len(g) == int(s.loc[shift, "doses"])
        assert int(g["failed"].sum()) == int(s.loc[shift, "late_or_missed"])
        late = g.loc[g["admin_status"] == "late", "minutes_from_schedule"]
        assert float(late.median()) == float(r["late_minutes"].set_index("shift").loc[shift, "median_minutes_late"])
    ha = a[(a["is_high_alert"] == 1) & (a["shift"] == "night")]
    seg = r["night_gap_by_segment"].set_index("segment")
    assert len(ha) == int(seg.loc["High-alert drugs", "night_doses"])
    assert int(ha["failed"].sum()) == int(seg.loc["High-alert drugs", "night_late_or_missed"])


def test_day013_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY013
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    h = r["hourly"].set_index("hour")
    s = r["shift_summary"].set_index("shift")
    d = r["shift_definitions"]
    seg = r["night_gap_by_segment"].set_index("segment")
    dc = r["night_by_drug_class"]
    lm = r["late_minutes"].set_index("shift")
    wb = r["weekly_burden"].iloc[0]
    night_h = h[h["shift_8h"] == "night"]["late_or_missed_pct"]
    day_h = h[h["shift_8h"] != "night"]["late_or_missed_pct"]
    n, dy, ev = s.loc["night"], s.loc["day"], s.loc["evening"]

    required = [
        f"**{int(chk['scheduled_doses']):,}** scheduled doses on **{int(chk['orders_with_doses']):,}** orders across **{int(chk['stays']):,}** stays",
        f"**{int(chk['given_doses']):,}** were given on time, **{int(chk['late_doses']):,}** late, **{int(chk['missed_doses']):,}** missed and **{int(chk['refused_doses']):,}** refused",
        f"overall late-or-missed rate of **{pct(chk['late_or_missed_pct'])}**",
        f"(**{int(chk['minutes_mismatch'])}** mismatches)",
        f"**Night doses are late or missed {float(n['ratio_vs_daytime']):.2f}× as often as daytime doses.**",
        f"but **{pct(n['share_of_late_or_missed_pct'])}** of the late or missed ones",
        f"**{pct(n['late_pct'])}** of night doses are late (vs {pct(dy['late_pct'])} day)",
        f"**{pct(n['missed_pct'])}** are missed (vs {pct(dy['missed_pct'])} day)",
        f"missed doses run **{float(n['missed_ratio_vs_daytime']):.2f}×** the daytime rate",
        f"({pct(n['refused_pct'])} vs {pct(dy['refused_pct'])})",
        f"night **{wilson(int(n['late_or_missed']), int(n['doses']))}**",
        f"day **{wilson(int(dy['late_or_missed']), int(dy['doses']))}**",
        f"evening **{wilson(int(ev['late_or_missed']), int(ev['doses']))}**",
        f"(**{pct(night_h.min())}** at {int(night_h.idxmin()):02d}:00)",
        f"(**{pct(day_h.max())}** at {int(day_h.idxmax()):02d}:00)",
        f"the peak is {int(h['late_or_missed_pct'].idxmax()):02d}:00 at **{pct(h['late_or_missed_pct'].max())}**",
        f"**{int(seg.loc['High-alert drugs', 'night_late_or_missed'])}** of their **{int(seg.loc['High-alert drugs', 'night_doses']):,}** night doses",
        f"night rates run from **{pct(dc['night_pct'].min())}** ({dc.loc[dc['night_pct'].idxmin(), 'drug_class']})",
        f"to **{pct(dc['night_pct'].max())}** ({dc.loc[dc['night_pct'].idxmax(), 'drug_class']})",
        f"**{float(lm.loc['day', 'median_minutes_late']):.0f}** minutes late on day shift, **{float(lm.loc['evening', 'median_minutes_late']):.0f}** on evening and **{float(lm.loc['night', 'median_minutes_late']):.0f}** on night",
        f"Night averages **{float(wb['night_doses_per_week']):.1f}** scheduled doses a week and **{float(wb['night_late_or_missed_per_week']):.1f}** late or missed ones",
        f"at the daytime rate it would be **{float(wb['expected_at_daytime_rate_per_week']):.1f}**",
        f"an excess of **{float(wb['excess_per_week']):.1f}** a week, or **{int(wb['excess_two_years'])}** doses over the two years, **{int(wb['excess_missed_two_years'])}** of them missed outright",
        f"about {float(wb['excess_per_week']):.1f} late or missed doses a week ({int(wb['excess_two_years'])} over two years)",
        f"({int(seg.loc['High-alert drugs', 'night_late_or_missed'])} late or missed over two years)",
        f"the overnight block at {float(n['ratio_vs_daytime']):.2f}× daytime",
    ]
    for shift, row in s.iterrows():
        required.append(
            f"| {shift.capitalize()} | {row['hours']} | {int(row['doses']):,} | {int(row['late']):,} | {int(row['missed']):,} | "
            f"{int(row['refused']):,} | {pct(row['late_or_missed_pct'])} | {pct(row['share_of_doses_pct'])} | {pct(row['share_of_late_or_missed_pct'])} |"
        )
    for _, row in d[(d["scheme"] == "12-hour") | (d["shift"] == "night")].iterrows():
        required.append(
            f"| {row['scheme']} | {row['shift']} | {row['hours']} | {int(row['doses']):,} | {pct(row['late_or_missed_pct'])} | {float(row['ratio_vs_day']):.2f} |"
        )
    d12 = d[d["scheme"] == "12-hour"].set_index("shift")
    d8 = d[d["scheme"] == "8-hour"].set_index("shift")
    required.append(f"looks like {float(d12.loc['night', 'ratio_vs_day']):.1f}× instead of {float(d8.loc['night', 'ratio_vs_day']):.1f}×")
    for name, row in seg.iterrows():
        required.append(
            f"| {name} | {int(row['daytime_doses']):,} | {int(row['night_doses']):,} | {pct(row['daytime_pct'])} | {pct(row['night_pct'])} | "
            f"{float(row['gap_points']):.1f} | {float(row['night_ratio']):.2f} |"
        )
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 013 README is missing numbers: {missing}"


def test_day013_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY013 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day013_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY013 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 013 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 013 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 013 notebook has error outputs"


DAY014 = "day-014-high-alert-order-cancellation-rate"


def test_day014_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY014 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["orders"]) == 15396
    assert int(chk["completed_orders"] + chk["discontinued_orders"] + chk["cancelled_orders"]) == 15396
    assert int(chk["cancelled_orders"]) == 3410
    assert float(chk["cancelled_pct"]) == 22.1
    for col in ("other_status", "orders_without_drug", "drug_attribute_mismatch", "orders_without_stay",
                "ordered_outside_stay", "cancelled_with_doses", "active_without_doses", "cost_mismatch"):
        assert int(chk[col]) == 0, col
    assert int(chk["facilities"]) == 1
    assert int(chk["drugs_ordered"]) == 30

    hs = r["high_alert_summary"].set_index("drug_group")
    assert int(hs["orders"].sum()) == 15396
    assert int(hs["cancelled"].sum()) == 3410
    assert int(hs["drugs"].sum()) == 30
    assert float(hs.loc["High-alert", "cancelled_pct"]) == 26.2
    assert float(hs.loc["Other", "cancelled_pct"]) == 20.2
    assert float(hs.loc["High-alert", "ratio_vs_other"]) == 1.30
    assert float(hs.loc["High-alert", "excess_vs_other_rate"]) == 296.8
    assert abs(float(hs["share_of_cancelled_pct"].sum()) - 100) < 0.2

    dc = r["by_drug_class"]
    assert int(dc["orders"].sum()) == 15396
    assert int(dc["cancelled"].sum()) == 3410
    top3 = dc.sort_values("rank_highest").head(3)
    assert set(top3["drug_group"]) == {"High-alert"}
    assert set(top3["drug_class"]) == {"opioid", "antidiabetic", "anticoagulant"}

    bd = r["by_drug"]
    assert len(bd) == 30
    assert set(bd.sort_values("cancelled_pct", ascending=False).head(9)["drug_group"]) == {"High-alert"}

    wc = r["within_class"].set_index("drug_class")
    assert sorted(wc.index) == ["antibiotic", "antidiabetic"]
    assert (wc["ratio"] > 1).all()

    seg = r["gap_by_segment"].set_index("segment")
    for a, b in (("IV route", "Oral route"), ("Ordered 07:00-22:59", "Ordered 23:00-06:59"),
                 ("Weekday (Mon-Fri)", "Weekend (Sat-Sun)"), ("2024", "2025")):
        for col in ("ha_orders", "ha_cancelled", "other_orders", "other_cancelled"):
            assert int(seg.loc[a, col] + seg.loc[b, col]) == int(seg.loc["All orders", col]), (a, col)
    assert (seg["ratio"] > 1.1).all()

    bc = r["by_condition"]
    assert int(bc["orders"].sum()) == 15396
    assert (bc["ratio"] > 1).all()

    op = r["order_profile"]
    assert int(op["orders"].sum()) == 15396
    wb = r["weekly_burden"].iloc[0]
    assert abs(float(wb["excess_two_years"]) - float(hs.loc["High-alert", "excess_vs_other_rate"])) <= 1


def test_day014_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Group, class and segment rates and order-profile medians recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY014 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        o = pd.read_sql(
            "SELECT o.order_status, o.route, o.ordered_at, d.drug_class, d.is_high_alert, s.admission_date "
            "FROM fact_medication_order o JOIN dim_drug d ON d.drug_id = o.drug_id "
            "JOIN fact_inpatient_stay s ON s.stay_id = o.stay_id",
            conn,
            parse_dates=["ordered_at", "admission_date"],
        )
    o["cancelled"] = o["order_status"].eq("cancelled")
    o["group"] = np.where(o["is_high_alert"] == 1, "High-alert", "Other")
    hs = r["high_alert_summary"].set_index("drug_group")
    for grp, g in o.groupby("group"):
        assert len(g) == int(hs.loc[grp, "orders"])
        assert int(g["cancelled"].sum()) == int(hs.loc[grp, "cancelled"])
    dc = r["by_drug_class"].set_index(["drug_class", "drug_group"])
    for key, g in o.groupby(["drug_class", "group"]):
        assert int(g["cancelled"].sum()) == int(dc.loc[key, "cancelled"]), key
    seg = r["gap_by_segment"].set_index("segment")
    iv = o[o["route"] == "IV"]
    assert int(iv.loc[iv["is_high_alert"] == 1, "cancelled"].sum()) == int(seg.loc["IV route", "ha_cancelled"])
    hour = o["ordered_at"].dt.hour
    night = o[(hour >= 23) | (hour < 7)]
    assert int((night["is_high_alert"] == 0).sum()) == int(seg.loc["Ordered 23:00-06:59", "other_orders"])
    o["hours"] = (o["ordered_at"] - o["admission_date"]).dt.total_seconds() / 3600
    o["outcome"] = np.where(o["cancelled"], "cancelled", "not cancelled")
    op = r["order_profile"].set_index(["drug_group", "outcome"])
    for key, g in o.groupby(["group", "outcome"]):
        assert abs(round(float(g["hours"].median()), 1) - float(op.loc[key, "median_hours_from_admission"])) <= 0.05, key


def test_day014_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY014
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    hs = r["high_alert_summary"].set_index("drug_group")
    ha, ot = hs.loc["High-alert"], hs.loc["Other"]
    dc = r["by_drug_class"]
    dci = dc.set_index(["drug_class", "drug_group"])
    other_cls = dc[dc["drug_group"] == "Other"]
    bd = r["by_drug"]
    top = bd.sort_values("cancelled_pct", ascending=False).iloc[0]
    ator = bd.set_index("drug_name").loc["atorvastatin"]
    wc = r["within_class"].set_index("drug_class")
    seg = r["gap_by_segment"].set_index("segment")
    bc = r["by_condition"]
    op = r["order_profile"].set_index(["drug_group", "outcome"])
    wb = r["weekly_burden"].iloc[0]

    required = [
        f"**{int(chk['orders']):,}** orders on **{int(chk['stays']):,}** stays for **{int(chk['patients']):,}** patients, across **{int(chk['drugs_ordered'])}** drugs",
        f"**{int(chk['completed_orders']):,}** orders were completed, **{int(chk['discontinued_orders']):,}** discontinued and **{int(chk['cancelled_orders']):,}** cancelled",
        f"overall cancellation rate of **{pct(chk['cancelled_pct'])}**",
        f"(**{int(chk['drug_attribute_mismatch'])}** mismatches)",
        f"**High-alert orders are cancelled {float(ha['ratio_vs_other']):.2f}× as often as other orders.**",
        f"The gap is **{float(ha['gap_points']):.1f}** points",
        f"high-alert **{wilson(int(ha['cancelled']), int(ha['orders']))}**",
        f"other **{wilson(int(ot['cancelled']), int(ot['orders']))}**",
        f"Opioids (**{pct(dci.loc[('opioid', 'High-alert'), 'cancelled_pct'])}**)",
        f"high-alert antidiabetics (insulins, **{pct(dci.loc[('antidiabetic', 'High-alert'), 'cancelled_pct'])}**)",
        f"anticoagulants (**{pct(dci.loc[('anticoagulant', 'High-alert'), 'cancelled_pct'])}**)",
        f"lower at **{pct(dci.loc[('antibiotic', 'High-alert'), 'cancelled_pct'])}**",
        f"from **{pct(other_cls['cancelled_pct'].min())}** ({other_cls.loc[other_cls['cancelled_pct'].idxmin(), 'drug_class']})",
        f"to **{pct(other_cls['cancelled_pct'].max())}** ({other_cls.loc[other_cls['cancelled_pct'].idxmax(), 'drug_class']})",
        f"led by {top['drug_name']} at **{pct(top['cancelled_pct'])}**",
        f"atorvastatin (**{pct(ator['cancelled_pct'])}**)",
        f"Insulin orders are cancelled **{pct(wc.loc['antidiabetic', 'ha_cancelled_pct'])}** of the time against **{pct(wc.loc['antidiabetic', 'other_cancelled_pct'])}** for metformin ({float(wc.loc['antidiabetic', 'ratio']):.2f}×)",
        f"vancomycin **{pct(wc.loc['antibiotic', 'ha_cancelled_pct'])}** against **{pct(wc.loc['antibiotic', 'other_cancelled_pct'])}** for cefazolin ({float(wc.loc['antibiotic', 'ratio']):.2f}×)",
        f"only {int(seg.loc['IV route', 'other_orders'])} IV orders are for routine drugs",
        f"from **{float(bc['ratio'].min()):.2f}** ({bc.loc[bc['ratio'].idxmin(), 'principal_condition']})",
        f"to **{float(bc['ratio'].max()):.2f}** ({bc.loc[bc['ratio'].idxmax(), 'principal_condition']})",
        f"median **{float(op.loc[('High-alert', 'cancelled'), 'median_hours_from_admission']):.1f}** hours after admission",
        f"(**{float(op.loc[('High-alert', 'not cancelled'), 'median_hours_from_admission']):.1f}**)",
        f"average **{float(wb['ha_orders_per_week']):.1f}** orders a week and **{float(wb['ha_cancelled_per_week']):.1f}** cancellations",
        f"at the other-drug rate it would be **{float(wb['expected_at_other_rate_per_week']):.1f}**",
        f"an excess of **{float(wb['excess_per_week']):.1f}** a week, or **{int(wb['excess_two_years'])}** orders over the two years",
        f"**${float(wb['ha_cancelled_estimated_cost']):,.2f}**",
        f"At {pct(ha['cancelled_pct'])} vs {pct(ot['cancelled_pct'])} for other drugs",
        f"but {pct(ha['share_of_cancelled_pct'])} of cancellations",
        f"led by {top['drug_name']} at {pct(top['cancelled_pct'])}",
        f"about {float(wb['excess_per_week']):.1f} extra high-alert cancellations a week ({int(wb['excess_two_years'])} over two years)",
    ]
    for grp, row in hs.iterrows():
        required.append(
            f"| {grp} | {int(row['drugs'])} | {int(row['orders']):,} | {pct(row['completed_pct'])} | {pct(row['discontinued_pct'])} | "
            f"{int(row['cancelled']):,} | {pct(row['cancelled_pct'])} | {pct(row['share_of_orders_pct'])} | {pct(row['share_of_cancelled_pct'])} |"
        )
    for (cls, grp), row in dci.iterrows():
        if grp == "High-alert" or cls in wc.index:
            required.append(
                f"| {cls} | {grp} | {int(row['orders']):,} | {pct(row['cancelled_pct'])} | {float(row['ratio_vs_other']):.2f} |"
            )
    for name, row in seg.iterrows():
        required.append(
            f"| {name} | {int(row['ha_orders']):,} | {int(row['other_orders']):,} | {pct(row['ha_cancelled_pct'])} | "
            f"{pct(row['other_cancelled_pct'])} | {float(row['gap_points']):.1f} | {float(row['ratio']):.2f} |"
        )
    missing = sorted({item for item in required if item not in readme})
    assert not missing, f"Day 014 README is missing numbers: {missing}"


def test_day014_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY014 / "chart.png"
    if not chart.exists():
        pytest.skip("chart.png not built yet; run python run_all.py first")
    assert chart.stat().st_size > 10_000, "chart.png looks too small to be a real figure"


def test_day014_notebook_has_outputs(repo_root: Path) -> None:
    import nbformat

    path = repo_root / "days" / DAY014 / "analysis.ipynb"
    if not path.exists():
        pytest.fail("Day 014 notebook is missing")
    nb = nbformat.read(path, as_version=4)
    code_cells = [c for c in nb.cells if c.cell_type == "code"]
    executed = [c for c in code_cells if c.get("outputs")]
    if not executed:
        pytest.skip("notebook has not been executed yet; run python run_all.py first")
    assert len(executed) >= 3, "Expected executed outputs in the Day 014 notebook"
    errors = [o for c in code_cells for o in c.get("outputs", []) if o.get("output_type") == "error"]
    assert not errors, "Day 014 notebook has error outputs"


DAY015 = "day-015-generic-substitution-opportunity"


def test_day015_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY015 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["orders"]) == 15396
    assert int(chk["dispensed_orders"]) == 11986
    assert int(chk["drugs_ordered"]) == 30
    assert int(chk["brand_products"]) == 3
    assert int(chk["substitutable_molecules"]) == 2
    for col in ("pairs_split_across_classes", "orders_without_drug", "drug_attribute_mismatch",
                "cost_mismatch", "bad_quantity_or_price"):
        assert int(chk[col]) == 0, col

    bo = r["brand_share_overall"].set_index("product_type")
    assert int(bo["orders"].sum()) == 11986
    assert abs(float(bo["spend"].sum()) - float(chk["dispensed_spend"])) < 0.05
    assert float(bo.loc["Brand", "share_of_orders_pct"]) == 8.3
    assert float(bo.loc["Brand", "share_of_spend_pct"]) == 61.5

    bc = r["by_class"]
    assert sorted(bc["drug_class"]) == ["anticoagulant", "antidiabetic", "statin"]
    assert abs(float(bc["brand_spend"].sum()) - float(bo.loc["Brand", "spend"])) < 0.05

    ps = r["pair_savings"].set_index("molecule")
    assert sorted(ps.index) == ["insulin lispro", "rosuvastatin"]
    assert (ps["price_ratio"] > 1).all()
    assert (ps["savings_two_years"] > 0).all()
    for m, row in ps.iterrows():
        assert abs(float(row["brand_spend"] - row["brand_units_at_generic_price"] - row["savings_two_years"])) < 0.02, m
        assert abs(float(row["savings_per_year"]) * 2 - float(row["savings_two_years"])) < 0.02, m
    assert float(ps.loc["insulin lispro", "savings_per_year"]) == 7670.08
    assert float(ps.loc["rosuvastatin", "savings_per_year"]) == 4658.38

    sc = r["savings_scenarios"].set_index("conversion_pct")
    assert abs(float(sc.loc[100, "savings_per_year"]) - float(ps["savings_per_year"].sum())) < 0.02
    for pct in (25, 50, 80):
        assert abs(float(sc.loc[pct, "savings_per_year"]) - float(sc.loc[100, "savings_per_year"]) * pct / 100) < 0.02

    by = r["by_year"]
    for m, g in by.groupby("molecule"):
        assert int(g["orders"].sum()) == int(ps.loc[m, "brand_orders"] + ps.loc[m, "generic_orders"]), m
        assert int(g["brand_orders"].sum()) == int(ps.loc[m, "brand_orders"]), m
    cond = r["by_condition"]
    assert int(cond["brand_orders"].sum()) == int(ps["brand_orders"].sum())

    bw = r["brand_without_generic"]
    assert list(bw["drug_name"]) == ["apixaban"]
    assert abs(float(bw["spend"].sum()) + float(ps["brand_spend"].sum()) - float(bo.loc["Brand", "spend"])) < 0.05


def test_day015_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Brand share, generic prices and savings recomputed from raw rows."""
    import sqlite3

    r = _result_map(repo_root / "days" / DAY015 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        o = pd.read_sql(
            "SELECT o.quantity, o.estimated_cost, o.order_status, d.drug_name, d.is_brand "
            "FROM fact_medication_order o JOIN dim_drug d ON d.drug_id = o.drug_id",
            conn,
        )
    o = o[o["order_status"] != "cancelled"].copy()
    o["molecule"] = o["drug_name"].str.replace(r" \((brand|generic)\)$", "", regex=True)
    ps = r["pair_savings"].set_index("molecule")
    for m, g in o[o["molecule"].isin(ps.index)].groupby("molecule"):
        br, ge = g[g["is_brand"] == 1], g[g["is_brand"] == 0]
        price = ge["estimated_cost"].sum() / ge["quantity"].sum()
        assert len(br) == int(ps.loc[m, "brand_orders"]) and len(ge) == int(ps.loc[m, "generic_orders"]), m
        assert round(price, 2) == float(ps.loc[m, "generic_price_per_unit"]), m
        assert abs(br["estimated_cost"].sum() - br["quantity"].sum() * price - float(ps.loc[m, "savings_two_years"])) < 0.01, m
    bo = r["brand_share_overall"].set_index("product_type")
    assert round(100 * o["is_brand"].mean(), 1) == float(bo.loc["Brand", "share_of_orders_pct"])


def test_day015_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY015
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def usd(v) -> str:
        return "$" + f"{float(v):,.2f}"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    bo = r["brand_share_overall"].set_index("product_type")
    ps = r["pair_savings"].set_index("molecule")
    sc = r["savings_scenarios"].set_index("conversion_pct")
    by = r["by_year"].set_index(["molecule", "order_year"])
    cond = r["by_condition"]
    bw = r["brand_without_generic"].iloc[0]
    full_two_years = float(ps["savings_two_years"].sum())

    required = [
        f"**{int(chk['orders']):,}** orders, of which **{int(chk['dispensed_orders']):,}** were dispensed, across **{int(chk['drugs_ordered'])}** drugs, **{int(chk['brand_products'])}** of them brand products",
        f"**{int(chk['substitutable_molecules'])}** molecules have both a brand and a generic",
        f"(**{int(chk['drug_attribute_mismatch'])}** mismatches)",
        f"**{usd(chk['dispensed_spend'])}** of estimated spend",
        f"**Brand products are {pct(bo.loc['Brand', 'share_of_orders_pct'])} of dispensed orders but {pct(bo.loc['Brand', 'share_of_spend_pct'])} of spend.**",
        f"**{usd(bo.loc['Brand', 'spend_per_unit'])}** a unit on average against **{usd(bo.loc['Generic', 'spend_per_unit'])}**",
        f"Brand insulin lispro takes **{pct(ps.loc['insulin lispro', 'brand_share_of_spend_pct'])}**",
        f"brand rosuvastatin **{pct(ps.loc['rosuvastatin', 'brand_share_of_spend_pct'])}**",
        f"remove **{pct(ps.loc['rosuvastatin', 'savings_pct_of_molecule_spend'])}**",
        f"(insulin lispro: **{pct(ps.loc['insulin lispro', 'savings_pct_of_molecule_spend'])}**)",
        f"A full like-for-like switch is worth **{usd(sc.loc[100, 'savings_per_year'])}** a year, about **{100 * full_two_years / float(chk['dispensed_spend']):.1f}%**",
        f"from **{pct(by.loc[('insulin lispro', '2024'), 'brand_share_of_orders_pct'])}** to **{pct(by.loc[('insulin lispro', '2025'), 'brand_share_of_orders_pct'])}** for insulin lispro",
        f"from **{pct(by.loc[('rosuvastatin', '2024'), 'brand_share_of_orders_pct'])}** to **{pct(by.loc[('rosuvastatin', '2025'), 'brand_share_of_orders_pct'])}** for rosuvastatin",
        f"from **{pct(cond['brand_share_of_orders_pct'].min())}** ({cond.loc[cond['brand_share_of_orders_pct'].idxmin(), 'principal_condition']})",
        f"to **{pct(cond['brand_share_of_orders_pct'].max())}** ({cond.loc[cond['brand_share_of_orders_pct'].idxmax(), 'principal_condition']})",
        f"**{int(bw['dispensed_orders'])}** dispensed orders and **{usd(bw['spend'])}** of spend (**{usd(bw['spend_per_year'])}** a year, **{pct(bw['share_of_all_spend_pct'])}** of all spend)",
        f"worth up to {usd(sc.loc[100, 'savings_per_year'])} a year",
        f"Insulin lispro carries {usd(ps.loc['insulin lispro', 'savings_per_year'])}",
        f"brand rosuvastatin costs {float(ps.loc['rosuvastatin', 'price_ratio']):.1f}× its generic",
        f"Apixaban ({pct(bw['share_of_all_spend_pct'])} of spend)",
    ]
    for _, row in r["by_class"].iterrows():
        required.append(
            f"| {row['drug_class']} | {int(row['orders']):,} | {pct(row['brand_share_of_orders_pct'])} | "
            f"{usd(row['brand_spend'])} | {pct(row['brand_share_of_spend_pct'])} |"
        )
    for m, row in ps.iterrows():
        n = int(row["brand_orders"] + row["generic_orders"])
        required.append(
            f"| {m} | {int(row['brand_orders'])} | {int(row['generic_orders'])} | "
            f"{pct(row['brand_share_of_orders_pct'])} ({wilson(int(row['brand_orders']), n)}) | "
            f"{usd(row['brand_price_per_unit'])} | {usd(row['generic_price_per_unit'])} | {float(row['price_ratio']):.1f}× | "
            f"{usd(row['brand_spend'])} | {usd(row['savings_two_years'])} | {usd(row['savings_per_year'])} |"
        )
    for p, row in sc.iterrows():
        required.append(f"| {int(p)}% | {usd(row['savings_per_year'])} |")
    missing = [s for s in required if s not in readme]
    assert not missing, "README figures not found:\n" + "\n".join(missing)


def test_day015_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY015 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day015_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY015 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY016 = "day-016-opioid-ordering-by-attending-specialty"


def test_day016_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY016 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["stays"]) == 2806
    assert int(chk["orders"]) == 15396
    assert int(chk["opioid_orders"]) == 1324
    assert int(chk["opioid_products"]) == 3
    assert int(chk["opioid_stays"]) == 1075
    assert int(chk["specialties_in_directory"]) == 5
    assert int(chk["specialties_attending"]) == 1
    assert int(chk["attending_providers"]) == 8
    for col in ("stays_without_provider", "orders_without_stay", "order_patient_mismatch",
                "orders_outside_stay", "drug_class_mismatch"):
        assert int(chk[col]) == 0, col
    assert int(chk["iv_hydrocodone_orders"]) == 173

    sp = r["by_specialty"].set_index("specialty")
    assert len(sp) == 5
    assert int(sp["stays"].sum()) == 2806
    assert int(sp.loc["Hospital Medicine", "stays"]) == 2806
    assert int(sp.loc["Hospital Medicine", "opioid_stays"]) == 1075
    assert float(sp.loc["Hospital Medicine", "opioid_stay_rate_pct"]) == 38.3
    assert int(sp["opioid_orders"].sum()) == 1324

    bc = r["by_condition"].set_index("principal_condition")
    assert int(bc["stays"].sum()) == 2806 and int(bc["opioid_stays"].sum()) == 1075
    assert int(bc["opioid_orders"].sum()) == 1324
    assert bc["opioid_stay_rate_pct"].idxmax() == "other_surgical"
    assert bc["opioid_stay_rate_pct"].idxmin() == "heart_failure"
    assert abs(float(bc["share_of_opioid_stays_pct"].sum()) - 100) < 0.3

    ba = r["by_attending"].set_index("provider_id")
    assert len(ba) == 8 and (ba["specialty"] == "Hospital Medicine").all()
    assert int(ba["stays"].sum()) == 2806 and int(ba["opioid_stays"].sum()) == 1075
    # Indirect standardization: expected counts add back to the observed total.
    assert abs(float(ba["expected_opioid_stays"].sum()) - 1075) < 0.5
    assert (ba["funnel_flag"] == "within limits").all()
    assert (ba["z"].abs() < 1.96).all()

    s = r["attending_spread"].iloc[0]
    assert int(s["outside_95"]) == 0 and int(s["outside_99_8"]) == 0
    assert float(s["lowest_raw_rate_pct"]) == float(ba["opioid_stay_rate_pct"].min())
    assert float(s["highest_raw_rate_pct"]) == float(ba["opioid_stay_rate_pct"].max())
    assert float(s["largest_abs_z"]) == float(ba["z"].abs().max())
    assert float(s["hospital_rate_pct"]) == 38.3

    mix = r["opioid_mix"]
    assert int(mix["orders"].sum()) == 1324
    assert int(mix.loc[mix["route_implausible"] == 1, "orders"].sum()) == 173

    mm = r["multimodal"].set_index("stay_group")
    assert int(mm["stays"].sum()) == 2806
    assert int(mm.loc["opioid stay", "stays"]) == 1075
    assert int(mm.loc["no opioid", "with_iv_opioid"]) == 0

    by = r["by_year"]
    assert int(by["stays"].sum()) == 2806 and int(by["opioid_stays"].sum()) == 1075


def test_day016_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Stay flags, condition rates, expected counts and z recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY016 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        o = pd.read_sql(
            "SELECT o.stay_id, d.drug_class FROM fact_medication_order o JOIN dim_drug d ON d.drug_id = o.drug_id",
            conn,
        )
        s = pd.read_sql("SELECT stay_id, provider_id, principal_condition FROM fact_inpatient_stay", conn)
    flag = (o["drug_class"] == "opioid").groupby(o["stay_id"]).max().astype(int).rename("op")
    s = s.join(flag, on="stay_id")
    s["p"] = s.groupby("principal_condition")["op"].transform("mean")
    g = s.groupby("provider_id").agg(obs=("op", "sum"), exp=("p", "sum"), v=("p", lambda p: (p * (1 - p)).sum()))
    z = (g["obs"] - g["exp"]) / np.sqrt(g["v"])
    ba = r["by_attending"].set_index("provider_id")
    assert (g["obs"] == ba["opioid_stays"]).all()
    assert np.allclose(g["exp"].round(1), ba["expected_opioid_stays"])
    assert np.allclose(z.round(2), ba["z"])
    cond = s.groupby("principal_condition")["op"].mean().mul(100).round(1)
    bc = r["by_condition"].set_index("principal_condition")
    assert (cond == bc.loc[cond.index, "opioid_stay_rate_pct"]).all()


def test_day016_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY016
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    hm = r["by_specialty"].set_index("specialty").loc["Hospital Medicine"]
    bc = r["by_condition"].set_index("principal_condition")
    s = r["attending_spread"].iloc[0]
    mix = r["opioid_mix"]
    mm = r["multimodal"].set_index("stay_group")
    by = r["by_year"].set_index("admit_year")
    hydro = 100 * mix.loc[mix["drug_name"] == "hydromorphone", "orders"].sum() / mix["orders"].sum()
    ratio = float(bc.loc["other_surgical", "opioid_stay_rate_pct"]) / float(bc.loc["heart_failure", "opioid_stay_rate_pct"])

    required = [
        f"**{int(chk['stays']):,}** stays (**{int(chk['patient_days']):,}** patient-days) and **{int(chk['orders']):,}** orders, **{int(chk['opioid_orders']):,}** of them for **{int(chk['opioid_products'])}** opioid products",
        f"(**{int(chk['orders_without_stay'])}** orphans)",
        f"(**{int(chk['order_patient_mismatch'])}** mismatches)",
        f"(**{int(chk['orders_outside_stay'])}** outside)",
        f"(**{int(chk['stays_without_provider'])}** missing)",
        f"**{int(chk['iv_hydrocodone_orders'])}** hydrocodone-acetaminophen orders are coded IV",
        f"**{pct(hm['opioid_stay_rate_pct'])} of stays had at least one opioid ordered** (**{int(hm['opioid_stays']):,}** of {int(hm['stays']):,})",
        f"**{float(hm['opioid_orders_per_100_patient_days']):.1f}** opioid orders per 100 patient-days",
        f"the rate is **{pct(hm['dispensed_opioid_stay_rate_pct'])}**",
        f"The directory lists **{int(chk['specialties_in_directory'])}** specialties, but **{int(chk['specialties_attending'])}** of them attends inpatients: Hospital Medicine, through **{int(chk['attending_providers'])}** hospitalists",
        f"about **{ratio:.1f}×** as often as heart failure stays",
        f"Raw rates run from **{pct(s['lowest_raw_rate_pct'])}** to **{pct(s['highest_raw_rate_pct'])}**, a **{float(s['raw_spread_pts']):.1f}**-point spread",
        f"Case-mix adjusted rates run from **{pct(s['lowest_adjusted_rate_pct'])}** to **{pct(s['highest_adjusted_rate_pct'])}** (O/E **{float(s['lowest_o_to_e']):.2f}** to **{float(s['highest_o_to_e']):.2f}**)",
        f"all **{int(s['attendings'])}** sit inside their 95% range: the largest |z| is **{float(s['largest_abs_z']):.2f}**, and **{int(s['outside_95'])}** are outside",
        f"about **{float(s['expected_outside_95_by_chance']):.1f}** there",
        f"about **±{float(s['chance_band_pts_at_avg_caseload']):.1f}** points",
        f"**{pct(mm.loc['opioid stay', 'iv_opioid_pct'])}** of opioid stays had an IV opioid ordered",
        f"is **{hydro:.1f}%** of opioid orders",
        f"Only **{pct(mm.loc['opioid stay', 'acetaminophen_pct'])}** of opioid stays also had acetaminophen ordered, no more than stays without an opioid (**{pct(mm.loc['no opioid', 'acetaminophen_pct'])}**)",
        f"**{pct(by.loc['2024', 'opioid_stay_rate_pct'])}** of stays admitted in 2024 and **{pct(by.loc['2025', 'opioid_stay_rate_pct'])}** in 2025",
        f"The {float(s['raw_spread_pts']):.1f}-point spread between hospitalists is inside the ±{float(s['chance_band_pts_at_avg_caseload']):.1f}-point chance band",
        f"separates {pct(bc.loc['other_surgical', 'opioid_stay_rate_pct'])} (other surgical) from {pct(bc.loc['heart_failure', 'opioid_stay_rate_pct'])} (heart failure)",
        f"Only {pct(mm.loc['opioid stay', 'acetaminophen_pct'])} of opioid stays also had acetaminophen ordered and {pct(mm.loc['opioid stay', 'iv_opioid_pct'])} had an IV opioid",
        f"fix the {int(chk['iv_hydrocodone_orders'])} IV hydrocodone-acetaminophen route codes",
    ]
    for c, row in bc.iterrows():
        required.append(
            f"| {c} | {int(row['stays']):,} | {int(row['opioid_stays']):,} | "
            f"{pct(row['opioid_stay_rate_pct'])} ({wilson(int(row['opioid_stays']), int(row['stays']))}) | "
            f"{float(row['opioid_orders_per_100_patient_days']):.1f} | {pct(row['share_of_opioid_stays_pct'])} |"
        )
    for pid, row in r["by_attending"].set_index("provider_id").iterrows():
        required.append(
            f"| {pid} | {int(row['stays'])} | {pct(row['surgical_share_pct'])} | {pct(row['opioid_stay_rate_pct'])} | "
            f"{pct(row['expected_rate_pct'])} | {pct(row['lower_95_rate_pct'])}–{pct(row['upper_95_rate_pct'])} | "
            f"{float(row['o_to_e']):.2f} | {float(row['z']):.2f} | {float(row['opioid_orders_per_100_patient_days']):.1f} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "README figures not found:\n" + "\n".join(missing)


def test_day016_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY016 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day016_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY016 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY017 = "day-017-primary-care-12-month-return-rate"


def test_day017_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY017 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["appointments"]) == 49538
    assert int(chk["non_primary_care_appts"]) == 0
    assert int(chk["index_patients"]) == 7046
    assert int(chk["patients_with_completed_visit"]) == 7888
    for col in ("duplicate_appointment_ids", "orphan_patient_ids", "visit_before_booking", "out_of_window"):
        assert int(chk[col]) == 0, col
    assert int(chk["same_day_second_visit_patients"]) == 39
    # Every index visit has a full 365-day window inside the data.
    assert chk["last_window_end"] <= "2025-12-31"

    o = r["overall"].iloc[0]
    assert int(o["index_patients"]) == 7046
    assert int(o["returned_12m"]) == 6264
    assert float(o["return_rate_pct"]) == 88.9
    assert int(o["booked_not_kept"]) + int(o["not_rebooked"]) == int(o["not_returned"]) == 782
    assert int(o["booked_not_kept"]) == 428 and int(o["not_rebooked"]) == 354
    assert float(o["median_days_to_return"]) == 93.5
    assert int(o["returned_after_12m"]) + int(o["not_back_by_end_2025"]) == 782

    cv = r["return_curve"].set_index("days")
    assert list(cv.index) == [30, 60, 90, 120, 180, 270, 365]
    assert cv["returned_by_day"].is_monotonic_increasing
    assert int(cv.loc[365, "returned_by_day"]) == 6264
    assert float(cv.loc[365, "cumulative_return_pct"]) == float(o["return_rate_pct"])

    bc = r["by_clinic"].set_index("clinic_id")
    assert len(bc) == 6
    assert int(bc["index_patients"].sum()) == 7046 and int(bc["returned"].sum()) == 6264
    assert int(bc["booked_not_kept"].sum()) == 428 and int(bc["not_rebooked"].sum()) == 354
    assert abs(float(bc["share_of_network_lost_pct"].sum()) - 100) < 0.3
    assert bc["return_rate_pct"].idxmin() == "C05" and bc["return_rate_pct"].idxmax() == "C06"
    assert bc["booked_not_kept_pct"].idxmax() == "C05" and bc["not_rebooked_pct"].idxmax() == "C01"
    assert bc["fu_no_show_rate_pct"].idxmax() == "C05"
    assert int(bc.loc["C06", "return_rank"]) == 1 and int(bc.loc["C05", "return_rank"]) == 6

    seg = r["by_segment"]
    for dim, part in seg.groupby("dimension"):
        assert int(part["index_patients"].sum()) == 7046, dim
        assert int(part["returned"].sum()) == 6264, dim

    gr = r["geography_by_rurality"]
    assert int(gr["index_patients"].sum()) == 7046 and int(gr["returned"].sum()) == 6264


def test_day017_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Index cohort, outcome classes, median and clinic counts recomputed from raw rows."""
    import sqlite3

    import numpy as np

    r = _result_map(repo_root / "days" / DAY017 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        a = pd.read_sql(
            "SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date, a.status FROM fact_appointment a "
            "JOIN dim_clinic c ON c.clinic_id = a.clinic_id WHERE c.site_type = 'primary_care'",
            conn,
            parse_dates=["visit_date"],
        )
    comp = a[a["status"] == "completed"].sort_values(["patient_id", "visit_date", "appointment_id"])
    idx = comp[comp["visit_date"].dt.year == 2024].groupby("patient_id").head(1).set_index("patient_id")
    x = a.join(idx[["visit_date"]].rename(columns={"visit_date": "d0"}), on="patient_id", how="inner")
    x["gap"] = (x["visit_date"] - x["d0"]).dt.days
    w = x[(x["gap"] >= 1) & (x["gap"] <= 365)]
    first = w[w["status"] == "completed"].groupby("patient_id")["gap"].min()
    missed = w[w["status"].isin(["no_show", "cancelled"])]["patient_id"].unique()
    idx["days"] = first
    idx["outcome"] = np.where(
        idx["days"].notna(), "returned", np.where(idx.index.isin(missed), "booked_not_kept", "not_rebooked")
    )
    o = r["overall"].iloc[0]
    assert len(idx) == int(o["index_patients"])
    assert (idx["outcome"] == "returned").sum() == int(o["returned_12m"])
    assert (idx["outcome"] == "booked_not_kept").sum() == int(o["booked_not_kept"])
    assert idx["days"].median() == float(o["median_days_to_return"])
    pc = pd.crosstab(idx["clinic_id"], idx["outcome"])
    bc = r["by_clinic"].set_index("clinic_id")
    for col in ("returned", "booked_not_kept", "not_rebooked"):
        assert (pc[col] == bc[col]).all(), col


def test_day017_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY017
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    o = r["overall"].iloc[0]
    bc = r["by_clinic"].set_index("clinic_id")
    seg = r["by_segment"].set_index(["dimension", "segment"])["return_rate_pct"]
    gr = r["geography_by_rurality"].set_index(["clinic_geography", "patient_rurality"])
    cv = r["return_curve"].set_index("days")["cumulative_return_pct"]
    urban_lost = float(bc.loc[["C01", "C05"], "share_of_network_lost_pct"].sum())
    urban_index = 100 * int(bc.loc[["C01", "C05"], "index_patients"].sum()) / int(o["index_patients"])

    required = [
        f"**{int(chk['appointments']):,}** appointments",
        f"**{int(chk['index_patients']):,}** patients had a completed visit in 2024",
        f"**{int(chk['patients_with_completed_visit']):,}** patients with any completed visit",
        f"**{int(chk['same_day_second_visit_patients'])}** patients had a second completed visit",
        f"ends on **{chk['last_window_end']}**",
        f"**{pct(o['return_rate_pct'])} of patients came back within 12 months** (**{int(o['returned_12m']):,}** of {int(o['index_patients']):,}; "
        f"95% CI {wilson(int(o['returned_12m']), int(o['index_patients']))})",
        f"day **{float(o['median_days_to_return']):.1f}** (quartiles day **{int(o['p25_days_to_return'])}** and day **{int(o['p75_days_to_return'])}**)",
        "| Back for a completed visit | " + " | ".join(pct(v) for v in cv) + " |",
        f"**{int(o['not_returned'])} patients ({pct(o['not_returned_pct'])}) were not back",
        f"**{int(o['booked_not_kept'])}** (**{pct(o['booked_not_kept_share_of_lost_pct'])}** of the non-returners)",
        f"**{int(o['not_rebooked'])}** were never rebooked",
        f"**{int(o['returned_after_12m'])}** of the 782 did come back after month 12, so only **{int(o['not_back_by_end_2025'])}**",
        f"**{float(o['completed_fu_visits_per_returner']):.2f}** completed visits",
        f"**{pct(o['first_return_same_clinic_pct'])}** came back first",
        f"hold {urban_index:.1f}% of index patients but **{pct(bc.loc['C01', 'share_of_network_lost_pct'])}** and "
        f"**{pct(bc.loc['C05', 'share_of_network_lost_pct'])}** of the lost ones, **{urban_lost:.1f}%** together",
        f"booked-not-kept share (**{pct(bc.loc['C05', 'booked_not_kept_pct'])}**) and a follow-up no-show rate of **{pct(bc.loc['C05', 'fu_no_show_rate_pct'])}**",
        f"against {pct(bc.drop('C05')['fu_no_show_rate_pct'].min())}–{pct(bc.drop('C05')['fu_no_show_rate_pct'].max())} at the other five clinics",
        f"Its follow-up no-show rate (**{pct(bc.loc['C01', 'fu_no_show_rate_pct'])}**) is normal, but **{pct(bc.loc['C01', 'not_rebooked_pct'])}**",
        f"per patient (**{float(bc.loc['C01', 'fu_appts_per_patient']):.2f}**)",
        f"**{pct(seg[('index_visit_type', 'new_patient')])}** (new patient) to **{pct(seg[('index_visit_type', 'acute')])}** (acute)",
        f"**{pct(seg[('index_modality', 'in_person')])}** (in person) to **{pct(seg[('index_modality', 'audio')])}** (audio)",
        f"**{pct(seg[('payer_type', 'medicaid')])}** (Medicaid) to **{pct(seg[('payer_type', 'medicare')])}** (Medicare)",
        f"**{pct(seg[('age_band', '18-34')])}** (18–34) to **{pct(seg[('age_band', '0-17')])}** (0–17)",
        f"**{pct(seg[('index_quarter', '2024-Q3')])}** to **{pct(seg[('index_quarter', '2024-Q4')])}**",
        f"Rural patients return at **{pct(seg[('patient_rural', 'rural')])}** against **{pct(seg[('patient_rural', 'non_rural')])}**",
        f"**{pct(seg[('clinic_geography', 'Rural')])}** rural, **{pct(seg[('clinic_geography', 'Suburban')])}** suburban and "
        f"**{pct(seg[('clinic_geography', 'Urban')])}** urban",
        f"(**{pct(gr.loc[('Rural', 'rural'), 'return_rate_pct'])}**, with **{float(gr.loc[('Rural', 'rural'), 'fu_appts_per_patient']):.2f}** follow-up",
        f"the **{int(gr.loc[('Rural', 'non_rural'), 'index_patients'])}** non-rural patients seen at rural clinics return at only "
        f"**{pct(gr.loc[('Rural', 'non_rural'), 'return_rate_pct'])}**",
        f"({pct(cv[180])} back by day 180 vs {pct(cv[365])} by day 365)",
        f"With a {pct(bc.loc['C05', 'fu_no_show_rate_pct'])} follow-up no-show rate and {pct(bc.loc['C05', 'booked_not_kept_pct'])} of patients booked but not kept",
        f"{pct(bc.loc['C01', 'not_rebooked_pct'])} of its patients had no follow-up appointment",
    ]
    for cid, row in bc.iterrows():
        required.append(
            f"| {cid} {row['clinic_name'].replace(cid + ' ', '')} | {row['geography']} | {int(row['index_patients']):,} | {int(row['returned']):,} | "
            f"{pct(row['return_rate_pct'])} ({wilson(int(row['returned']), int(row['index_patients']))}) | {pct(row['booked_not_kept_pct'])} | "
            f"{pct(row['not_rebooked_pct'])} | {pct(row['fu_no_show_rate_pct'])} | {float(row['fu_appts_per_patient']):.2f} | "
            f"{pct(row['share_of_network_lost_pct'])} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "README figures not found:\n" + "\n".join(missing)


def test_day017_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY017 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day017_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY017 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY018 = "day-018-new-patient-time-to-third-visit"


def test_day018_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY018 / "query.sql", db_path)

    chk = r["cohort_check"].iloc[0]
    assert int(chk["appointments"]) == 49538
    assert int(chk["non_primary_care_appts"]) == 0
    for col in ("duplicate_appointment_ids", "orphan_patient_ids", "visit_before_booking", "out_of_window"):
        assert int(chk[col]) == 0, col
    assert int(chk["completed_visit_days"]) == 37023
    assert int(chk["patients_with_completed_visit"]) == 7888
    assert int(chk["first_completed_in_intake"]) - int(chk["excluded_earlier_missed_appt"]) == int(chk["new_patients"]) == 1052
    # Every new patient has a full 365-day window inside the data.
    assert chk["last_window_end"] <= "2025-12-31"

    o = r["overall"].iloc[0]
    assert int(o["new_patients"]) == 1052
    assert int(o["established"]) == 680 and float(o["established_pct"]) == 64.6
    assert int(o["reached_second"]) == 928
    assert int(o["two_visits_only"]) + int(o["one_visit_only"]) == int(o["not_established"]) == 372
    assert int(o["third_after_12m"]) + int(o["no_third_by_end_2025"]) == 372
    assert float(o["median_days_to_second"]) == 98 and float(o["median_days_to_third"]) == 187
    assert int(o["p25_days_to_third"]) <= float(o["median_days_to_third"]) <= int(o["p75_days_to_third"])

    cv = r["milestone_curve"]
    for m, part in cv.groupby("milestone"):
        part = part.sort_values("days")
        assert list(part["days"]) == [30, 60, 90, 120, 180, 270, 365]
        assert part["patients_reached"].is_monotonic_increasing, m
    c = cv.set_index(["milestone", "days"])
    assert int(c.loc[("second_visit", 365), "patients_reached"]) == 928
    assert int(c.loc[("third_visit", 365), "patients_reached"]) == 680
    assert (c.xs("third_visit")["patients_reached"] <= c.xs("second_visit")["patients_reached"]).all()

    g = r["visit_gaps"].set_index("visit_no")
    assert int(g.loc[2, "transitions"]) == 928 and int(g.loc[3, "transitions"]) == 680
    assert float(g.loc[2, "median_gap_days"]) == float(o["median_days_to_second"])
    assert float(g.loc[2, "median_gap_days"]) > float(g.loc[3, "median_gap_days"])

    t = r["by_second_visit_timing"]
    assert int(t["new_patients"].sum()) == 1052 and int(t["established"].sum()) == 680
    assert float(t.iloc[0]["established_pct"]) == t["established_pct"].max()
    assert int(t.iloc[-1]["established"]) == 0 and int(t.iloc[-1]["new_patients"]) == 124

    bc = r["by_clinic"].set_index("clinic_id")
    assert len(bc) == 6
    assert int(bc["new_patients"].sum()) == 1052 and int(bc["established"].sum()) == 680
    assert abs(float(bc["share_of_not_established_pct"].sum()) - 100) < 0.3
    assert bc["established_pct"].idxmin() == "C05" and bc["established_pct"].idxmax() == "C06"
    assert bc["window_no_show_rate_pct"].idxmax() == "C05"
    assert int(bc.loc["C06", "established_rank"]) == 1 and int(bc.loc["C05", "established_rank"]) == 6

    seg = r["by_segment"]
    for dim, part in seg.groupby("dimension"):
        assert int(part["new_patients"].sum()) == 1052, dim
        assert int(part["established"].sum()) == 680, dim


def test_day018_matches_pandas(repo_root: Path, db_path: Path) -> None:
    """Cohort, second/third visit dates and established flags recomputed from raw rows with shift()."""
    import sqlite3

    r = _result_map(repo_root / "days" / DAY018 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        a = pd.read_sql(
            "SELECT a.appointment_id, a.patient_id, a.clinic_id, a.visit_date, a.status FROM fact_appointment a "
            "JOIN dim_clinic c ON c.clinic_id = a.clinic_id WHERE c.site_type = 'primary_care'",
            conn,
            parse_dates=["visit_date"],
        )
    first_any = a.groupby("patient_id")["visit_date"].min()
    d = (
        a[a["status"] == "completed"]
        .sort_values(["patient_id", "visit_date", "appointment_id"])
        .drop_duplicates(["patient_id", "visit_date"])
        .copy()
    )
    d["n"] = d.groupby("patient_id").cumcount() + 1
    d["second"] = d.groupby("patient_id")["visit_date"].shift(-1)
    d["third"] = d.groupby("patient_id")["visit_date"].shift(-2)
    f = d[d["n"] == 1].set_index("patient_id")
    coh = f[f["visit_date"].between("2024-07-01", "2024-12-31")]
    coh = coh[first_any.loc[coh.index] >= pd.Timestamp("2024-07-01")].copy()
    coh["d2"] = (coh["second"] - coh["visit_date"]).dt.days
    coh["d3"] = (coh["third"] - coh["visit_date"]).dt.days
    o = r["overall"].iloc[0]
    assert len(coh) == int(o["new_patients"])
    assert (coh["d2"] <= 365).sum() == int(o["reached_second"])
    assert (coh["d3"] <= 365).sum() == int(o["established"])
    assert coh.loc[coh["d3"] <= 365, "d3"].median() == float(o["median_days_to_third"])
    bc = r["by_clinic"].set_index("clinic_id")
    pc = coh.assign(est=coh["d3"] <= 365).groupby("clinic_id")["est"].sum()
    assert (pc == bc["established"]).all()


def test_day018_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    """Every figure in the README is pulled from the query results, not typed by hand."""
    day = repo_root / "days" / DAY018
    readme = (day / "README.md").read_text(encoding="utf-8")
    r = _result_map(day / "query.sql", db_path)

    def pct(v) -> str:
        return f"{float(v):.1f}%"

    def num(v) -> str:
        v = float(v)
        return f"{int(v)}" if v == int(v) else f"{v:.1f}"

    def wilson(k, n, z=1.96):
        p = k / n
        d = 1 + z**2 / n
        c = (p + z**2 / (2 * n)) / d
        w = z * (p * (1 - p) / n + z**2 / (4 * n**2)) ** 0.5 / d
        return f"{100 * (c - w):.1f}%–{100 * (c + w):.1f}%"

    chk = r["cohort_check"].iloc[0]
    o = r["overall"].iloc[0]
    cv = r["milestone_curve"]
    g = r["visit_gaps"].set_index("visit_no")
    t = r["by_second_visit_timing"]
    bc = r["by_clinic"].set_index("clinic_id")
    seg = r["by_segment"].set_index(["dimension", "segment"])["established_pct"]
    s2 = cv[cv["milestone"] == "second_visit"].set_index("days")["cumulative_pct"]
    s3 = cv[cv["milestone"] == "third_visit"].set_index("days")["cumulative_pct"]
    urban = float(bc.loc[["C01", "C05"], "share_of_not_established_pct"].sum())

    required = [
        f"**{int(chk['appointments']):,}** appointments",
        f"**{int(chk['completed_appointments']):,}** completed appointments collapse to **{int(chk['completed_visit_days']):,}** visit days "
        f"for **{int(chk['patients_with_completed_visit']):,}** patients",
        f"**{int(chk['first_completed_in_intake']):,}** patients had their first completed visit",
        f"**{int(chk['excluded_earlier_missed_appt'])}** of them had a no-show or cancellation",
        f"**{int(chk['new_patients']):,} new patients**",
        f"ends on **{chk['last_window_end']}**",
        f"Only **{int(chk['cohort_booked_as_new_patient_type'])}** of the 1,052 first visits",
        f"**{pct(o['established_pct'])} of new patients were established within a year** (**{int(o['established'])}** of "
        f"{int(o['new_patients']):,} had a third visit within 365 days; 95% CI {wilson(int(o['established']), int(o['new_patients']))})",
        f"**{pct(o['reached_second_pct'])}** (**{int(o['reached_second'])}**) came back at least once",
        f"median of day **{num(o['median_days_to_third'])}** (quartiles day **{int(o['p25_days_to_third'])}** and day **{int(o['p75_days_to_third'])}**)",
        "| Had a 2nd visit | " + " | ".join(pct(v) for v in s2) + " |",
        "| Had a 3rd visit (established) | " + " | ".join(pct(v) for v in s3) + " |",
        f"Of the **{int(o['not_established'])}** not established, **{int(o['two_visits_only'])}** (**{pct(o['two_visits_share_of_not_established_pct'])}**)",
        f"and **{int(o['one_visit_only'])}** never came back in 12 months",
        f"**{int(o['third_after_12m'])}** of the 372 reached a third visit after day 365, so **{int(o['no_third_by_end_2025'])}**",
        f"**{int(o['not_established_with_missed_appt'])}** (**{pct(o['not_established_with_missed_appt_pct'])}**) of the 372",
        f"window no-show rate for the cohort was **{pct(o['window_no_show_rate_pct'])}**",
        f"within 30 days were established **{pct(t.iloc[0]['established_pct'])}** of the time; those whose second visit came after day 180 only "
        f"**{pct(t.iloc[4]['established_pct'])}**",
        f"(about {num(t.iloc[:4]['median_days_second_to_third'].min())}–{num(t.iloc[:4]['median_days_second_to_third'].max())} days in the first four groups)",
        f"the share back within 60 days, only {pct(s2[60])} today",
        f"against {pct(t.iloc[4]['established_pct'])} when the second visit slips past day 180",
        f"(median {num(g.loc[2, 'median_gap_days'])} days vs {num(g.loc[3, 'median_gap_days'])} for visit 2→3)",
        f"They hold {urban:.1f}% of the new patients",
        f"together they hold **{urban:.1f}%**",
        f"its {pct(bc.loc['C05', 'window_no_show_rate_pct'])} window no-show rate",
        f"establishes the fewest new patients (**{pct(bc.loc['C05', 'established_pct'])}**), has the slowest second visit (median "
        f"**{num(bc.loc['C05', 'median_days_to_second'])}** days) and the highest window no-show rate (**{pct(bc.loc['C05', 'window_no_show_rate_pct'])}**)",
        f"**C01 Maple Street** (**{pct(bc.loc['C01', 'established_pct'])}**) has the most new patients and the largest share of those not established "
        f"(**{pct(bc.loc['C01', 'share_of_not_established_pct'])}**)",
        f"gets **{pct(bc.loc['C06', 'second_within_60_pct'])}** of new patients back within 60 days and establishes **{pct(bc.loc['C06', 'established_pct'])}**",
        f"**{pct(seg[('clinic_geography', 'Rural')])}** rural, **{pct(seg[('clinic_geography', 'Suburban')])}** suburban and "
        f"**{pct(seg[('clinic_geography', 'Urban')])}** urban",
        f"rural patients are established at **{pct(seg[('patient_rural', 'rural')])}** against **{pct(seg[('patient_rural', 'non_rural')])}**",
        f"**{pct(seg[('first_visit_type', 'new_patient')])}** (new patient) to **{pct(seg[('first_visit_type', 'chronic_followup')])}** (chronic follow-up)",
        f"**{pct(seg[('first_modality', 'in_person')])}** (in person) to **{pct(seg[('first_modality', 'audio')])}** (audio)",
        f"**{pct(seg[('payer_type', 'self_pay')])}** (self-pay) to **{pct(seg[('payer_type', 'medicare')])}** (Medicare)",
        f"**{pct(seg[('age_band', '18-34')])}** (18–34) to **{pct(seg[('age_band', '75+')])}** (75+)",
        f"at **{pct(seg[('first_visit_at_home_clinic', 'home_clinic')])}**, against **{pct(seg[('first_visit_at_home_clinic', 'other_clinic')])}**",
    ]
    for v, row in g.iterrows():
        required.append(f"| Visit {v - 1} → {v} | {int(row['transitions'])} | {num(row['median_gap_days'])} | {pct(row['within_30_days_pct'])} |")
    for _, row in t.iterrows():
        med = "–" if pd.isna(row["median_days_second_to_third"]) else f"{float(row['median_days_second_to_third']):.1f}"
        required.append(
            f"| {row['second_visit_timing']} | {int(row['new_patients'])} | {pct(row['share_of_new_patients_pct'])} | "
            f"{pct(row['established_pct'])} | {med} |"
        )
    for cid, row in bc.iterrows():
        required.append(
            f"| {cid} {row['clinic_name']} | {row['geography']} | {int(row['new_patients'])} | {int(row['established'])} | "
            f"{pct(row['established_pct'])} ({wilson(int(row['established']), int(row['new_patients']))}) | {pct(row['reached_second_pct'])} | "
            f"{pct(row['second_within_60_pct'])} | {num(row['median_days_to_second'])} | {num(row['median_days_to_third'])} | "
            f"{pct(row['window_no_show_rate_pct'])} | {pct(row['share_of_not_established_pct'])} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "README figures not found:\n" + "\n".join(missing)


def test_day018_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY018 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day018_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY018 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY019 = "day-019-telehealth-share-vs-cms-benchmark"


def test_day019_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY019 / "query.sql", db_path)

    chk = r["data_check"].iloc[0]
    assert int(chk["appointments"]) == 49538 and int(chk["completed_visits"]) == 37192
    assert int(chk["unexpected_modality"]) == 0 and int(chk["appts_without_patient"]) == 0

    y = r["ar_by_year"].set_index("year")
    assert float(y.loc["2024", "visit_share_pct"]) == 27.9 and float(y.loc["2025", "visit_share_pct"]) == 31.8
    assert float(y.loc["2024", "patient_share_pct"]) == 53.1 and float(y.loc["2025", "patient_share_pct"]) == 57.6
    assert int(y.loc["2024", "patients"]) + 0 == 7046

    cms = r["cms_national"].set_index("period")
    assert len(cms) == 10
    assert float(cms.loc["2024", "cms_telehealth_pct"]) == 24.7 and float(cms.loc["2025", "cms_telehealth_pct"]) == 23.3
    assert float(cms.loc["2025-Q4", "cms_telehealth_pct"]) == 10.8
    # The CMS rows copied into query.sql must match the public file in shared/public/.
    pub = pd.read_csv(repo_root / "shared" / "public" / "cms_medicare_telehealth_national.csv")
    pub = pub[(pub.dimension == "all") & pub.year.isin([2024, 2025])].set_index("period")
    assert (cms["telehealth_users"].astype(int) == pub["telehealth_users"].astype(int)).all()
    assert (cms["eligible_users"].astype(int) == pub["eligible_users"].astype(int)).all()

    a = r["annual_comparison"].set_index("year")
    assert float(a.loc["2024", "patient_share_over_cms"]) == 2.15 and float(a.loc["2025", "patient_share_over_cms"]) == 2.48

    qc = r["quarterly_comparison"].set_index("quarter")
    assert len(qc) == 8
    assert float(qc.loc["2024-Q1", "patient_share_minus_cms_pts"]) == 18.4
    assert float(qc.loc["2025-Q4", "patient_share_minus_cms_pts"]) == 27.9

    m = r["medicare_patients_by_year"].set_index("year")
    assert float(m.loc["2025", "patient_share_pct"]) == 57.6

    ru = r["rurality_comparison_annual"]
    ru = ru[ru.year.astype(str) == "2025"].set_index("rurality")
    assert float(ru.loc["Rural", "ar_patient_share_pct"]) == 64.2 and float(ru.loc["Urban", "ar_patient_share_pct"]) == 55.0
    assert float(ru.loc["Rural", "cms_annual_pct"]) < float(ru.loc["Urban", "cms_annual_pct"])


def test_day019_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY019 / "query.sql", db_path)
    readme = (repo_root / "days" / DAY019 / "README.md").read_text(encoding="utf-8")
    pct = lambda v: f"{float(v):.1f}%"
    required = ["49,538", "37,192", "7,888"]
    for row in r["quarterly_comparison"].itertuples():
        required.append(
            f"| {row.quarter} | {int(row.completed_visits):,} | {pct(row.ar_visit_share_pct)} | {int(row.patients):,} | "
            f"{pct(row.ar_patient_share_pct)} | {pct(row.cms_quarterly_pct)} | {pct(row.patient_share_minus_cms_pts).rstrip('%')} |"
        )
    for row in r["annual_comparison"].itertuples():
        required.append(
            f"| {row.year} | {pct(row.ar_visit_share_pct)} | {pct(row.ar_patient_share_pct)} | {pct(row.cms_annual_pct)} | "
            f"{float(row.patient_share_minus_cms_pts):.1f} | {float(row.patient_share_over_cms):.2f}x |"
        )
    for row in r["ar_by_year"].itertuples():
        if row.year != "Both years":
            required.append(
                f"| {row.year} | {int(row.completed_visits):,} | {int(row.virtual_visits):,} | {pct(row.visit_share_pct)} | "
                f"{int(row.patients):,} | {int(row.patients_virtual):,} | **{pct(row.patient_share_pct)}** |"
            )
    for row in r["age_comparison_annual"].itertuples():
        required.append(f"| {row.year} | {row.age_group.replace('-', '–')} | {int(row.completed_visits):,} | {pct(row.ar_visit_share_pct)} |")
    for row in r["rurality_comparison_annual"].itertuples():
        required.append(
            f"| {row.year} | {row.rurality} | {pct(row.ar_visit_share_pct)} | {pct(row.ar_patient_share_pct)} | {pct(row.cms_annual_pct)} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 019 README figures not found:\n" + "\n".join(missing)


def test_day019_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY019 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day019_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY019 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)
    assert any("CMS rows in query.sql match the public file" in "".join(o.get("text", "")) for o in outputs)


DAY020 = "day-020-audio-only-by-rurality-and-age"


def test_day020_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY020 / "query.sql", db_path)

    chk = r["data_check"].iloc[0]
    assert int(chk["completed_visits"]) == 37192 and int(chk["unexpected_modality"]) == 0
    assert int(chk["patients_bad_rural_flag"]) == 0

    o = r["overall"].iloc[0]
    assert int(o["in_person"]) + int(o["video"]) + int(o["audio"]) == int(o["completed_visits"])
    assert float(o["virtual_pct"]) == 29.9 and float(o["audio_share_of_virtual_pct"]) == 31.8

    br = r["by_rurality"].set_index("patient_residence")
    assert float(br.loc["Rural", "audio_share_of_virtual_pct"]) == 45.4
    assert float(br.loc["Urban / suburban", "audio_share_of_virtual_pct"]) == 24.3
    assert int(br["completed_visits"].sum()) == 37192

    rx = r["rurality_x_age"]
    top = rx.loc[rx["audio_share_of_virtual_pct"].idxmax()]
    assert top["patient_residence"] == "Rural" and top["age_band"] == "75+"
    assert float(top["audio_share_of_virtual_pct"]) == 66.2

    ba = r["by_age_band"].set_index("age_band")
    assert float(ba.loc["75+", "audio_share_of_virtual_pct"]) == 47.2

    bc = r["by_clinic"]
    assert list(bc.nsmallest(2, "audio_share_rank")["clinic_id"]) == ["C06", "C03"]

    ac = r["audio_concentration"].iloc[0]
    assert int(ac["audio_visits"]) == 3528 and float(ac["rural_share_of_audio_pct"]) == 50.4
    assert float(ac["rural_or_75plus_share_of_audio_pct"]) == 60.2


def test_day020_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY020 / "query.sql", db_path)
    readme = (repo_root / "days" / DAY020 / "README.md").read_text(encoding="utf-8")
    pct = lambda v: f"{float(v):.1f}%"
    required = ["49,538", "37,192", "11,102", "3,528", "2,125", "5,875"]
    for row in r["by_rurality"].itertuples():
        required.append(
            f"| {row.patient_residence} | {int(row.completed_visits):,} | {pct(row.in_person_pct)} | {pct(row.video_pct)} | "
            f"{pct(row.audio_pct)} | {pct(row.virtual_pct)} | **{pct(row.audio_share_of_virtual_pct)}** | {int(row.patients):,} | "
            f"{int(row.patients_with_audio_visit):,} |"
        )
    for row in r["by_age_band"].itertuples():
        required.append(f"| {row.age_band.replace('-', '–')} | {int(row.completed_visits):,} | {pct(row.in_person_pct)} |")
    for row in r["rurality_x_age"].itertuples():
        required.append(
            f"| {row.patient_residence} | {row.age_band.replace('-', '–')} | {int(row.completed_visits):,} | {int(row.virtual):,} | "
            f"{int(row.audio):,} | {pct(row.virtual_pct)} |"
        )
    for row in r["by_clinic"].itertuples():
        required.append(
            f"| {row.clinic_id} {row.clinic_name} | {row.geography} | {int(row.completed_visits):,} | {pct(row.rural_patient_visits_pct)} | "
            f"{pct(row.virtual_pct)} | {pct(row.audio_share_of_virtual_pct)} | {int(row.audio_share_rank)} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 020 README figures not found:\n" + "\n".join(missing)


def test_day020_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY020 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day020_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY020 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY021 = "day-021-flu-immunization-two-seasons"


def test_day021_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY021 / "query.sql", db_path)

    chk = r["data_check"].iloc[0]
    assert int(chk["flu_rows"]) == 16000 and int(chk["duplicate_patient_seasons"]) == 0
    assert int(chk["rows_without_patient"]) == 0

    bs = r["by_season"].set_index("season")
    assert float(bs.loc["2024-25", "immunization_rate_pct"]) == 49.5
    assert float(bs.loc["2025-26", "immunization_rate_pct"]) == 49.8

    sp = r["same_point_dec31"].set_index("season")
    assert int(sp.loc["2024-25", "immunized_by_dec31"]) == 2367 and float(sp.loc["2024-25", "rate_by_dec31_pct"]) == 29.6
    assert int(sp.loc["2025-26", "immunized_by_dec31"]) == 3980

    age = r["by_age_band"].set_index("age_band")
    assert float(age.loc["18-34", "rate_2025_26_pct"]) == 30.2 and float(age.loc["75+", "rate_2025_26_pct"]) == 73.0

    tr = r["season_transitions"].set_index("pattern")
    assert int(tr["patients"].sum()) == 8000
    assert int(tr.loc["Both seasons", "patients"]) == 2140 and int(tr.loc["Neither season", "patients"]) == 2199

    rp = r["repeat_by_age"].set_index("age_band")
    assert int(rp["immunized_both"].sum()) == 2140

    g = r["gap_to_targets"].set_index("age_band")
    assert int(g.loc["All patients", "extra_needed_for_60pct"]) == 820


def test_day021_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY021 / "query.sql", db_path)
    readme = (repo_root / "days" / DAY021 / "README.md").read_text(encoding="utf-8")
    pct = lambda v: f"{float(v):.1f}%"
    dash = lambda s: s.replace("-", "–")
    required = ["16,000", "820", "54.0%"]
    for row in r["by_season"].itertuples():
        season = row.season + (" (through Dec)" if row.season == "2025-26" else "")
        required.append(
            f"| {season} | {int(row.denominator):,} | {int(row.numerator):,} | {int(row.not_immunized):,} | {pct(row.immunization_rate_pct)} |"
        )
    for row in r["same_point_dec31"].itertuples():
        required.append(
            f"| {row.season} | {int(row.denominator):,} | {int(row.immunized_by_dec31):,} | {int(row.immunized_full_record):,} | "
            f"{pct(row.rate_by_dec31_pct)} | {pct(row.rate_full_record_pct)} |"
        )
    for row in r["season_transitions"].itertuples():
        required.append(f"| {row.pattern} | {int(row.patients):,} | {pct(row.share_pct)} |")
    for row in r["repeat_by_age"].itertuples():
        required.append(
            f"| {dash(row.age_band)} | {int(row.patients):,} | {int(row.immunized_2024_25):,} | {int(row.immunized_both):,} | "
            f"{pct(row.repeat_rate_pct)} | {int(row.immunized_neither):,} | {pct(row.neither_share_pct)} |"
        )
    for row in r["by_clinic"].itertuples():
        required.append(
            f"| {row.clinic_id} {row.clinic_name} | {row.geography} | {int(row.denominator_2025_26):,} | {pct(row.rate_2024_25_pct)} | "
            f"{pct(row.rate_2025_26_pct)} | {int(row.rank_2025_26)} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 021 README figures not found:\n" + "\n".join(missing)


def test_day021_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY021 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day021_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY021 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY022 = "day-022-provider-visits-vs-session-capacity"


def test_day022_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY022 / "query.sql", db_path)

    chk = r["data_check"].iloc[0]
    assert int(chk["session_rows"]) == 120 and int(chk["providers_with_sessions"]) == 24
    assert int(chk["providers_missing_a_weekday"]) == 0
    assert int(chk["session_rows_differing_from_master"]) == 60
    for col in ("appts_provider_without_sessions", "weekend_appointments", "appts_outside_calendar",
                "appts_clinic_differs_from_provider", "session_clinic_mismatch"):
        assert int(chk[col]) == 0, col
    assert int(chk["weekdays_in_window"]) == 523
    assert int(chk["provider_session_days"]) == 24 * 523

    o = r["overall"].iloc[0]
    assert int(o["capacity_slots"]) == 75312 and int(o["booked"]) == 49538 and int(o["completed"]) == 37192
    assert int(o["completed"]) + int(o["no_shows"]) + int(o["cancelled"]) + int(o["unfilled_slots"]) == int(o["capacity_slots"])
    assert float(o["completed_util_pct"]) == 49.4 and float(o["booked_fill_pct"]) == 65.8
    assert float(o["unfilled_pct_of_capacity"]) == 34.2 and float(o["no_show_pct_of_capacity"]) == 10.5

    bc = r["by_clinic"].set_index("clinic_id")
    assert int(bc["capacity_slots"].sum()) == 75312 and int(bc["completed"].sum()) == 37192
    assert bc["completed_util_pct"].idxmin() == "C05" and float(bc.loc["C05", "completed_util_pct"]) == 44.4
    assert bc["booked_fill_pct"].idxmin() == "C06"

    tm = r["template_vs_master"].set_index("master_capacity_per_day")
    assert int(tm.loc[5, "template_minus_master_slots"]) == 6276 and int(tm.loc[6, "template_minus_master_slots"]) == 0
    assert float(tm.loc[5, "completed_util_master_pct"]) == 53.2 and float(tm.loc[6, "completed_util_master_pct"]) == 54.4

    bp = r["by_provider"]
    assert len(bp) == 24 and int(bp["completed"].sum()) == 37192
    assert set(bp.nsmallest(8, "completed_util_pct")["master_capacity_per_day"]) == {5}
    assert set(bp.nsmallest(4, "completed_util_vs_master_pct")["clinic_id"]) == {"C05"}

    wd = r["by_weekday"]
    assert list(wd["weekday"]) == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
    assert int(wd["completed"].sum()) == 37192
    assert len(r["by_month"]) == 24 and int(r["by_month"]["capacity_slots"].sum()) == 75312

    d = r["session_day_distribution"]
    assert int(d["session_days"].sum()) == 12552 and float(d["cumulative_pct"].iloc[-1]) == 100.0

    g = r["c05_no_show_gap"].set_index("clinic_group")
    assert float(g.loc["C05 Brookfield", "no_show_rate_pct"]) == 25.7 and float(g.loc["Peer clinics", "no_show_rate_pct"]) == 15.9
    assert int(g.loc["C05 Brookfield", "extra_completed_visits_2y"]) == 738


def test_day022_matches_pandas(db_path: Path, repo_root: Path) -> None:
    import sqlite3

    r = _result_map(repo_root / "days" / DAY022 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        sess = pd.read_sql("SELECT provider_id, weekday, slot_capacity FROM fact_provider_session", conn)
        cal = pd.read_sql("SELECT date, weekday FROM dim_date WHERE is_weekend = 0", conn)
        appt = pd.read_sql("SELECT provider_id, status FROM fact_appointment", conn)
    cap = sess.merge(cal, on="weekday").groupby("provider_id")["slot_capacity"].sum()
    comp = appt[appt.status == "completed"].groupby("provider_id").size()
    bp = r["by_provider"].set_index("provider_id")
    assert (cap == bp["capacity_slots"]).all()
    assert (comp == bp["completed"]).all()


def test_day022_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY022 / "query.sql", db_path)
    readme = (repo_root / "days" / DAY022 / "README.md").read_text(encoding="utf-8")
    pct = lambda v: f"{float(v):.1f}%"
    o = r["overall"].iloc[0]
    required = [
        "37,192", "75,312", "25,774", "6,276", "738", "12,552",
        pct(o["completed_util_pct"]), pct(o["booked_fill_pct"]), pct(o["unfilled_pct_of_capacity"]),
        pct(o["no_show_pct_of_capacity"]), pct(o["cancelled_pct_of_capacity"]),
    ]
    for row in r["by_clinic"].itertuples():
        required.append(
            f"| {row.clinic_id} {row.clinic_name} | {row.geography} | {int(row.capacity_slots):,} | {int(row.booked):,} | "
            f"{int(row.completed):,} | **{pct(row.completed_util_pct)}** | {pct(row.booked_fill_pct)} | "
            f"{pct(row.no_show_pct_of_capacity)} | {pct(row.cancelled_pct_of_capacity)} | {pct(row.unfilled_pct_of_capacity)} | "
            f"{pct(row.no_show_rate_pct)} | {int(row.util_rank)} |"
        )
    for row in r["template_vs_master"].itertuples():
        required.append(f"| {pct(row.completed_util_template_pct)} | {pct(row.completed_util_master_pct)} | {pct(row.booked_fill_master_pct)} |")
    for row in r["by_weekday"].itertuples():
        required.append(f"| {row.weekday} | {int(row.capacity_slots):,} | {int(row.completed):,} | {pct(row.completed_util_pct)} |")
    for row in r["session_day_distribution"].itertuples():
        required.append(f"| {row.completed_visits} | {int(row.session_days):,} | {pct(row.share_pct)} | {pct(row.cumulative_pct)} |")
    missing = [x for x in required if x not in readme]
    assert not missing, "README figures not found:\n" + "\n".join(missing)


def test_day022_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY022 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day022_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY022 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY023 = "day-023-diabetes-a1c-monitoring"


def test_day023_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY023 / "query.sql", db_path)

    chk = r["data_check"].iloc[0]
    assert int(chk["a1c_rows"]) == 2776 and int(chk["patients_with_diabetes"]) == 1388
    for col in ("duplicate_patient_years", "rows_not_in_denominator", "rows_without_patient",
                "rows_patient_without_diabetes_flag", "diabetes_patient_years_missing",
                "tested_without_value", "untested_with_value", "results_outside_year"):
        assert int(chk[col]) == 0, col

    by = r["by_year"].set_index("year")
    assert int(by.loc["2024", "tested"]) == 1107 and float(by.loc["2024", "monitoring_rate_pct"]) == 79.8
    assert int(by.loc["2025", "tested"]) == 1091 and float(by.loc["2025", "monitoring_rate_pct"]) == 78.6

    tr = r["year_transitions"].set_index("pattern")
    assert int(tr["patients"].sum()) == 1388
    assert int(tr.loc["Tested both years", "patients"]) == 866 and int(tr.loc["Tested neither year", "patients"]) == 56

    mo = r["missed_opportunities"].set_index("year")
    assert int(mo.loc["2025", "not_tested"]) == 297 and int(mo.loc["2025", "not_tested_with_visit"]) == 261
    assert int(mo.loc["2025", "not_tested_with_visit"]) + int(mo.loc["2025", "not_tested_no_visit"]) == 297
    assert float(mo.loc["2025", "pct_untested_with_visit"]) == 87.9

    bc = r["by_clinic"].set_index("clinic_id")
    assert int(bc["denominator_2025"].sum()) == 1388 and int(bc["tested_2025"].sum()) == 1091
    assert bc["rate_2025_pct"].idxmin() == "C03" and float(bc.loc["C03", "rate_2025_pct"]) == 75.1
    assert float(bc.loc["C03", "change_pts"]) == -6.0 and int(bc.loc["C03", "rank_2025"]) == 6

    seg = r["by_segment"]
    for dim, sub in seg.groupby("dimension"):
        assert int(sub["denominator"].sum()) == 1388, dim
        assert int(sub["tested_2025"].sum()) == 1091, dim
    age = seg[seg.dimension == "Age band"].set_index("segment")
    assert float(age.loc["65-74", "rate_2025_pct"]) == 76.6 and int(age.loc["65-74", "not_tested_2025"]) == 98

    rb = r["result_bands"]
    assert int(rb[rb.year == "2025"]["patients"].sum()) == 1388

    pc = r["poor_control"].set_index("year")
    assert int(pc.loc["2025", "poor_control_or_missing"]) == 382 and int(pc.loc["2025", "tested_above_9"]) == 85
    assert float(pc.loc["2025", "missing_share_of_poor_control_pct"]) == 77.7

    cm = r["cumulative_by_month"]
    assert len(cm) == 24
    assert int(cm[(cm.year == "2025") & (cm.month_num == 12)]["cumulative_tested"].iloc[0]) == 1091
    assert float(cm[(cm.year == "2025") & (cm.month_num == 6)]["cumulative_rate_pct"].iloc[0]) == 39.8

    g = r["gap_to_target"].set_index("clinic")
    assert int(g.loc["All clinics", "extra_needed_for_85pct"]) == 89 and int(g.loc["All clinics", "missed_with_visit"]) == 261
    assert int(g.drop("All clinics")["missed_with_visit"].sum()) == 261


def test_day023_matches_pandas(db_path: Path, repo_root: Path) -> None:
    import sqlite3

    r = _result_map(repo_root / "days" / DAY023 / "query.sql", db_path)
    with sqlite3.connect(db_path) as conn:
        qe = pd.read_sql("SELECT patient_id, measure_period, is_numerator FROM fact_quality_event "
                         "WHERE measure_id = 'diabetes_a1c_tested' AND is_denominator = 1", conn)
        pat = pd.read_sql("SELECT patient_id, home_clinic_id FROM dim_patient", conn)
        appt = pd.read_sql("SELECT patient_id, visit_date, status FROM fact_appointment", conn)
    den = qe.merge(pat, on="patient_id")
    d25 = den[den.measure_period == "2025"]
    rate = (100 * d25.groupby("home_clinic_id").is_numerator.mean()).round(1)
    assert (rate == r["by_clinic"].set_index("clinic_id")["rate_2025_pct"]).all()
    seen = set(appt[(appt.status == "completed") & appt.visit_date.str.startswith("2025")].patient_id)
    missed = d25[(d25.is_numerator == 0) & d25.patient_id.isin(seen)]
    assert len(missed) == int(r["missed_opportunities"].set_index("year").loc["2025", "not_tested_with_visit"])


def test_day023_readme_matches_sql(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY023 / "query.sql", db_path)
    readme = (repo_root / "days" / DAY023 / "README.md").read_text(encoding="utf-8")
    pct = lambda v: f"{float(v):.1f}%"
    dash = lambda s: s.replace("-", "–")
    required = ["2,776", "1,388", "261 of the 297", "87.9%", "77.7%", "39.8%", "75.1%"]
    for row in r["by_year"].itertuples():
        required.append(
            f"| {row.year} | {int(row.denominator):,} | {int(row.tested):,} | {int(row.not_tested):,} | {pct(row.monitoring_rate_pct)} |"
        )
    for row in r["missed_opportunities"].itertuples():
        required.append(
            f"| {row.year} | {int(row.not_tested):,} | {int(row.not_tested_with_visit):,} | {int(row.not_tested_with_chronic_followup):,} | "
            f"{int(row.not_tested_no_visit):,} | {int(row.visits_by_untested):,} | {pct(row.pct_untested_with_visit)} | {pct(row.pct_tested_with_visit)} |"
        )
    for row in r["year_transitions"].itertuples():
        required.append(f"| {row.pattern} | {int(row.patients):,} | {pct(row.share_pct)} |")
    for row in r["by_clinic"].itertuples():
        required.append(
            f"| {row.clinic_id} {row.clinic_name} | {row.geography} | {int(row.denominator_2025):,} | {pct(row.rate_2024_pct)} | "
            f"{pct(row.rate_2025_pct)} | {row.change_pts:+.1f} | {int(row.not_tested_2025):,} | {int(row.not_tested_with_visit_2025):,} | {int(row.rank_2025)} |"
        )
    for row in r["by_segment"].itertuples():
        required.append(
            f"| {row.dimension} | {dash(row.segment)} | {int(row.denominator):,} | {pct(row.rate_2024_pct)} | {pct(row.rate_2025_pct)} | {int(row.not_tested_2025):,} |"
        )
    for row in r["result_bands"].itertuples():
        required.append(f"| {row.year} | {dash(row.a1c_band)} | {int(row.patients):,} | {pct(row.share_of_denominator_pct)} |")
    for row in r["poor_control"].itertuples():
        required.append(
            f"| {row.year} | {int(row.denominator):,} | {int(row.controlled_below_8):,} | {int(row.tested_above_9):,} | {int(row.no_result):,} | "
            f"{int(row.poor_control_or_missing):,} | {pct(row.controlled_pct)} | {pct(row.poor_control_pct)} | {pct(row.missing_share_of_poor_control_pct)} |"
        )
    for row in r["gap_to_target"].itertuples():
        required.append(
            f"| {row.clinic} | {int(row.denominator):,} | {int(row.tested):,} | {pct(row.rate_pct)} | {int(row.extra_needed_for_85pct):,} | "
            f"{int(row.missed_with_visit):,} | {pct(row.rate_if_missed_visits_tested_pct)} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 023 README figures not found:\n" + "\n".join(missing)


def test_day023_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY023 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day023_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY023 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY024 = "day-024-appointment-extract-cleaning"


def test_day024_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY024 / "query.sql", db_path)

    p = r["raw_profile"].iloc[0]
    assert int(p["extract_rows"]) == 8120 and int(p["distinct_appointment_ids"]) == 8000 and int(p["extra_copies"]) == 120
    assert int(p["distinct_status_labels"]) == 6 and int(p["distinct_modality_labels"]) == 6
    assert int(p["null_clinic_rows"]) == 80 and int(p["distinct_visit_months"]) == 26
    for col in ("ids_not_in_source", "patients_not_in_dim", "providers_not_in_dim", "rows_with_padding_whitespace"):
        assert int(p[col]) == 0, col

    ds = r["defect_summary"].set_index("sort_order")["rows_flagged"].astype(int)
    assert [int(ds.loc[i]) for i in range(1, 9)] == [120, 80, 78, 41, 60, 60, 429, 118]

    cpr = r["checks_per_row"].set_index("checks_failed")["rows"].astype(int)
    assert int(cpr.loc[0]) == 7691 and int(cpr.loc[1]) == 419 and int(cpr.loc[2]) == 10

    lv = r["label_variants"]
    ns = lv[lv.is_nonstandard == 1].set_index("raw_label")
    assert int(ns.loc["Completed", "rows"]) == 43 and int(ns.loc["NoShow", "rows"]) == 11 and int(ns.loc["CANCELED", "rows"]) == 6
    assert int(ns.loc["In Person", "rows"]) == 48 and int(ns.loc["VIDEO", "rows"]) == 8 and int(ns.loc["audio-only", "rows"]) == 4

    dg = r["duplicate_groups"].set_index("duplicate_type")["appointment_ids"].astype(int)
    assert int(dg.loc["Identical copies"]) == 114 and int(dg.sum()) == 120
    assert len(r["duplicate_conflicts"]) == 12

    da = r["date_anomalies"].set_index("anomaly")["rows"].astype(int)
    assert int(da.loc["Reversed: booked date after visit date"]) == 78
    assert int(da.loc["Visit date 2026-03-15"]) == 40 and int(da.loc["Visit date 2023-12-16"]) == 1
    rev = r["date_anomalies"].iloc[0]
    assert int(rev["swapped_visit_in_window"]) == 78 and int(rev["swapped_lead_matches"]) == 78

    bc = r["by_clinic"].set_index("clinic_id")
    assert int(bc["extract_rows"].sum()) == 8120 and int(bc["rows_with_any_defect"].sum()) == 429
    assert float(bc.loc["C04", "defect_rate_pct"]) == 4.89 and float(bc.loc["C02", "defect_rate_pct"]) == 3.97

    nl = r["naive_label_counts"].set_index("label")
    assert int(nl.loc["completed", "exact_match_rows"]) == 6100 and int(nl.loc["completed", "after_mapping_rows"]) == 6143

    sr = r["source_reconciliation_raw"].iloc[0]
    assert int(sr["any_field_differs"]) == 312


def test_day024_cleaning_outputs(db_path: Path, repo_root: Path) -> None:
    import sqlite3

    res = repo_root / "days" / DAY024 / "results"
    log = pd.read_csv(res / "cleaning_log.csv")
    assert list(log["rows_out"].astype(int)) == [8120, 8120, 8120, 8000, 7882]
    assert list(log["rows_affected"].astype(int)) == [0, 120, 78, 120, 118]

    qr = pd.read_csv(res / "quarantine_reasons.csv").set_index("quarantine_reason")["rows"].astype(int)
    assert int(qr.loc["missing_clinic"]) == 78 and int(qr.loc["All quarantined rows"]) == 118
    assert int(qr.drop("All quarantined rows").sum()) == 118

    clean = pd.read_csv(res / "clean_appointments.csv", dtype=str)
    assert len(clean) == 7882 and clean["appointment_id"].is_unique
    assert clean["clinic_id"].notna().all()
    assert clean["status"].isin(["completed", "no_show", "cancelled"]).all()
    assert clean["modality"].isin(["in_person", "video", "audio"]).all()
    assert clean["visit_date"].between("2024-01-01", "2025-12-31").all()
    assert (clean["booked_date"] <= clean["visit_date"]).all()
    qrows = pd.read_csv(res / "quarantine_rows.csv", dtype=str)
    assert len(qrows) == 118 and qrows["quarantine_reason"].notna().all()
    assert not set(qrows["appointment_id"]) & set(clean["appointment_id"])

    ba = pd.read_csv(res / "before_after_kpis.csv").set_index("version")
    assert int(ba.loc["Raw extract (as delivered)", "rows"]) == 8120
    assert int(ba.loc["Cleaned (quarantine excluded)", "eligible_visits"]) == 7191
    assert float(ba.loc["Raw extract (as delivered)", "no_show_rate_pct"]) == 17.07
    assert float(ba.loc["Cleaned + recovered quarantined rows", "no_show_rate_pct"]) == 17.08
    rec = ba.loc["Cleaned + recovered quarantined rows"]
    src = ba.loc["Trusted source (same 8,000 IDs)"]
    for col in ("rows", "eligible_visits", "no_shows", "no_show_rate_pct", "virtual_share_of_completed_pct", "visit_months"):
        assert rec[col] == src[col], col

    recon = pd.read_csv(res / "source_reconciliation.csv").set_index("version")["rows_differing_any_field"].astype(int)
    assert int(recon.loc["Raw extract (as delivered)"]) == 312
    assert int(recon.loc["Cleaned (quarantine excluded)"]) == 0
    assert int(recon.loc["Cleaned + recovered quarantined rows"]) == 0

    # pandas re-implementation of the pipeline agrees with the saved clean table
    with sqlite3.connect(db_path) as conn:
        raw = pd.read_sql("SELECT * FROM raw_appointment_extract ORDER BY extract_row_id", conn)
    raw["status"] = raw["status"].replace({"Completed": "completed", "NoShow": "no_show", "CANCELED": "cancelled"})
    raw["modality"] = raw["modality"].replace({"In Person": "in_person", "VIDEO": "video", "audio-only": "audio"})
    swap = raw["booked_date"] > raw["visit_date"]
    raw.loc[swap, ["booked_date", "visit_date"]] = raw.loc[swap, ["visit_date", "booked_date"]].to_numpy()
    d = raw.drop_duplicates("appointment_id", keep="first")
    d = d[d["clinic_id"].notna() & d["visit_date"].between("2024-01-01", "2025-12-31")]
    assert list(d["appointment_id"]) == list(clean["appointment_id"])
    assert list(d["visit_date"]) == list(clean["visit_date"])


def test_day024_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY024
    r = _result_map(day / "query.sql", db_path)
    res = day / "results"
    readme = (day / "README.md").read_text(encoding="utf-8")
    n = lambda v: f"{int(v):,}"
    pct2 = lambda v: f"{float(v):.2f}%"
    required = ["8,120", "8,000", "429 rows (5.3%)", "7,882", "118 rows", "100.0%"]

    for row in r["defect_summary"].itertuples():
        share = f"{math.floor(row.share_of_rows_pct * 10 + 0.5) / 10:.1f}%"  # half-up, as written in the README
        required.append(f"| {row.check_name.replace('lead_days', '`lead_days`').replace('2024-2025', '2024–2025').replace(' - ', ' − ')} | {n(row.rows_flagged)} | {share} |")
    for row in pd.read_csv(res / "cleaning_log.csv").itertuples():
        required.append(f"| {int(row.step)} | {row.action} | {n(row.rows_in)} | {n(row.rows_out)} | {n(row.rows_affected)} |")
    for row in pd.read_csv(res / "quarantine_reasons.csv").itertuples():
        required.append(f"| `{row.quarantine_reason}` | {n(row.rows)} | {row.share_of_quarantine_pct:.1f}% |"
                        if row.quarantine_reason != "All quarantined rows"
                        else f"| All quarantined rows | {n(row.rows)} | {row.share_of_quarantine_pct:.1f}% |")
    for row in pd.read_csv(res / "source_reconciliation.csv").itertuples():
        required.append(
            f"| {row.version} | {n(row.rows)} | {n(row.clinic_id_differs)} | {n(row.booked_date_differs)} | {n(row.visit_date_differs)} | "
            f"{n(row.modality_differs)} | {n(row.status_differs)} | {n(row.rows_differing_any_field)} |"
        )
    for row in pd.read_csv(res / "before_after_kpis.csv").itertuples():
        required.append(
            f"| {row.version} | {n(row.rows)} | {n(row.eligible_visits)} | {n(row.no_shows)} | {pct2(row.no_show_rate_pct)} | "
            f"{pct2(row.virtual_share_of_completed_pct)} | {n(row.rows_without_clinic)} | {n(row.visit_months)} | "
            f"{n(row.negative_lead_time_rows)} | {row.mean_lead_days_from_dates:.2f} |"
        )
    sg = lambda v: "0" if int(v) == 0 else f"{int(v):+d}".replace("-", "−")
    for row in pd.read_csv(res / "clinic_volume_before_after.csv").itertuples():
        name = row.clinic_name if row.clinic_id == "No clinic" else f"{row.clinic_id} {row.clinic_name}"
        rate = lambda v: "" if pd.isna(v) or int(v) == 0 and row.clinic_id == "No clinic" and False else ("" if pd.isna(v) else f"{float(v):.1f}%")
        required.append(
            f"| {name} | {n(row.raw_rows)} | {n(row.clean_rows)} | {n(row.recovered_rows)} | {n(row.source_rows)} | "
            f"{sg(row.raw_minus_source_rows)} | {sg(row.clean_minus_source_rows)} | {rate(row.raw_no_show_rate_pct)} | "
            f"{rate(row.clean_no_show_rate_pct)} | {rate(row.source_no_show_rate_pct)} |"
        )
    for row in r["by_clinic"].itertuples():
        name = row.clinic_name if row.clinic_id == "No clinic" else f"{row.clinic_id} {row.clinic_name}"
        required.append(
            f"| {name} | {n(row.extract_rows)} | {n(row.duplicate_extra_copies)} | {n(row.reversed_dates)} | {n(row.visit_out_of_window)} | "
            f"{n(row.nonstandard_status)} | {n(row.nonstandard_modality)} | {n(row.rows_with_any_defect)} | {row.defect_rate_pct:.2f}% |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 024 README figures not found:\n" + "\n".join(missing)


def test_day024_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY024 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day024_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY024 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)



DAY025 = "day-025-loose-duplicate-patient-check"
DAY025_FILES = ["screening_funnel.csv", "by_clinic.csv", "by_age_band.csv", "top_candidate_pairs.csv", "block_size_summary.csv"]


def test_day025_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY025 / "query.sql", db_path)
    assert set(DAY025_FILES) <= {f"{k}.csv" for k in r}, sorted(r)

    f = r["screening_funnel"].set_index("step_order")
    assert list(f.index.astype(int)) == list(range(1, 11))
    assert [int(v) for v in f["pairs"]] == [31996000, 997404, 227641, 53367, 13750, 1700, 685, 134, 89, 6]
    assert 8000 * 7999 // 2 == int(f.loc[1, "pairs"])
    assert float(f.loc[3, "him_review_hours"]) == 11382.0 and float(f.loc[3, "him_review_days_8h"]) == 1422.8
    assert float(f.loc[9, "him_review_hours"]) == 4.5 and float(f.loc[10, "him_review_hours"]) == 0.3

    bc = r["by_clinic"].set_index("clinic_id")
    assert list(bc.index) == ["C01", "C02", "C03", "C04", "C05", "C06"]
    assert int(bc["patients"].sum()) == 8000
    assert int(bc["loose_pairs_3d"].sum()) == 227641
    assert int(bc["full_profile_2plus_same_day_clinic_pairs"].sum()) == 89
    assert int(bc["full_profile_2plus_same_day_provider_pairs"].sum()) == 6
    assert [int(v) for v in bc["full_profile_2plus_same_day_clinic_pairs"]] == [6, 10, 29, 9, 11, 24]
    assert int(bc.loc["C01", "loose_pairs_3d"]) == 46735

    ab = r["by_age_band"].set_index("age_band")
    assert list(ab.index) == ["0-17", "18-34", "35-49", "50-64", "65-74", "75+"]
    assert int(ab["patients"].sum()) == 8000
    assert int(ab["loose_pairs_3d"].sum()) == 227641
    assert int(ab["full_profile_2plus_same_day_clinic_pairs"].sum()) == 89
    assert float(ab.loc["0-17", "clinical_eliminated_pct"]) == 18.8
    assert float(ab.loc["75+", "clinical_eliminated_pct"]) == 76.7

    tp = r["top_candidate_pairs"]
    assert len(tp) == 89 and list(tp["rank"].astype(int)) == list(range(1, 90))
    assert (tp["patient_a"] < tp["patient_b"]).all()
    assert not tp.duplicated(["patient_a", "patient_b"]).any()
    assert int((tp["same_day_prov_dates"] >= 2).sum()) == 6
    assert int((tp["same_day_clinic_dates"] == 3).sum()) == 1
    top = tp.iloc[0]
    assert (top["patient_a"], top["patient_b"], top["home_clinic_id"]) == ("P000838", "P002528", "C06")
    assert int(top["same_day_clinic_dates"]) == 3 and int(top["same_day_prov_dates"]) == 2
    assert int(tp["same_visit_type_modality"].sum()) == 8
    assert len(set(tp["patient_a"]) | set(tp["patient_b"])) == 174

    bs = r["block_size_summary"]
    assert len(bs) == 36 and int(bs["patients"].sum()) == 8000
    assert int(bs["block_pairs"].sum()) == 997404 and int(bs["loose_pairs_3d"].sum()) == 227641
    assert int(bs["block_pairs"].min()) == 4005 and int(bs["block_pairs"].max()) == 81003


def test_day025_result_csvs(db_path: Path, repo_root: Path) -> None:
    day = repo_root / "days" / DAY025
    res = day / "results"
    sql = _result_map(day / "query.sql", db_path)
    for name in DAY025_FILES:
        path = res / name
        assert path.exists(), f"missing results/{name}"
        saved = pd.read_csv(path)
        live = sql[name[:-4]].reset_index(drop=True)
        assert list(saved.columns) == list(live.columns), name
        assert len(saved) == len(live), name
        pd.testing.assert_frame_equal(saved, live, check_dtype=False, rtol=1e-9, atol=1e-9)

    f = pd.read_csv(res / "screening_funnel.csv").set_index("step_order")["pairs"].astype(int)
    assert int(f.loc[3]) == 227641 and int(f.loc[9]) == 89 and int(f.loc[10]) == 6
    tp = pd.read_csv(res / "top_candidate_pairs.csv", dtype={"patient_a": str, "patient_b": str})
    assert len(tp) == 89 and int(tp["ge2_same_day_provider"].sum()) == 6
    bc = pd.read_csv(res / "by_clinic.csv").set_index("clinic_id")
    rural = bc.loc[["C03", "C06"], "full_profile_2plus_same_day_clinic_pairs"].astype(int).sum()
    assert int(rural) == 53
    ab = pd.read_csv(res / "by_age_band.csv").set_index("age_band")
    assert int(ab["full_profile_2plus_same_day_clinic_pairs"].sum()) == 89
    assert int(ab["sex_payer_same_day_provider_pairs"].sum()) == 1700
    assert int(ab["full_profile_same_day_provider_pairs"].sum()) == 685


def test_day025_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY025
    r = _result_map(day / "query.sql", db_path)
    res = day / "results"
    readme = (day / "README.md").read_text(encoding="utf-8")
    n = lambda v: f"{int(v):,}"
    sym = lambda s: str(s).replace(">=", "≥").replace("+/-", "±")
    required = ["227,641", "997,404", "31,996,000", "11,382.0", "1,422.8", "89 pairs", "pandas matches SQL"]

    for row in r["screening_funnel"].itertuples():
        prior = "" if pd.isna(row.pct_of_prior_step) else f"{float(row.pct_of_prior_step):.2f}%"
        required.append(
            f"| {int(row.step_order)} | {sym(row.step)} | {n(row.pairs)} | {prior} | {float(row.pct_of_loose_queue):,.4f}% | "
            f"{float(row.him_review_hours):,.1f} | {float(row.him_review_days_8h):,.1f} |"
        )
    for row in r["by_clinic"].itertuples():
        required.append(
            f"| {row.clinic_id} {row.clinic_name} | {row.geography} | {n(row.patients)} | {n(row.total_appts)} | "
            f"{float(row.appts_per_patient):.2f} | {float(row.rural_pct):.1f}% | {n(row.loose_pairs_3d)} | "
            f"{n(row.same_day_clinic_pairs)} | {n(row.same_day_provider_pairs)} | {n(row.full_profile_same_day_provider_pairs)} | "
            f"{n(row.full_profile_2plus_same_day_clinic_pairs)} | {n(row.full_profile_2plus_same_day_provider_pairs)} | "
            f"{float(row.share_of_loose_pct):.1f}% | {float(row.share_of_tight_queue_pct):.1f}% | {float(row.tight_per_loose_pct):.3f}% |"
        )
    for row in r["by_age_band"].itertuples():
        required.append(
            f"| {row.age_band} | {n(row.patients)} | {float(row.diabetes_pct):.1f}% | {float(row.hypertension_pct):.1f}% | "
            f"{n(row.loose_pairs_3d)} | {n(row.same_day_clinic_pairs)} | {n(row.same_day_provider_pairs)} | "
            f"{n(row.sex_payer_same_day_provider_pairs)} | {n(row.full_profile_same_day_provider_pairs)} | "
            f"{float(row.clinical_retain_pct):.1f}% | {float(row.clinical_eliminated_pct):.1f}% | "
            f"{n(row.full_profile_2plus_same_day_clinic_pairs)} |"
        )
    tp = pd.read_csv(res / "top_candidate_pairs.csv", dtype=str)
    for row in tp.head(6).itertuples():
        required.append(
            f"| {row.rank} | {row.patient_a} | {row.patient_b} | {row.home_clinic_id} | {row.age_band} | {row.sex} | "
            f"{row.payer_id} | {row.rural_flag} | {row.n_conditions} | {row.loose_matches} | {row.same_day_clinic_dates} | "
            f"{row.same_day_prov_dates} | {row.same_visit_type_modality} | {row.ge2_same_day_provider} |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 025 README figures not found:\n" + "\n".join(missing)


def test_day025_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY025 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day025_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY025 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code" and "".join(c.get("source", [])).strip()]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


DAY026 = "day-026-rolling-no-show-and-clinic-rank"
DAY026_FILES = [
    "clinic_monthly_rolling.csv",
    "clinic_summary.csv",
    "monthly_spread.csv",
    "rank_frequency.csv",
    "smoothing_comparison.csv",
]


def test_day026_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _result_map(repo_root / "days" / DAY026 / "query.sql", db_path)
    assert set(DAY026_FILES) <= {f"{k}.csv" for k in r}, sorted(r)

    cmr = r["clinic_monthly_rolling"]
    assert len(cmr) == 144
    assert cmr["clinic_id"].nunique() == 6 and cmr["year_month"].nunique() == 24
    assert int(cmr["eligible_visits"].sum()) == 45090
    assert int(cmr["no_shows"].sum()) == 7898
    c05 = cmr[cmr["clinic_id"] == "C05"]
    assert (c05["rank_monthly"] == 1).all() and (c05["rank_roll3"] == 1).all()
    assert int(c05["monthly_rank_changed"].sum()) == 0 and int(c05["roll3_rank_changed"].sum()) == 0

    cs = r["clinic_summary"].set_index("clinic_id")
    assert list(cs.index) == ["C05", "C04", "C03", "C06", "C01", "C02"]
    assert float(cs.loc["C05", "overall_no_show_pct"]) == 25.72
    assert float(cs.loc["C02", "overall_no_show_pct"]) == 15.20
    assert float(cs.loc["C04", "overall_no_show_pct"]) == 16.33
    assert int(cs.loc["C05", "months_rank_1_monthly"]) == 24
    assert int(cs.loc["C05", "months_rank_1_roll3"]) == 24

    sc = r["smoothing_comparison"].set_index("metric_view")
    assert int(sc.loc["Monthly raw", "peer_rank_changes"]) == 105
    assert int(sc.loc["3-month weighted rolling", "peer_rank_changes"]) == 84
    assert float(sc.loc["Monthly raw", "avg_gap_1_to_2_pp"]) == 7.45
    assert float(sc.loc["3-month weighted rolling", "avg_gap_1_to_2_pp"]) == 8.60
    assert float(sc.loc["3-month weighted rolling", "min_gap_1_to_2_pp"]) == 6.22
    assert float(sc.loc["Monthly raw", "avg_spread_2_to_6_pp"]) == 4.86
    assert float(sc.loc["3-month weighted rolling", "avg_spread_2_to_6_pp"]) == 2.67

    ms = r["monthly_spread"]
    assert len(ms) == 24
    assert (ms["rank1_clinic"] == "C05").all() and (ms["roll3_rank1_clinic"] == "C05").all()

    rf = r["rank_frequency"]
    assert len(rf) == 36
    assert int(rf["months_monthly_rank"].sum()) == 144
    assert int(rf["months_roll3_rank"].sum()) == 144


def test_day026_result_csvs(db_path: Path, repo_root: Path) -> None:
    day = repo_root / "days" / DAY026
    res = day / "results"
    sql = _result_map(day / "query.sql", db_path)
    for name in DAY026_FILES:
        path = res / name
        assert path.exists(), f"missing results/{name}"
        saved = pd.read_csv(path)
        live = sql[name[:-4]].reset_index(drop=True)
        assert list(saved.columns) == list(live.columns), name
        assert len(saved) == len(live), name
        pd.testing.assert_frame_equal(saved, live, check_dtype=False, rtol=1e-9, atol=1e-9)


def test_day026_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / DAY026
    r = _result_map(day / "query.sql", db_path)
    readme = (day / "README.md").read_text(encoding="utf-8")
    required = ["45,090", "25.72%", "15.20%", "16.33%", "105", "91.3%", "8.60 pp", "6.22 pp", "2.67 pp", "pandas matches SQL"]
    for row in r["smoothing_comparison"].itertuples():
        required.append(
            f"| {row.metric_view} | {int(row.c05_months_rank_1)} / 24 | {int(row.peer_rank_changes)} | "
            f"{int(row.peer_transitions)} | {float(row.peer_rank_change_pct):.1f}% | "
            f"{float(row.avg_gap_1_to_2_pp):.2f} pp | {float(row.min_gap_1_to_2_pp):.2f} pp | "
            f"{float(row.avg_spread_2_to_6_pp):.2f} pp | {float(row.avg_clinic_sd_pp):.2f} pp |"
        )
    missing = [x for x in required if x not in readme]
    assert not missing, "Day 026 README figures not found:\n" + "\n".join(missing)


def test_day026_chart_exists(repo_root: Path) -> None:
    chart = repo_root / "days" / DAY026 / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000


def test_day026_notebook_has_outputs(repo_root: Path) -> None:
    import json

    nb = json.loads((repo_root / "days" / DAY026 / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code" and "".join(c.get("source", [])).strip()]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


def _day_common_checks(repo_root: Path, day_name: str, date: str) -> str:
    day = repo_root / "days" / day_name
    readme = (day / "README.md").read_text(encoding="utf-8")
    assert f"**Date:** {date} (America/New_York)" in readme, f"{day_name} README date should be {date}"
    chart = day / "chart.png"
    assert chart.exists()
    assert chart.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert chart.stat().st_size > 20_000
    return readme


def _notebook_checks(repo_root: Path, day_name: str) -> None:
    import json

    nb = json.loads((repo_root / "days" / day_name / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code" and "".join(c.get("source", [])).strip()]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("image/png" in o.get("data", {}) for o in outputs)
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


def _saved_results_match_sql(repo_root: Path, db_path: Path, day_name: str) -> dict[str, pd.DataFrame]:
    day = repo_root / "days" / day_name
    sql = _result_map(day / "query.sql", db_path)
    for name, live in sql.items():
        path = day / "results" / f"{name}.csv"
        assert path.exists(), f"missing results/{name}.csv"
        saved = pd.read_csv(path)
        assert list(saved.columns) == list(live.columns), name
        live = live.copy()
        for col in saved.columns:  # year columns come back from SQL as text but read from CSV as integers
            if pd.api.types.is_numeric_dtype(saved[col]) and not pd.api.types.is_numeric_dtype(live[col]):
                live[col] = pd.to_numeric(live[col])
        pd.testing.assert_frame_equal(saved.reset_index(drop=True), live.reset_index(drop=True),
                                      check_dtype=False, rtol=1e-9, atol=1e-9)
    return sql


DAY027 = "day-027-discharge-to-primary-care-followup"
DAY028 = "day-028-denial-rework-queue"
DAY029 = "day-029-inpatient-pharmacy-spend-concentration"
DAY030 = "day-030-year-in-review-executive-brief"


def test_day027_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _saved_results_match_sql(repo_root, db_path, DAY027)
    flow = r["cohort_flow"].set_index("step_order")
    assert int(flow.loc[1, "stays"]) == 2806
    assert int(flow.loc[3, "stays"]) == 2603
    assert int(flow.loc[6, "stays"]) == 2511
    w = r["window_rates"].set_index("window_days")
    assert int(w.loc[30, "completed_within"]) == 447
    assert float(w.loc[30, "completed_within_pct"]) == 17.8
    assert float(w.loc[7, "completed_within_pct"]) == 4.4
    assert float(w.loc[14, "completed_within_pct"]) == 9.1
    assert float(w.loc[90, "completed_within_pct"]) == 43.1
    assert int(w.loc[30, "scheduled_not_completed_within"]) == 124
    km = r["km_median"]
    allev = km[km["grouping"] == "all"].iloc[0]
    assert int(allev["km_median_days"]) == 112
    hc = r["by_home_clinic"].set_index("home_clinic_id")
    assert float(hc.loc["C06", "completed_30d_pct"]) == 30.6
    assert float(hc.loc["C01", "completed_30d_pct"]) == 12.9
    ro = r["readmission_overlap"]
    readm = ro[ro["readmission_group"].str.startswith("Readmitted")].iloc[0]
    assert int(readm["stays"]) == 351 and int(readm["no_followup_before_readmission"]) == 323


def test_day027_readme_chart_notebook(repo_root: Path, db_path: Path) -> None:
    readme = _day_common_checks(repo_root, DAY027, "2026-12-16")
    for x in ["17.8%", "447 of 2,511", "112 days", "30.6%", "12.9%", "323", "pandas matches SQL"]:
        assert x in readme, f"Day 027 README missing {x}"
    _notebook_checks(repo_root, DAY027)


def test_day028_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _saved_results_match_sql(repo_root, db_path, DAY028)
    chk = r["denial_check"].iloc[0]
    assert int(chk["claims"]) == 39998 and int(chk["denied_claims"]) == 3359
    assert int(chk["denied_unpaid"]) == 3359 and int(chk["age_mismatches"]) == 0
    g = r["by_group"].set_index("rework_group")
    assert int(g.loc["Recoverable", "denied_claims"]) == 1742
    assert abs(float(g.loc["Recoverable", "denied_billed"]) - 1527199.70) < 0.01
    assert float(g.loc["Recoverable", "share_of_dollars_pct"]) == 57.0
    t = r["priority_tiers"].set_index("tier")
    assert int(t.loc["P1", "denied_claims"]) == 881
    assert abs(float(t.loc["P1", "denied_billed"]) - 854915.40) < 0.01
    p1 = r["p1_concentration"].iloc[0]
    assert int(p1["hospital_claims"]) == 59
    assert float(p1["hospital_dollar_pct"]) == 85.0
    assert float(p1["top20_dollar_pct"]) == 40.6
    assert len(r["p1_top_claims"]) == 20


def test_day028_readme_chart_notebook(repo_root: Path, db_path: Path) -> None:
    readme = _day_common_checks(repo_root, DAY028, "2026-12-19")
    for x in ["57.0%", "$1,527,199.70", "881", "$854,915.40", "85.0%", "40.6%", "pandas matches SQL"]:
        assert x in readme, f"Day 028 README missing {x}"
    _notebook_checks(repo_root, DAY028)


def test_day029_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _saved_results_match_sql(repo_root, db_path, DAY029)
    oc = r["order_check"].iloc[0]
    assert int(oc["dispensed"]) == 11986 and int(oc["missing_class_or_cost"]) == 0
    cs = r["concentration_summary"].set_index("top_n")
    assert float(cs.loc[2, "top_spend_share_pct"]) == 77.4
    assert float(cs.loc[2, "top_order_share_pct"]) == 24.0
    assert float(cs.loc[3, "top_spend_share_pct"]) == 88.8
    cl = r["class_spend"].set_index("drug_class")
    assert float(cl.loc["antidiabetic", "share_of_spend_pct"]) == 49.0
    ha = r["high_alert_summary"].set_index("alert_group")
    assert float(ha.loc["High-alert", "share_of_spend_pct"]) == 83.3
    ps = r["product_spend"].sort_values("spend_rank")
    assert float(ps.iloc[4]["cumulative_spend_pct"]) == 83.8


def test_day029_readme_chart_notebook(repo_root: Path, db_path: Path) -> None:
    readme = _day_common_checks(repo_root, DAY029, "2026-12-21")
    for x in ["77.4%", "$70,516.85", "24.0%", "49.0%", "83.8%", "61.5%", "pandas matches SQL"]:
        assert x in readme, f"Day 029 README missing {x}"
    _notebook_checks(repo_root, DAY029)


def test_day030_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _saved_results_match_sql(repo_root, db_path, DAY030)
    sc = r["kpi_scorecard"]
    assert len(sc) == 8
    assert list(sc["value_2024"]) == [18.1, 27.9, 8.8, 13.5, 9.1, 15.2, 79.8, 29.6]
    assert list(sc["value_2025"]) == [17.0, 31.8, 9.0, 14.5, 8.7, 15.5, 78.6, 49.8]
    assert sc["direction"].value_counts().to_dict() == {"Flat": 3, "Improved": 2, "Worsened": 2, "Context": 1}
    sh = r["shift_late_missed"].set_index("shift")
    assert int(sh.loc["Night", "doses_2025"]) == 3220
    assert float(sh.loc["Night", "late_missed_2025_pct"]) == 25.5
    assert float(sh.loc["Day", "late_missed_2025_pct"]) == 10.3
    cn = r["clinic_no_show"].set_index("clinic_id")
    assert float(cn.loc["C05", "no_show_2025_pct"]) == 25.0
    am = r["a1c_missed_opportunities"]
    a25 = am[am["year"].astype(str) == "2025"].iloc[0]
    assert int(a25["not_tested"]) == 297 and int(a25["not_tested_with_visit"]) == 261


def test_day030_readme_chart_notebook(repo_root: Path, db_path: Path) -> None:
    readme = _day_common_checks(repo_root, DAY030, "2026-12-22")
    for x in ["20.2", "29.6%", "49.8%", "18.1%", "17.0%", "13.5%", "14.5%", "79.8%", "78.6%",
              "25.5%", "10.3%", "261", "297", "87.9%", "recommended actions", "pandas matches SQL"]:
        assert x in readme, f"Day 030 README missing {x}"
    _notebook_checks(repo_root, DAY030)


DAY031 = "day-031-inpatient-length-of-stay"


def test_day031_query_numbers(repo_root: Path, db_path: Path) -> None:
    r = _saved_results_match_sql(repo_root, db_path, DAY031)
    chk = r["data_check"].iloc[0]
    assert int(chk["stays"]) == 2806 and int(chk["bed_days"]) == 10976
    assert int(chk["missing_values"]) == 0 and int(chk["los_date_mismatches"]) == 0
    total = r["long_stay_total"].iloc[0]
    assert int(total["long_stays"]) == 143 and int(total["days_above_p90"]) == 172
    assert int(total["flat_7_day_stays"]) == 141 and int(total["flat_7_day_sepsis_stays"]) == 65
    assert len(r["long_stay_worklist"]) == 143
    assert int(r["by_condition"]["stays"].sum()) == 2806
    assert int(r["by_disposition"]["stays"].sum()) == 2806


def test_day031_readme_matches_results(repo_root: Path) -> None:
    day = repo_root / "days" / DAY031
    readme = (day / "README.md").read_text(encoding="utf-8")
    for row in pd.read_csv(day / "results" / "by_condition.csv").itertuples():
        assert f"| {row.stays:,} | {row.bed_days:,} | {row.share_of_bed_days_pct:.1f}% | {row.mean_los:.2f} |" in readme
    for text in ("**2,806**", "**10,976**", "**143**", "**172**", "**141**", "**65**", "31.6%"):
        assert text in readme, text


def test_day031_chart_and_notebook(repo_root: Path) -> None:
    import json

    day = repo_root / "days" / DAY031
    chart = (day / "chart.png").read_bytes()
    assert chart[:8] == bytes([137, 80, 78, 71, 13, 10, 26, 10]) and len(chart) > 20_000
    nb = json.loads((day / "analysis.ipynb").read_text(encoding="utf-8"))
    code = [c for c in nb["cells"] if c["cell_type"] == "code"]
    assert code and all(c.get("execution_count") for c in code)
    outputs = [o for c in code for o in c.get("outputs", [])]
    assert not [o for o in outputs if o.get("output_type") == "error"]
    assert any("pandas matches SQL" in "".join(o.get("text", "")) for o in outputs)


def test_day032_ed_funnel_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-032-ed-throughput-funnel"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert (int(check["seen_visits"]), int(check["lwbs_visits"])) == (7286, 714)
    assert int(check["seen_missing_timestamp"]) == 0
    assert int(check["seen_out_of_order"]) == 0

    sm = r["stage_means"].set_index("acuity")
    parts = sm["door_to_triage"] + sm["triage_to_provider"] + sm["provider_to_departure"]
    assert (parts - sm["total_los"]).abs().max() <= 0.2
    assert sm["pct_of_los_before_provider"].tolist() == [25.3, 31.1, 37.8, 44.3, 51.5]

    fn = r["funnel"].set_index("acuity")
    assert int(fn["arrivals"].sum()) == 8000
    assert fn["seen_within_60_pct"].tolist() == [68.3, 37.3, 15.7, 4.8, 0.9]
    assert fn["lwbs_pct"].tolist() == [3.0, 4.3, 6.9, 11.8, 14.5]


def test_day033_ed_admission_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-033-ed-admission-conversion"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert (int(check["seen_visits"]), int(check["admitted"])) == (7286, 1324)
    assert int(check["bad_los"]) == 0

    bc = r["by_complaint"].set_index("complaint")
    assert int(bc["admitted"].sum()) == 1324
    assert bc.loc["chest_pain", "admit_pct"] == 21.1
    assert bc.loc["shortness_of_breath", "admit_pct"] == 16.9

    gap = r["los_gap"].iloc[0]
    assert (gap["crude_gap"], gap["same_acuity_gap"]) == (4.0, 1.7)
    assert (day / "chart.png").stat().st_size > 10_000


def test_day034_payer_collection_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-034-payer-payment-speed-and-collection"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert (int(check["claims"]), int(check["paid"]), int(check["denied"]), int(check["pending"])) == (39998, 34499, 3359, 2140)
    assert int(check["paid_missing_days"]) == 0 and int(check["overpaid"]) == 0 and int(check["unmatched_payer"]) == 0
    assert round(100 * check["collected"] / check["billed"], 1) == 61.5

    bp = r["by_payer"].set_index("payer")
    assert int(bp["claims"].sum()) == 39998
    assert bp.loc["Medicare FFS", "net_collection_pct"] == 64.4
    assert bp.loc["Birch HMO", "net_collection_pct"] == 55.1
    assert bp.loc["Birch HMO", "billed_on_paid_pct"] == 77.6
    assert bp["mean_days_to_pay"].min() == 25.3 and bp["mean_days_to_pay"].max() == 26.4

    ct = r["by_claim_type"].set_index("claim_type")
    assert (ct.loc["hospital", "mean_days_to_pay"], ct.loc["professional", "mean_days_to_pay"]) == (31.0, 25.2)
    assert ct.loc["hospital", "paid_over_45_pct"] == 18.5

    readme = (day / "README.md").read_text(encoding="utf-8")
    for s in ["61.5%", "64.4%", "55.1%", "77.6%", "$641,315", "18.5%"]:
        assert s in readme, s
    assert (day / "chart.png").stat().st_size > 10_000


def test_day035_multimorbidity_numbers(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-035-chronic-condition-multimorbidity"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert (int(check["patients"]), int(check["inpatient_stays"]), int(check["patients_with_stay"])) == (8000, 2806, 2014)
    assert int(check["appts_unmatched_patient"]) == 0 and int(check["stays_unmatched_patient"]) == 0
    assert int(check["bad_condition_flags"]) == 0 and int(check["max_condition_count"]) == 3

    bc = r["by_condition_count"].set_index("condition_count")
    assert bc["patients"].tolist() == [4563, 2715, 671, 51]
    assert int(bc["inpatient_stays"].sum()) == 2806
    assert bc["completed_per_patient"].tolist() == [4.64, 4.66, 4.68, 4.51]
    assert bc["admission_rate_pct"].tolist() == [20.1, 28.8, 41.4, 68.6]
    assert bc["stays_per_100_patients"].tolist() == [25.9, 41.1, 64.1, 149.0]

    ms = r["multimorbidity_summary"].set_index("grp")
    assert int(ms.loc["2+ conditions", "patients"]) == 722
    assert ms.loc["2+ conditions", "admission_rate_pct"] == 43.4
    assert ms.loc["0-1 conditions", "admission_rate_pct"] == 23.4
    assert ms.loc["2+ conditions", "share_of_stays_pct"] == 18.0

    combo = r["by_condition_combination"].set_index("conditions")
    assert int(combo["patients"].sum()) == 8000
    assert combo.loc["hypertension", "admission_rate_pct"] == 24.1
    assert combo.loc["heart failure", "admission_rate_pct"] == 70.9

    readme = (day / "README.md").read_text(encoding="utf-8")
    for s in ["20.1%", "68.6%", "722", "9.0%", "18.0%", "43.4%", "23.4%", "70.9%", "24.1%", "4.51", "149.0"]:
        assert s in readme, s
    assert (day / "chart.png").stat().st_size > 10_000


def test_day036_medication_route_drug_class(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-036-medication-timeliness-by-route-drug-class"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert int(check["doses"]) == int(check["joined_doses"]) == 20410
    for col in ["doses_unmatched_order", "doses_unmatched_drug", "orders_disagree_with_drug",
                "doses_disagree_with_order", "doses_on_cancelled_orders", "bad_labels", "status_mismatches"]:
        assert int(check[col]) == 0, col

    m = r["by_route_and_alert"].set_index(["route", "drug_group"])
    cross = r["by_route_and_alert"].query("scheme == 3")
    assert cross["doses"].tolist() == [2058, 302, 4125, 13925]
    assert cross["late_or_missed_rate_pct"].tolist() == [14.2, 11.9, 15.8, 15.4]
    assert m.loc[("All", "High-alert"), "late_or_missed_rate_pct"] == 15.3
    assert m.loc[("All", "Standard"), "late_or_missed_rate_pct"] == 15.3
    assert m.loc[("IV", "All"), "late_or_missed_rate_pct"] == 13.9
    assert m.loc[("Oral", "All"), "late_or_missed_rate_pct"] == 15.5

    for name in ["by_drug_class_and_route", "by_year", "by_dose_sequence"]:
        assert int(r[name]["doses"].sum()) == 20410, name
        assert int(r[name]["late_or_missed"].sum()) == 3128, name

    h = r["high_alert_classes"]
    assert int(h["missed"].sum()) == 328
    assert int(h.loc[h["route"] == "Oral", "missed"].sum()) == 229
    assert (h.iloc[0]["drug_class"], h.iloc[0]["route"], int(h.iloc[0]["missed"])) == ("antidiabetic", "Oral", 94)

    s = r["same_drug_standardization"].iloc[0]
    assert int(s["drugs"]) == 9
    assert (s["iv_standardized_rate_pct"], s["oral_standardized_rate_pct"]) == (14.0, 15.6)
    assert int(s["drugs_oral_higher"]) == 6

    e = r["stay_exposure"].set_index(["route", "drug_group"])
    assert int(e.loc[("All", "High-alert"), "stays"]) == 2105
    assert e.loc[("All", "High-alert"), "stays_with_late_or_missed_pct"] == 36.7

    readme = (day / "README.md").read_text(encoding="utf-8")
    for table in ["by_drug_class_and_route"]:
        for _, row in r[table].iterrows():
            cells = [
                row["drug_class"].replace("_", " "),
                row["drug_group"],
                row["route"],
                f'{int(row["doses"]):,}',
                f'{row["late_rate_pct"]:.1f}%',
                f'{row["missed_rate_pct"]:.1f}%',
                f'{row["late_or_missed_rate_pct"]:.1f}%',
                f'{int(row["late_or_missed"]):,}',
                f'{row["share_of_late_or_missed_pct"]:.1f}%',
            ]
            assert "| " + " | ".join(cells) + " |" in readme, cells
    for s_ in ["15.3%", "945 of 6,183", "15.5%", "13.9%", "15.8%", "69.8%", "36.7%", "772", "2,105"]:
        assert s_ in readme, s_
    assert (day / "chart.png").stat().st_size > 10_000


def test_day037_cancellation_patterns(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-037-outpatient-cancellation-patterns"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert int(check["appointments"]) == int(check["distinct_appointments"]) == int(check["joined_appointments"]) == 49538
    for col in ["unmatched_dates", "duplicate_dates", "bad_values", "lead_mismatches", "weekend_appointments"]:
        assert int(check[col]) == 0, col

    o = r["overall"].iloc[0]
    assert (int(o["appointments"]), int(o["completed"]), int(o["cancelled"]), int(o["no_shows"])) == (49538, 37192, 4448, 7898)
    assert (o["cancellation_rate_pct"], o["no_show_share_pct"], o["no_show_rate_pct"], o["not_completed_rate_pct"]) == (9.0, 15.9, 17.5, 24.9)

    for name in ["by_lead_band", "by_weekday", "by_visit_type", "by_lead_group", "by_visit_type_and_lead"]:
        t = r[name]
        assert int(t["appointments"].sum()) == 49538, name
        assert int(t["cancelled"].sum()) == 4448, name
        assert int(t["no_shows"].sum()) == 7898, name
        assert ((t["completed"] + t["cancelled"] + t["no_shows"]) == t["appointments"]).all(), name

    lead = r["by_lead_band"]
    assert lead["appointments"].tolist() == [11739, 10406, 12484, 13341, 1568]
    assert lead["cancellation_rate_pct"].tolist() == [8.6, 8.8, 8.6, 9.4, 12.0]
    assert lead["no_show_share_pct"].tolist() == [9.6, 11.8, 16.8, 22.2, 30.4]
    assert lead["no_show_rate_pct"].tolist() == [10.6, 13.0, 18.4, 24.5, 34.6]

    week = r["by_weekday"]
    assert week["weekday"].tolist() == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
    assert week["cancellation_rate_pct"].tolist() == [9.0, 8.9, 8.9, 9.0, 9.1]
    assert week["no_show_share_pct"].tolist() == [16.3, 15.4, 16.6, 15.5, 15.9]

    visit = r["by_visit_type"]
    assert visit["visit_type"].tolist() == ["preventive", "new_patient", "acute", "chronic_followup"]
    assert visit["cancellation_rate_pct"].tolist() == [10.4, 9.8, 8.5, 8.4]
    assert visit["cancelled"].tolist() == [1033, 493, 1040, 1882]

    groups = r["by_lead_group"].set_index("lead_group")
    assert int(groups.loc["15+ days", "appointments"]) == 14909
    assert groups.loc["15+ days", "pct_of_no_shows"] == 43.6

    adj = r["visit_type_lead_adjusted"].set_index("visit_type")
    assert abs(adj["expected_cancelled"].sum() - 4448) < 0.2
    assert abs(adj["expected_no_shows"].sum() - 7898) < 0.2
    assert adj["cancel_observed_to_expected"].tolist() == [1.15, 1.06, 0.98, 0.93]
    assert adj["no_show_observed_to_expected"].tolist() == [1.07, 1.13, 0.99, 0.94]


def test_day037_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    name = "day-037-outpatient-cancellation-patterns"
    day = repo_root / "days" / name
    readme = _day_common_checks(repo_root, name, "2026-12-30")
    _notebook_checks(repo_root, name)
    r = _saved_results_match_sql(repo_root, db_path, name)

    labels = {"preventive": "Preventive", "new_patient": "New patient", "acute": "Acute",
              "chronic_followup": "Chronic follow-up"}
    rows = [[c.strip() for c in line.strip().strip("|").split("|")]
            for line in readme.splitlines() if line.startswith("|")]

    for table, key in [("by_lead_band", "lead_band"), ("by_weekday", "weekday"), ("by_visit_type", "visit_type")]:
        for _, a in r[table].iterrows():
            cells = [
                labels.get(a[key], a[key]),
                f'{int(a["appointments"]):,}',
                f'{int(a["cancelled"]):,}',
                f'{int(a["no_shows"]):,}',
                f'{a["no_show_share_pct"]:.1f}%',
                f'{a["no_show_rate_pct"]:.1f}%',
                f'{a["not_completed_rate_pct"]:.1f}%',
                f'{a["pct_of_cancellations"]:.1f}%',
            ]
            matches = [row for row in rows if len(row) == 9 and row[:3] + row[4:] == cells
                       and row[3].startswith(f'{a["cancellation_rate_pct"]:.1f}% (')]
            assert matches, (table, cells)

    bands = r["by_lead_band"]["lead_band"].tolist()
    cross = r["by_visit_type_and_lead"].set_index(["visit_type", "lead_band"])
    for col in ["cancellation_rate_pct", "no_show_share_pct"]:
        for v, label in labels.items():
            vals = [f"{cross.loc[(v, b), col]:.1f}%" if (v, b) in cross.index else "—" for b in bands]
            assert [label] + vals in rows, (col, label)

    for _, a in r["visit_type_lead_adjusted"].iterrows():
        expected = [labels[a["visit_type"]], f'{int(a["cancelled"]):,}', f'{a["expected_cancelled"]:,.1f}',
                    f'{a["cancel_observed_to_expected"]:.2f}', f'{int(a["no_shows"]):,}',
                    f'{a["expected_no_shows"]:,.1f}', f'{a["no_show_observed_to_expected"]:.2f}']
        assert expected in rows, expected

    year = r["by_year"].set_index(["year", "lead_band"])
    for b in bands:
        expected = [b]
        for y in [2024, 2025]:
            for col in ["cancellation_rate_pct", "no_show_share_pct"]:
                expected.append(f"{year.loc[(y, b), col]:.1f}%")
        assert expected in rows, expected

    for s in ["49,538", "4,448", "7,898", "12,346", "24.9%", "30.1%", "32.5%", "43.6%", "48.0%", "13.4%"]:
        assert s in readme, s


def test_day038_provider_access_balance(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-038-provider-access-balance"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert int(check["appointments"]) == int(check["distinct_appointments"]) == int(check["joined_appointments"]) == 49538
    assert int(check["providers"]) == int(check["distinct_providers"]) == 38
    assert (int(check["outpatient_providers"]), int(check["providers_without_appointments"])) == (24, 14)
    for col in ["unmatched_providers", "unexpected_providers_without_appointments", "clinic_mismatches",
                "bad_values", "bad_provider_values"]:
        assert int(check[col]) == 0, col

    o = r["overall"].iloc[0]
    assert (int(o["completed"]), int(o["no_shows"]), int(o["cancelled"]), int(o["virtual"])) == (37192, 7898, 4448, 11102)
    assert (o["completed_per_provider"], o["no_show_rate_pct"], o["virtual_share_pct"]) == (1549.7, 17.5, 29.9)

    for name in ["by_credential", "by_specialty", "by_specialty_credential", "by_clinic", "by_clinic_group",
                 "by_provider", "by_modality", "by_year", "by_clinic_group_and_provider_group"]:
        t = r[name]
        assert int(t["appointments"].sum()) == 49538, name
        assert int(t["completed"].sum()) == 37192, name
        assert int(t["no_shows"].sum()) == 7898, name
        assert int(t["virtual"].sum()) == 11102, name
        assert ((t["completed"] + t["cancelled"] + t["no_shows"]) == t["appointments"]).all(), name
        assert ((t["video"] + t["audio"]) == t["virtual"]).all(), name
        if "daily_slots" in t and name != "by_year":
            assert int(t["daily_slots"].sum()) == 132, name

    groups = r["by_specialty_credential"]
    assert groups["provider_group"].tolist() == ["Family Medicine - MD", "Family Medicine - NP",
                                                 "Internal Medicine - MD", "Pediatrics - MD"]
    assert groups["providers"].tolist() == [6, 6, 6, 6]
    assert groups["completed"].tolist() == [10254, 8281, 10244, 8413]
    assert groups["completed_per_provider"].tolist() == [1709.0, 1380.2, 1707.3, 1402.2]
    assert groups["completed_per_daily_slot"].tolist() == [284.8, 276.0, 284.6, 280.4]
    assert groups["no_show_rate_pct"].tolist() == [17.2, 18.1, 17.6, 17.2]
    assert groups["virtual_share_pct"].tolist() == [29.4, 30.6, 29.9, 29.7]

    prov = r["by_provider"]
    assert len(prov) == 24
    assert prov.loc[prov["clinic_id"] == "C05", "no_show_rate_pct"].min() > prov.loc[prov["clinic_id"] != "C05", "no_show_rate_pct"].max()
    comp = r["comparisons"].iloc[0]
    assert (comp["np_completed_gap_pct"], comp["np_gap_per_daily_slot_pct"], comp["c05_excess_no_shows"]) == (19.2, 3.1, 738.5)

    adj = r["clinic_adjusted"]
    assert abs(adj["expected_no_shows"].sum() - 7898) < 0.3
    assert int(r["patient_overlap"].iloc[0]["patients_seen"]) == 7888

    year = r["by_year"].set_index(["year", "provider_group"])
    for g in groups["provider_group"]:
        if g == "Pediatrics - MD":
            assert (int(year.loc[(2024, g), "completed"]), int(year.loc[(2025, g), "completed"])) == (4219, 4194)
        else:
            assert year.loc[(2025, g), "completed"] > year.loc[(2024, g), "completed"]
        assert year.loc[(2025, g), "no_show_rate_pct"] < year.loc[(2024, g), "no_show_rate_pct"]
        assert year.loc[(2025, g), "virtual_share_pct"] > year.loc[(2024, g), "virtual_share_pct"]


def test_day038_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    from math import sqrt

    name = "day-038-provider-access-balance"
    readme = _day_common_checks(repo_root, name, "2026-12-31")
    _notebook_checks(repo_root, name)
    r = _saved_results_match_sql(repo_root, db_path, name)
    rows = [[c.strip() for c in line.strip().strip("|").split("|")]
            for line in readme.splitlines() if line.startswith("|")]
    labels = {"MD": "Physician (MD)", "NP": "Nurse practitioner (NP)",
              "in_person": "In person", "video": "Video", "audio": "Audio"}

    def interval(k, n, value):
        z = 1.96
        ph = k / n
        d = 1 + z * z / n
        centre = (ph + z * z / (2 * n)) / d
        half = z * sqrt(ph * (1 - ph) / n + z * z / (4 * n * n)) / d
        return f"{value:.1f}% ({100 * (centre - half):.1f}–{100 * (centre + half):.1f})"

    expected_rows = []
    for table, key in [("by_credential", "credential"), ("by_specialty", "specialty"),
                       ("by_specialty_credential", "provider_group")]:
        for _, a in r[table].iterrows():
            expected_rows.append([
                labels.get(a[key], a[key]), f'{int(a["providers"]):,}', f'{int(a["completed"]):,}',
                f'{a["completed_per_provider"]:,.1f}', f'{a["completed_per_daily_slot"]:,.1f}',
                f'{int(a["patients_seen"]):,}',
                interval(a["no_shows"], a["completed"] + a["no_shows"], a["no_show_rate_pct"]),
                interval(a["virtual"], a["completed"], a["virtual_share_pct"]),
            ])

    for _, a in r["by_clinic"].iterrows():
        expected_rows.append([
            a["clinic_id"], f'{int(a["completed"]):,}', f'{a["completed_per_provider"]:,.1f}',
            f'{int(a["no_shows"]):,}',
            interval(a["no_shows"], a["completed"] + a["no_shows"], a["no_show_rate_pct"]),
            f'{a["virtual_share_pct"]:.1f}%', f'{a["video_share_pct"]:.1f}%', f'{a["audio_share_pct"]:.1f}%',
        ])

    cg = r["by_clinic_group_and_provider_group"].set_index(["clinic_group", "provider_group"])
    for g in r["by_specialty_credential"]["provider_group"]:
        expected_rows.append([g] + [f"{cg.loc[(c, g), col]:.1f}%"
                                    for col in ["no_show_rate_pct", "virtual_share_pct"]
                                    for c in ["C05", "Other five clinics"]])

    for _, a in r["clinic_adjusted"].iterrows():
        expected_rows.append([a["provider_group"], f'{int(a["no_shows"]):,}',
                              f'{a["expected_no_shows"]:,.1f}', f'{a["observed_to_expected"]:.2f}'])

    for _, a in r["by_modality"].iterrows():
        expected_rows.append([
            labels[a["modality"]], f'{int(a["appointments"]):,}', f'{int(a["completed"]):,}',
            f'{int(a["no_shows"]):,}',
            interval(a["no_shows"], a["completed"] + a["no_shows"], a["no_show_rate_pct"]),
            f'{a["pct_of_no_shows"]:.1f}%',
        ])

    for _, a in r["by_year"].iterrows():
        expected_rows.append([str(int(a["year"])), a["provider_group"], f'{int(a["completed"]):,}',
                              f'{a["completed_per_provider"]:,.1f}', f'{a["no_show_rate_pct"]:.1f}%',
                              f'{a["virtual_share_pct"]:.1f}%'])

    for expected in expected_rows:
        assert expected in rows, expected

    # Every data row in the README tables must correspond to a checked result.
    headers = {"Credential", "Specialty", "Specialty and credential", "Clinic", "Modality", "Year"}
    data_rows = [row for row in rows if row[0] not in headers and row[0] != "---"]
    assert len(data_rows) == len(expected_rows)

    for s in ["49,538", "37,192", "7,888", "1,549.7", "7,898", "17.5%", "11,102", "29.9%",
              "328.8", "19.2%", "3.1%", "7,151", "90.7%", "1,930", "25.7%", "15.9%", "738.5"]:
        assert s in readme, s


def test_day039_ed_high_utilizer_cohort(repo_root: Path, db_path: Path) -> None:
    day = repo_root / "days" / "day-039-ed-high-utilizer-cohort"
    r = _result_map(day / "query.sql", db_path)

    check = r["data_check"].iloc[0]
    assert int(check["ed_visits"]) == int(check["distinct_ed_visits"]) == int(check["joined_visits"]) == 8000
    assert int(check["dim_patients"]) == int(check["distinct_dim_patients"]) == 8000
    assert (int(check["ed_patients"]), int(check["patients_without_ed_visits"]), int(check["bad_values"])) == (4897, 3103, 0)

    c = r["cohorts"].set_index("cohort")
    high = c.loc["Frequent (3+ visits)"]
    low = c.loc["Other (1-2 visits)"]
    assert (int(high["patients"]), int(high["visits"]), high["patient_share_pct"], high["visit_share_pct"]) == (742, 2523, 15.2, 31.5)
    assert (int(low["patients"]), int(low["visits"]), low["patient_share_pct"], low["visit_share_pct"]) == (4155, 5477, 84.8, 68.5)

    for name in ["by_complaint", "by_disposition", "by_acuity"]:
        t = r[name]
        assert int(t["frequent_visits"].sum()) == 2523, name
        assert int(t["other_visits"].sum()) == 5477, name
        assert (t["absolute_difference_pp"] < 2).all(), name

    assert int(r["by_frequency"]["patients"].sum()) == 4897
    assert int(r["by_frequency"]["visits"].sum()) == 8000
    cd = r["by_complaint_disposition"]
    assert ((cd["discharged"] + cd["admitted"] + cd["transferred"] + cd["lwbs"]) == cd["frequent_visits"]).all()
    assert cd["frequent_visits"].tolist() == r["by_complaint"]["frequent_visits"].tolist()

    for name in ["by_age", "by_chronic", "combined_patient_groups"]:
        t = r[name]
        assert int(t["ed_patients"].sum()) == 4897, name
        assert int(t["frequent_patients"].sum()) == 742, name
        assert int(t["visits"].sum()) == 8000, name
        assert int(t["frequent_visits"].sum()) == 2523, name

    age = r["by_age"].set_index("age_band")
    assert age["frequent_patient_pct"].idxmax() == "75+"
    assert float(age.loc["75+", "frequent_patient_pct"]) == 26.3
    assert r["by_chronic"]["chronic_band"].tolist() == ["0", "1", "2+"]
    assert r["by_chronic"]["frequent_patient_pct"].tolist() == [13.1, 15.2, 26.0]
    year = r["by_year"]
    assert int(year["visits"].sum()) == 8000
    assert year["frequent_patients"].tolist() == [151, 133]
    assert year["frequent_visits"].tolist() == [493, 422]
    assert r["return_visits"]["return_visits"].tolist() == [1781, 1322]


def test_day039_readme_matches_results(repo_root: Path, db_path: Path) -> None:
    name = "day-039-ed-high-utilizer-cohort"
    readme = _day_common_checks(repo_root, name, "2027-01-01")
    _notebook_checks(repo_root, name)
    r = _saved_results_match_sql(repo_root, db_path, name)
    rows = [[c.strip() for c in line.strip().strip("|").split("|")]
            for line in readme.splitlines() if line.startswith("|")]

    def fmt(value, kind):
        if kind == "n":
            return f"{int(value):,}"
        if kind == "year":
            return str(int(value))
        if kind == "p":
            return f"{float(value):.1f}%"
        if kind == "2":
            return f"{float(value):.2f}"
        return str(value)

    mix = [("frequent_visits", "n"), ("frequent_pct", "p"), ("other_visits", "n"), ("other_pct", "p")]
    patient = [("ed_patients", "n"), ("frequent_patients", "n"), ("frequent_patient_pct", "p"),
               ("visits", "n"), ("frequent_visits", "n"), ("frequent_visit_pct", "p")]
    tables = {
        "cohorts": ("Cohort", [("cohort", "s"), ("patients", "n"), ("patient_share_pct", "p"),
                               ("visits", "n"), ("visit_share_pct", "p"), ("visits_per_patient", "2")]),
        "by_frequency": ("Visits per patient", [("frequency", "s"), ("patients", "n"), ("patient_share_pct", "p"),
                                                ("visits", "n"), ("visit_share_pct", "p")]),
        "by_complaint": ("Chief complaint", [("chief_complaint", "s")] + mix),
        "by_disposition": ("Disposition", [("disposition", "s")] + mix),
        "by_complaint_disposition": ("Complaint (frequent visitors)", [
            ("chief_complaint", "s"), ("frequent_visits", "n"), ("discharged", "n"),
            ("admitted", "n"), ("transferred", "n"), ("lwbs", "n")]),
        "by_age": ("Age band", [("age_band", "s")] + patient),
        "by_chronic": ("Chronic conditions", [("chronic_band", "s")] + patient),
        "by_year": ("Year", [("year", "year"), ("ed_patients", "n"), ("frequent_patients", "n"),
                             ("frequent_patient_pct", "p"), ("visits", "n"), ("frequent_visits", "n"),
                             ("frequent_visit_pct", "p")]),
        "return_visits": ("Cohort", [
            ("cohort", "s"), ("return_visits", "n"), ("returns_within_30_days", "n"),
            ("returns_within_30_days_pct", "p"), ("same_complaint_returns", "n"),
            ("same_complaint_returns_pct", "p")]),
    }
    expected_rows = []
    headers = set()
    for table, (header, specs) in tables.items():
        headers.add(header)
        for _, a in r[table].iterrows():
            expected_rows.append([fmt(a[k], kind) for k, kind in specs])

    # Header rows are identified by their full first line; "Visits per patient" is also a data-table header.
    header_rows = [row for row in rows if row[0] in headers and (
        row[1] in {"Patients", "Frequent visitors: visits", "Visits", "ED patients", "Return visits"})]
    data_rows = [row for row in rows if row not in header_rows and row[0] != "---"]
    assert data_rows == expected_rows

    for s in ["8,000", "4,897", "3,103", "742", "15.2%", "2,523", "31.5%", "26.3%", "48.2%", "12.2%", "10.6%"]:
        assert s in readme, s
