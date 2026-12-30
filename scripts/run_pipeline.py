#!/usr/bin/env python3
"""Run the SQL analysis and build tables, charts and Power BI extracts."""
from __future__ import annotations

import json
import math
from pathlib import Path

import duckdb
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

from download_data import RAW, ROOT, verify

DB = ROOT / "outputs" / "bank_campaign.duckdb"
TABLES = ROOT / "outputs" / "tables"
CHARTS = ROOT / "outputs" / "charts"
BI = ROOT / "outputs" / "bi"
SQL = ROOT / "sql"

NAVY = "#1f4e79"
TEAL = "#2a9d8f"
RED = "#c0392b"
GOLD = "#d4a017"
HOLDOUT = "2010 holdout"
DEVELOPMENT = "2008-2009 development"

plt.rcParams.update({"svg.hashsalt": "bank-deposit-campaign-targeting", "font.size": 10})


def wilson(successes: int, n: int, z: float = 1.959963984540054) -> tuple[float, float]:
    """Two-sided Wilson score interval for a proportion."""
    p = successes / n
    denominator = 1 + z * z / n
    centre = (p + z * z / (2 * n)) / denominator
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denominator
    return centre - half, centre + half


def difference_test(a_yes: int, a_n: int, b_yes: int, b_n: int) -> dict:
    a, b = a_yes / a_n, b_yes / b_n
    se = math.sqrt(a * (1 - a) / a_n + b * (1 - b) / b_n)
    pooled = (a_yes + b_yes) / (a_n + b_n)
    pooled_se = math.sqrt(pooled * (1 - pooled) * (1 / a_n + 1 / b_n))
    z = (a - b) / pooled_se
    return {
        "difference_pp": round(100 * (a - b), 2),
        "ci_low_pp": round(100 * (a - b - 1.959963984540054 * se), 2),
        "ci_high_pp": round(100 * (a - b + 1.959963984540054 * se), 2),
        "p_value": math.erfc(abs(z) / math.sqrt(2)),
    }


def sample_size(p1: float, p2: float) -> int:
    """Equal-allocation two-sided test, alpha 5%, power 80%."""
    za, zb = 1.959963984540054, 0.8416212335729143
    pooled = (p1 + p2) / 2
    numerator = za * math.sqrt(2 * pooled * (1 - pooled)) + zb * math.sqrt(p1 * (1 - p1) + p2 * (1 - p2))
    return math.ceil(numerator ** 2 / (p1 - p2) ** 2)


def save(fig, name: str) -> None:
    fig.tight_layout()
    fig.savefig(CHARTS / name, metadata={"Date": None})
    plt.close(fig)


def style(ax, horizontal: bool = False) -> None:
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.grid(axis="x" if horizontal else "y", color="#e6e6e6", linewidth=0.8)
    ax.set_axisbelow(True)


def charts(f: dict[str, pd.DataFrame]) -> None:
    m = f["kpi_by_month"]
    fig, ax = plt.subplots(figsize=(11, 4.8))
    x = list(range(len(m)))
    ax.bar(x, m["records"], color="#d6e2f0", label="Campaign records")
    ax.set_xticks(x)
    ax.set_xticklabels(m["period"], rotation=60, ha="right", fontsize=8)
    ax.set_ylabel("Campaign records")
    other = ax.twinx()
    other.plot(x, m["subscription_rate_pct"], color=RED, marker="o", markersize=3, label="Subscription rate")
    other.set_ylabel("Subscription rate (%)")
    other.set_ylim(0, 100)
    other.spines["top"].set_visible(False)
    ax.set_title("Campaign volume and subscription rate by observed month", pad=32)
    style(ax)
    h1, l1 = ax.get_legend_handles_labels()
    h2, l2 = other.get_legend_handles_labels()
    ax.legend(h1 + h2, l1 + l2, loc="lower center", bbox_to_anchor=(0.5, 1.0), ncol=2, frameon=False)
    save(fig, "01_monthly_campaigns.svg")

    a = f["kpi_month_adjusted"].copy()
    fig, axes = plt.subplots(1, 2, figsize=(11, 4.2))
    groups = [
        (f["kpi_by_previous_outcome"].rename(columns={"previous_outcome": "category"}), "Previous outcome"),
        (f["kpi_by_channel"].rename(columns={"contact": "category"}), "Contact channel"),
    ]
    for ax, (g, dimension) in zip(axes, groups):
        adj = a[a.dimension == dimension].set_index("category").loc[g["category"]]
        positions = list(range(len(g)))
        ax.bar([p - 0.18 for p in positions], g["subscription_rate_pct"], width=0.36, color=NAVY, label="Observed rate")
        ax.bar([p + 0.18 for p in positions], 100 * adj["expected_subscriptions"] / adj["records"],
               width=0.36, color="#b8c4ce", label="Expected from month mix")
        ax.set_xticks(positions)
        ax.set_xticklabels(g["category"])
        ax.set_title(dimension)
        ax.set_ylabel("Subscription rate (%)")
        ax.set_ylim(0, 75)
        ax.legend(frameon=False)
        style(ax)
    save(fig, "02_history_and_channel.svg")

    c = f["kpi_by_contact_band"]
    fig, ax = plt.subplots(figsize=(9, 4.6))
    x = list(range(len(c)))
    ax.bar([p - 0.18 for p in x], c["contact_share_pct"], width=0.36, color=NAVY, label="Share of contacts")
    ax.bar([p + 0.18 for p in x], c["subscription_share_pct"], width=0.36, color=TEAL, label="Share of subscriptions")
    ax.set_xticks(x)
    ax.set_xticklabels(c["contact_band"].astype(str))
    ax.set_xlabel("Total contacts during the campaign")
    ax.set_ylabel("Share of total (%)")
    ax.set_title("Contact workload and subscriptions by final contact count")
    ax.legend(frameon=False)
    style(ax)
    save(fig, "03_contact_workload.svg")

    t = f["kpi_tier_cumulative"]
    fig, axes = plt.subplots(1, 2, figsize=(11, 4.6), sharey=True)
    for ax, split in zip(axes, [DEVELOPMENT, HOLDOUT]):
        g = t[t.split == split].sort_values("through_tier")
        xs = [0.0] + g["record_share_pct"].tolist()
        ys = [0.0] + g["subscription_capture_pct"].tolist()
        ax.plot([0, 100], [0, 100], linestyle="--", color="#7f8c8d", label="Random selection (expected)")
        ax.plot(xs, ys, marker="o", color=TEAL, label="Priority rule")
        for _, row in g.iloc[:3].iterrows():
            ax.annotate(f"Tier {int(row.through_tier)}", (row.record_share_pct, row.subscription_capture_pct),
                        xytext=(5, -14), textcoords="offset points", fontsize=8)
        ax.set_xlim(0, 102)
        ax.set_ylim(0, 105)
        ax.set_xlabel("Campaign records selected (%)")
        ax.set_title(split)
        ax.legend(frameon=False, loc="lower right")
        style(ax)
    axes[0].set_ylabel("Subscriptions captured (%)")
    save(fig, "04_targeting_holdout.svg")

    d = f["kpi_by_duration"]
    fig, ax = plt.subplots(figsize=(9, 4.4))
    ax.bar(d["duration_band"], d["subscription_rate_pct"], color=[GOLD] * len(d))
    for i, v in enumerate(d["subscription_rate_pct"]):
        ax.text(i, v + 1, f"{v:.2f}%", ha="center")
    ax.set_ylim(0, max(d["subscription_rate_pct"]) + 10)
    ax.set_xlabel("Duration of the final call")
    ax.set_ylabel("Subscription rate (%)")
    ax.set_title("Final-call duration: known only after the call, excluded from targeting")
    style(ax)
    save(fig, "05_duration_leakage.svg")


def build(raw: Path = RAW, db: Path = DB) -> duckdb.DuckDBPyConnection:
    data = pd.read_csv(raw, sep=";", dtype=str, keep_default_na=False)
    data.insert(0, "source_row", range(1, len(data) + 1))
    if db.exists():
        db.unlink()
    con = duckdb.connect(str(db))
    try:
        con.register("input_data", data)
        con.execute("CREATE TABLE raw_campaign AS SELECT * FROM input_data")
        con.unregister("input_data")
        con.execute((SQL / "01_staging_dq.sql").read_text(encoding="utf-8"))
        dq = con.execute("SELECT * FROM dq_checks ORDER BY check_order").df()
        failed = dq[(dq.severity == "critical") & (dq.result_value != 0)]
        counts = dict(zip(dq.check_name, dq.result_value))
        if not failed.empty or counts["source_rows"] != counts["staged_rows"]:
            raise ValueError("Critical data-quality failure: " + failed.to_json(orient="records"))
        for name in ("02_campaign_kpis.sql", "03_targeting_evaluation.sql"):
            con.execute((SQL / name).read_text(encoding="utf-8"))
    except Exception:
        con.close()
        raise
    return con


def main() -> None:
    if not RAW.exists():
        raise SystemExit("Missing raw data. Run python scripts/download_data.py first.")
    verify(RAW.read_bytes())
    for p in (TABLES, CHARTS, BI):
        p.mkdir(parents=True, exist_ok=True)
    con = build()
    tables = [
        "dq_checks", "kpi_overall", "kpi_duplicate_sensitivity", "kpi_by_year", "kpi_by_month",
        "kpi_by_previous_outcome", "kpi_by_channel", "kpi_by_job", "kpi_by_contact_band",
        "kpi_by_duration", "kpi_by_year_channel", "kpi_month_adjusted", "kpi_tier_segments",
        "kpi_tier_cumulative", "kpi_priority_comparison", "kpi_holdout_monthly",
        "kpi_contact_cap_scenarios", "proposed_contact_queue", "kpi_tier_by_year",
    ]
    f = {name: con.execute(f"SELECT * FROM {name}").df() for name in tables}

    # Independent Pandas reconciliation of SQL totals.
    data = pd.read_csv(RAW, sep=";")
    overall = f["kpi_overall"].iloc[0]
    assert int(overall.records) == len(data)
    assert int(overall.subscriptions) == int((data.y == "yes").sum())
    assert int(overall.contacts) == int(data.campaign.sum())

    confidence = f["kpi_priority_comparison"].copy()
    intervals = [wilson(int(r.subscriptions), int(r.records)) for r in confidence.itertuples()]
    confidence["ci_low_pct"] = [round(100 * lo, 2) for lo, _ in intervals]
    confidence["ci_high_pct"] = [round(100 * hi, 2) for _, hi in intervals]
    f["kpi_priority_confidence"] = confidence

    # Tier 1 is the only tier whose lead is consistent across the later years.
    first = con.execute("""
        SELECT CASE WHEN priority_tier = 1 THEN 'Tier 1' ELSE 'Tiers 2-4' END AS queue,
               COUNT(*) AS records, SUM(subscribed) AS subscriptions, SUM(contacts) AS contacts
        FROM campaign WHERE year = 2010 GROUP BY 1 ORDER BY 1
    """).df()
    first["subscription_rate_pct"] = (100 * first.subscriptions / first.records).round(2)
    first_ci = [wilson(int(r.subscriptions), int(r.records)) for r in first.itertuples()]
    first["ci_low_pct"] = [round(100 * lo, 2) for lo, _ in first_ci]
    first["ci_high_pct"] = [round(100 * hi, 2) for _, hi in first_ci]
    f["kpi_holdout_first_tier"] = first
    a, b = first.iloc[0], first.iloc[1]
    first_difference = difference_test(int(a.subscriptions), int(a.records), int(b.subscriptions), int(b.records))
    first_months = con.execute("""
        SELECT period,
               1.0 * AVG(subscribed) FILTER (WHERE priority_tier = 1) AS first_rate,
               1.0 * AVG(subscribed) FILTER (WHERE priority_tier <> 1) AS other_rate
        FROM campaign WHERE year = 2010 GROUP BY period ORDER BY period
    """).df()

    h = confidence[confidence.split == HOLDOUT].set_index("queue")
    pr, st = h.loc["Priority (tiers 1-2)"], h.loc["Standard (tiers 3-4)"]
    difference = difference_test(int(pr.subscriptions), int(pr.records), int(st.subscriptions), int(st.records))
    monthly = f["kpi_holdout_monthly"]
    better = int((monthly.difference_pp > 0).sum())

    # Illustrative pilot sizing for a channel test. The baseline is the 2009 rate;
    # the detectable differences are planning assumptions.
    dev = con.execute("SELECT 1.0 * AVG(subscribed) FROM campaign WHERE year = 2009").fetchone()[0]
    baseline = round(float(dev), 4)
    pilot_rows = []
    for delta in (0.03, 0.05):
        target = baseline + delta
        n = sample_size(baseline, target)
        pilot_rows.append({
            "baseline_source": "2009 subscription rate",
            "baseline_rate_pct": round(100 * baseline, 2),
            "assumed_target_rate_pct": round(100 * target, 2),
            "minimum_detectable_difference_pp": round(100 * delta, 2),
            "clients_per_arm": n,
            "clients_total": 2 * n,
        })
    f["pilot_sample_size"] = pd.DataFrame(pilot_rows)

    # Preserve whole-number counts in exported CSV files and JSON.
    numeric_rates = ("pct", "rate", "per_", "avg", "lift", "expected_subscriptions", "observed_to_expected")
    for frame in f.values():
        for col in frame.columns:
            series = frame[col]
            if series.dtype.kind == "f" and series.notna().all():
                if not any(token in col for token in numeric_rates) and (series % 1 == 0).all():
                    frame[col] = series.astype("int64")

    for name, frame in f.items():
        frame.to_csv(TABLES / f"{name}.csv", index=False, lineterminator="\n")
    for name in ("bi_fact_campaign", "bi_dim_period", "bi_dim_priority"):
        frame = con.execute(f"SELECT * FROM {name}").df()
        frame.to_csv(BI / f"{name}.csv", index=False, lineterminator="\n")
    charts(f)

    summary = {
        "overall": json.loads(f["kpi_overall"].to_json(orient="records"))[0],
        "holdout_priority_vs_standard": difference,
        "holdout_tier1_vs_rest": first_difference,
        "holdout_months_tier1_higher": int((first_months.first_rate > first_months.other_rate).sum()),
        "holdout_months": int(len(monthly)),
        "holdout_months_priority_higher": better,
    }
    (TABLES / "pipeline_summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    con.close()
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
