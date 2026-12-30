# Bank Deposit Campaign Targeting and Contact Strategy

Business analyst case study on telephone campaigns for bank term deposits: who to call first, how much effort goes into repeated contacts, and how to test a revised contact policy safely. The project turns historical campaign records into a transparent contact queue, KPI definitions, a BRD with user stories and UAT, a BPMN-style process map, a Power Automate workflow specification, and a Power BI dashboard design.

**Author:** Himanshu Raghav ([GitHub: HimanshuRag](https://github.com/HimanshuRag)) · Business Analyst & Operations

## Data source and scope

- **Dataset:** Moro, S., Rita, P., & Cortez, P. (2014). *Bank Marketing* [Dataset]. UCI Machine Learning Repository. [Dataset page](https://archive.ics.uci.edu/dataset/222/bank+marketing) · [DOI 10.24432/C5K306](https://doi.org/10.24432/C5K306).
- **File:** `bank-additional-full.csv`, **41,188** records from a Portuguese bank, ordered from May 2008 to November 2010 across **26** observed months. The smaller random sample in the archive is not used.
- **Licence:** [Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/). Changes made: reconstructed year and month, recoded the `pdays` sentinel, flagged exact repeated rows, derived priority tiers, and aggregated records. See [data attribution](data/reference/ATTRIBUTION.md).
- **Real data, nothing synthetic.** All historical figures come from the published file. Priority rules, contact caps, service levels and pilot targets are proposed for this case study; they are not the bank's actual policies.
- **Download:** raw data is excluded from Git. `python scripts/download_data.py` downloads it and verifies its SHA-256 checksum, columns and row count against [the source manifest](data/reference/source_manifest.json).
- The UCI catalogue also lists an older version with a different row count. This project uses only the extended `bank-additional-full.csv` file.

## Business problem

A campaign team has limited calling capacity. It needs to decide which clients to contact first and when to stop following up with clients who have not subscribed. Historical response rates alone can mislead: response changed sharply over time, and some fields, such as the duration of the final call, are only known after the campaign outcome.

## Key findings

- **Overall response was low, and most calling effort went to records that did not subscribe.** **4,640** of **41,188** records subscribed (**11.27%**). The bank recorded **105,754** contacts, or **22.79** contacts per subscription. Records that did not subscribe account for **96,234** contacts (**91.00%**).
- **Campaign timing changed the baseline substantially.** The subscription rate rose from **4.84%** in 2008 to **19.48%** in 2009 and **52.14%** in 2010. Contacts per subscription fell from **57.89** to **3.65**.
- **Previous campaign success marks the highest-responding group.** Clients with a previous success subscribed at **65.11%**, compared with **8.83%** for clients with no previous campaign. This group is **3.33%** of records and **19.27%** of subscriptions.
- **Pooling periods hides important context.** Clients whose previous campaign failed had a higher overall rate than clients with no previous campaign (**14.23%** versus **8.83%**). Compared with the rates of the months in which they were contacted, however, they produced **605** subscriptions against **861.2** expected, a ratio of **0.70**.
- **The top tier remained distinct in the 2010 holdout.** Tier 1 covered **648** of **2,058** records (**31.49%**) and captured **499** of **1,073** subscriptions (**46.51%**). Its subscription rate was **77.01%**, against **52.14%** for all 2010 records. Lower tiers were less stable: in 2010, tier 4 subscribed at **44.56%**, higher than tier 2 (**40.37%**) and tier 3 (**35.17%**).
- **Repeated contacts consumed a large share of capacity.** **7,635** records had more than three contacts. The contacts beyond the third total **28,044** (**26.52%** of all contacts). Those records still include **555** subscriptions, so a hard cap needs a controlled test.

## Campaign performance over time

| Year | Records | Subscriptions | Contacts | Subscription rate | Contacts per subscription |
|---|---:|---:|---:|---:|---:|
| 2008 | 27,690 | 1,339 | 77,513 | 4.84% | 57.89 |
| 2009 | 11,440 | 2,228 | 24,320 | 19.48% | 10.92 |
| 2010 | 2,058 | 1,073 | 3,921 | 52.14% | 3.65 |

2008 starts in May and 2010 ends in November. Some intervening months have no records. Source: [kpi_by_year.csv](outputs/tables/kpi_by_year.csv), [kpi_by_month.csv](outputs/tables/kpi_by_month.csv).

![Monthly campaign volume and subscription rate](outputs/charts/01_monthly_campaigns.svg)

## Previous outcome and contact channel

Expected subscriptions assign to every record the overall subscription rate of its own month, then sum those rates.

| Group | Records | Subscription rate | Observed subscriptions | Expected from month mix | Observed / expected |
|---|---:|---:|---:|---:|---:|
| Contact channel: cellular | 26,144 | 14.74% | 3,853 | 3,677.9 | 1.05 |
| Contact channel: telephone | 15,044 | 5.23% | 787 | 962.1 | 0.82 |
| Previous outcome: success | 1,373 | 65.11% | 894 | 555.1 | 1.61 |
| Previous outcome: nonexistent | 35,563 | 8.83% | 3,141 | 3,223.7 | 0.97 |
| Previous outcome: failure | 4,252 | 14.23% | 605 | 861.2 | 0.70 |

Cellular contacts had an overall subscription rate of **14.74%**, versus **5.23%** for landline telephone contacts. The gap narrows considerably after accounting for timing: cellular produced **1.05** times the monthly expectation. The channel field describes the final contact, and clients were not randomly assigned to channels. See [channel results by year](outputs/tables/kpi_by_year_channel.csv).

![Subscription rates compared with monthly expectations](outputs/charts/02_history_and_channel.svg)

## Prioritisation rule and chronological evaluation

The four tiers are mutually exclusive and applied in the order shown. Their order follows subscriptions per 100 contacts in **2008–2009**, which contains **39,130** development records. The same order is then evaluated on **2010**. The rule uses only previous campaign outcome and job. It does not use the current outcome, final-call duration, final contact count or final channel.

| Tier | Rule | 2008–2009 records | 2008–2009 rate | 2008–2009 subscriptions per 100 contacts | 2010 records | 2010 rate |
|---:|---|---:|---:|---:|---:|---:|
| 1 | Previous campaign ended in success | 725 | 54.48% | 30.57 | 648 | 77.01% |
| 2 | Otherwise, student or retired | 1,997 | 18.93% | 7.61 | 322 | 40.37% |
| 3 | Otherwise, previous campaign failed | 3,424 | 10.11% | 5.00 | 435 | 35.17% |
| 4 | Otherwise, remaining clients | 32,984 | 7.42% | 2.76 | 653 | 44.56% |

| 2010 selection | Records | Subscriptions | Share of records | Share of subscriptions | Subscription rate | Response lift |
|---|---:|---:|---:|---:|---:|---:|
| Tier 1 | 648 | 499 | 31.49% | 46.51% | 77.01% | 1.48 |
| Tiers 1-2 | 970 | 629 | 47.13% | 58.62% | 64.85% | 1.24 |
| Tiers 1-3 | 1,405 | 782 | 68.27% | 72.88% | 55.66% | 1.07 |
| Tiers 1-4 | 2,058 | 1,073 | 100.00% | 100.00% | 52.14% | 1.00 |

**Response lift** is the selected group's subscription rate divided by the rate for all records in the same split. It measures relative response, **not incremental uplift** caused by contacting someone. The dataset has no untreated control group.

- In 2010, tier 1 had a rate of **77.01%** (95% Wilson interval **73.61%–80.08%**). All other 2010 tiers combined had **574** subscriptions from **1,410** records (**40.71%**). The difference is **36.30** percentage points (95% interval **32.17–40.43**).
- Tier 1 outperformed the remaining clients in **9 of 9** observed months in 2010.
- Broadening the priority group to tiers 1–2 in 2010 covers **47.13%** of records and **58.62%** of subscriptions. Tier 1 alone is the more reliable starting point.
- Because 2010 still produced many subscriptions outside tier 1 (**574**), the rule should order the calling queue rather than permanently exclude other clients.

![Targeting performance in development and holdout periods](outputs/charts/04_targeting_holdout.svg)

The pipeline also writes [a demonstration queue](outputs/tables/proposed_contact_queue.csv) for the final observed month, November 2010. It orders that month's records to show how the routing would work; it is historical data replayed as a queue.

## Contact frequency and proposed limits

Records with one contact subscribed at **13.04%**, while records with eleven or more subscribed at **3.11%**. The total number of contacts is known only at the end of the campaign; harder-to-reach clients may simply receive more attempts.

| Proposed cap | Records above cap | Contacts above cap | Share of all contacts | Subscriptions among records above cap | Subscription rate above cap |
|---|---:|---:|---:|---:|---:|
| 1 | 23,546 | 64,566 | 61.05% | 2,340 | 9.94% |
| 2 | 12,976 | 41,020 | 38.79% | 1,129 | 8.70% |
| 3 | 7,635 | 28,044 | 26.52% | 555 | 7.27% |
| 4 | 4,984 | 20,409 | 19.30% | 306 | 6.14% |
| 5 | 3,385 | 15,425 | 14.59% | 186 | 5.49% |

These are retrospective workload counts. The source does not contain individual call histories, so contacts above a cap are **not** proven savings, and subscriptions on affected records are only an exposure measure. In the 2010 holdout, a three-contact threshold would have affected **213** records and **441** contacts (**11.25%**); **90** of those records subscribed. Full output: [kpi_contact_cap_scenarios.csv](outputs/tables/kpi_contact_cap_scenarios.csv).

![Contact workload and subscriptions](outputs/charts/03_contact_workload.svg)

## Why call duration is excluded from targeting

Final calls lasting 0–60 seconds had a subscription rate of **0.02%**; calls over 600 seconds had **48.61%**. UCI warns that duration is unknown before the call and that the outcome is known after it ends. Duration is retained only for post-call analysis.

![Subscription rate by final-call duration](outputs/charts/05_duration_leakage.svg)

## Recommendations

1. **Call previous successful subscribers first.** Route tier 1 to the start of each campaign wave, subject to client consent. Use the remaining tiers to fill available capacity, without permanently suppressing clients solely because of job or previous failure.
2. **Recalibrate the lower tiers regularly.** Review subscription rates by tier every month. The reversal between tiers 2–4 in 2010 shows that a ranking learned from earlier campaigns can drift.
3. **Pilot a supervisor review after three contacts.** One randomised arm keeps the current process; the other requires supervisor approval for additional contacts. Measure subscriptions per eligible client, contacts per eligible client, complaints and opt-outs.
4. **Test channels experimentally.** Randomise cellular and landline contact only among clients who have consented and have both numbers, after removing existing opt-outs. Use 2009 as an illustrative planning baseline: **19.48%**. Detecting a 5 percentage-point increase requires about **1,076** clients per arm (**2,152** total); detecting 3 percentage points requires **2,891** per arm (**5,782** total), with two-sided 5% significance and 80% power. Recalculate with current rates before launching.
5. **Report monthly-adjusted KPIs.** Compare each segment with its own period's baseline so changes in campaign timing are not mistaken for segment performance.
6. **Review fairness before deployment.** The secondary tier uses occupation. Compliance should review whether that criterion is acceptable, and the dashboard should monitor outcomes across groups.

## Data-quality audit

| Check | Severity | Result | Treatment |
|---|---|---:|---|
| source rows | info | 41,188 | Published records; the source has no customer identifier. |
| staged rows | info | 41,188 | Must equal source rows. |
| duplicate record id | critical | 0 | Source row number must be unique. |
| invalid or missing required values | critical | 0 | Pipeline stops if any required value is invalid. |
| outside documented period | critical | 0 | Reconstructed period must be within the documented range. |
| exact repeated rows | warning | 12 | Retained because identical rows may be different clients; see deduplicated sensitivity. |
| unknown job | warning | 330 | Retained as unknown; not imputed. |
| unknown marital | warning | 80 | Retained as unknown; not imputed. |
| unknown education | warning | 1,731 | Retained as unknown; not imputed. |
| unknown credit default | warning | 8,597 | Retained as unknown; not imputed. |
| unknown housing | warning | 990 | Retained as unknown; not imputed. |
| unknown loan | warning | 990 | Retained as unknown; not imputed. |
| rows with any unknown client field | warning | 10,700 | Rows with at least one unknown client field. |
| previous contact days sentinel | warning | 39,673 | 999 sentinel converted to NULL for elapsed days. |
| previous history without day count | warning | 4,110 | History is identified from previous contacts, not only from pdays. |
| inconsistent previous history | critical | 0 | Checks consistency of previous outcome, contacts and days. |
| zero duration calls | warning | 4 | Retained; duration is used only for post-call reporting. |

- Averaging the raw `pdays` field, including its 999 sentinel, gives **962.48** days. Excluding the sentinel gives **6.01** days for the **1,515** records with a recorded day count.
- Removing the **12** repeated exact rows leaves **41,176** records and **4,639** subscriptions, still **11.27%**. All published rows are retained in the main analysis.

## Business analysis and dashboard documents

| Document | Contents |
|---|---|
| [KPI definitions](docs/kpi_definitions.md) | Formulas, grain, owners and interpretation |
| [BRD, user stories and UAT](docs/brd_user_stories_uat.md) | Business requirements, acceptance criteria, test cases and traceability |
| [Process map and automation](docs/process_map_automation.md) | As-is and to-be process flows and Power Automate specification |
| [Power BI and Tableau dashboard specification](docs/dashboard_spec.md) | Star schema, DAX measures, pages and filters |

## How to reproduce

Run from the repository root with Python 3.10 or later:

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python scripts/download_data.py
python scripts/run_pipeline.py
python -m pytest tests -v
```

The pipeline creates `outputs/bank_campaign.duckdb`. To inspect a result:

```bash
python -c "import duckdb; c=duckdb.connect('outputs/bank_campaign.duckdb', read_only=True); print(c.sql('SELECT * FROM kpi_by_year'))"
```

SQL files in `sql/` run in numeric order through the pipeline, which loads the raw input table first.

## Repository structure

```text
data/reference/     Source manifest and licence attribution
scripts/            Download and analysis pipeline
sql/                Staging, data-quality checks, KPIs and targeting evaluation
docs/               KPI definitions, requirements, process map and dashboard specification
outputs/tables/     Generated analysis tables
outputs/charts/     SVG charts
outputs/bi/         Star-schema extracts for Power BI or Tableau
tests/              Data, pipeline and documentation checks
```

## Limitations

- The data is historical and comes from one Portuguese bank. Current campaigns may behave very differently.
- There is no customer identifier. Counts refer to campaign records, not necessarily unique customers, and confidence intervals do not account for possible repeated clients.
- The source provides only the month of the last contact. Years are reconstructed from the order documented by UCI.
- There are no costs, deposit values, consent records or untreated controls. The analysis therefore estimates neither profit nor causal uplift.
- Every included client was contacted at least once; the results do not describe people the bank never contacted.

## References

S. Moro, P. Cortez and P. Rita (2014). *A Data-Driven Approach to Predict the Success of Bank Telemarketing.* Decision Support Systems. [doi:10.1016/j.dss.2014.03.001](https://doi.org/10.1016/j.dss.2014.03.001).
