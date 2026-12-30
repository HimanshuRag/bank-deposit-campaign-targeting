from pathlib import Path
import json
import re
import sys
import xml.etree.ElementTree as ET

import duckdb
import pandas as pd
import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from download_data import RAW, verify
import run_pipeline

T = ROOT / "outputs" / "tables"


def table(name):
    return pd.read_csv(T / f"{name}.csv")


@pytest.fixture(scope="module")
def raw():
    if not RAW.exists():
        pytest.fail("Missing raw data; run python scripts/download_data.py")
    verify(RAW.read_bytes())
    return pd.read_csv(RAW, sep=";")


@pytest.fixture(scope="module")
def db(raw):
    path = ROOT / "outputs" / "bank_campaign.duckdb"
    if not path.exists():
        pytest.fail("Missing database; run python scripts/run_pipeline.py")
    con = duckdb.connect(str(path), read_only=True)
    yield con
    con.close()


def test_source_and_totals(raw):
    o = table("kpi_overall").iloc[0]
    assert len(raw) == o.records == 41188
    assert o.subscriptions == (raw.y == "yes").sum()
    assert o.contacts == raw.campaign.sum()
    assert (o.first_period, o.last_period) == ("2008-05", "2010-11")


@pytest.mark.parametrize("name", [
    "kpi_by_year", "kpi_by_month", "kpi_by_previous_outcome", "kpi_by_channel",
    "kpi_by_job", "kpi_by_contact_band", "kpi_by_duration", "kpi_by_year_channel",
    "kpi_tier_segments", "kpi_tier_by_year",
])
def test_partitions_reconcile(raw, name):
    d = table(name)
    assert d.records.sum() == len(raw)
    assert d.subscriptions.sum() == (raw.y == "yes").sum()
    assert d.contacts.sum() == raw.campaign.sum()


def test_priority_rules_and_holdout(db, raw):
    d = db.execute("SELECT * FROM campaign ORDER BY record_id").df()
    expected = []
    for previous, job in zip(raw.poutcome, raw.job):
        if previous == "success":
            expected.append(1)
        elif job in ("student", "retired"):
            expected.append(2)
        elif previous == "failure":
            expected.append(3)
        else:
            expected.append(4)
    assert d.priority_tier.tolist() == expected
    assert d.period.is_monotonic_increasing
    dev = table("kpi_tier_segments")
    dev = dev[dev.split == "2008-2009 development"].sort_values("priority_tier")
    assert dev.subscriptions_per_100_contacts.is_monotonic_decreasing
    hold = table("kpi_tier_cumulative").query("split == '2010 holdout'")
    assert hold.iloc[-1].records == (d.year == 2010).sum()


def test_cleaning_and_scenarios(db, raw):
    o = table("kpi_overall").iloc[0]
    assert table("dq_checks").set_index("check_name").loc["exact_repeated_rows", "result_value"] == raw.duplicated().sum()
    assert abs(o.corrected_avg_previous_days - raw.loc[raw.pdays != 999, "pdays"].mean()) < 0.01
    d = db.execute("SELECT count(*) FROM campaign WHERE pdays_raw=999 AND days_since_previous_contact IS NOT NULL").fetchone()[0]
    assert d == 0
    caps = table("kpi_contact_cap_scenarios").query("scope == 'All years'")
    for r in caps.itertuples():
        assert r.contacts_above_cap == (raw.campaign - r.proposed_cap).clip(lower=0).sum()


def test_queue_and_bi_relationships():
    q = table("proposed_contact_queue")
    assert q.priority_tier.is_monotonic_increasing
    assert not {"subscribed", "duration_seconds", "contacts", "contact", "y"} & set(q.columns)
    fact = pd.read_csv(ROOT / "outputs/bi/bi_fact_campaign.csv")
    for dim, key in [("bi_dim_period", "period"), ("bi_dim_priority", "priority_tier")]:
        d = pd.read_csv(ROOT / "outputs/bi" / f"{dim}.csv")
        assert d[key].is_unique
        merged = fact.merge(d, on=key, how="left", validate="many_to_one", indicator=True)
        assert len(merged) == len(fact) == 41188
        assert (merged["_merge"] == "both").all()


def test_critical_quality_failure_stops_pipeline(raw, tmp_path):
    bad = raw.head(20).copy()
    bad.loc[0, "y"] = "invalid"
    path = tmp_path / "bad.csv"
    bad.to_csv(path, sep=";", index=False)
    with pytest.raises(ValueError, match="Critical data-quality failure"):
        run_pipeline.build(path, tmp_path / "bad.duckdb")
    with pytest.raises(ValueError, match="Checksum mismatch"):
        verify(path.read_bytes())


def test_readme_generated_tables_and_claims(raw):
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    o = table("kpi_overall").iloc[0]
    assert f"**{int(o.subscriptions):,}** of **{int(o.records):,}** records subscribed (**{o.subscription_rate_pct:.2f}%**)" in readme

    def check_row(values):
        row = "| " + " | ".join(str(v) for v in values) + " |"
        assert row in readme, row

    for r in table("kpi_by_year").itertuples():
        check_row([r.year, f"{r.records:,}", f"{r.subscriptions:,}", f"{r.contacts:,}",
                   f"{r.subscription_rate_pct:.2f}%", f"{r.contacts_per_subscription:.2f}"])
    for r in table("kpi_contact_cap_scenarios").query("scope == 'All years'").itertuples():
        check_row([r.proposed_cap, f"{r.records_above_cap:,}", f"{r.contacts_above_cap:,}",
                   f"{r.contacts_above_cap_pct:.2f}%", f"{r.subscriptions_on_records_above_cap:,}",
                   f"{r.subscription_rate_above_cap_pct:.2f}%"])
    for r in table("kpi_tier_cumulative").query("split == '2010 holdout'").itertuples():
        check_row([r.selection, f"{r.records:,}", f"{r.subscriptions:,}", f"{r.record_share_pct:.2f}%",
                   f"{r.subscription_capture_pct:.2f}%", f"{r.subscription_rate_pct:.2f}%", f"{r.response_lift:.2f}"])
    for r in table("dq_checks").itertuples():
        check_row([r.check_name.replace("_", " "), r.severity, f"{r.result_value:,}", r.treatment])


def test_local_links_and_attribution():
    files = [ROOT / "README.md", *sorted((ROOT / "docs").glob("*.md")), ROOT / "data/reference/ATTRIBUTION.md"]
    for path in files:
        content = path.read_text(encoding="utf-8")
        for target in re.findall(r"\]\(([^)]+)\)", content):
            if target.startswith(("https://", "http://", "#")):
                continue
            assert (path.parent / target.split("#")[0]).exists(), f"{path}: broken link {target}"
    manifest = json.loads((ROOT / "data/reference/source_manifest.json").read_text())
    assert "CC BY 4.0" in manifest["license"]
    assert manifest["synthetic_data"] is False


def test_bpmn_connections():
    tree = ET.parse(ROOT / "docs/to_be_campaign.bpmn")
    ns = {"b": "http://www.omg.org/spec/BPMN/20100524/MODEL"}
    process = tree.getroot().find("b:process", ns)
    ids = {e.attrib["id"] for e in process if "id" in e.attrib}
    flows = process.findall("b:sequenceFlow", ns)
    assert flows
    for f in flows:
        assert f.attrib["sourceRef"] in ids and f.attrib["targetRef"] in ids
