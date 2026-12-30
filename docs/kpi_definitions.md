# KPI definitions

**Grain:** one published campaign record. The source has no customer identifier, so these are not counts of unique customers.

All historical KPIs are owned by the Campaign Manager for this proposed operating model. Reporting analyses should compare periods rather than use one pooled target across years.

| ID | KPI | Definition | Use and caution |
|---|---|---|---|
| K01 | Campaign records | Count of campaign records | Volume measure; reconciles to the source file. |
| K02 | Subscriptions | Count of records where `y = yes` | Main observed outcome. |
| K03 | Subscription rate | K02 / K01 × 100 | Report with the numerator and denominator. |
| K04 | Contacts | Sum of `campaign` | Includes the last contact for each record in the current campaign; excludes previous campaigns. |
| K05 | Contacts per record | K04 / K01 | Workload indicator. |
| K06 | Contacts per subscription | K04 / K02 | Undefined when there are no subscriptions; SQL returns NULL. |
| K07 | Subscriptions per 100 contacts | K02 / K04 × 100 | Efficiency indicator; not a conversion rate per individual call. |
| K08 | Contact share without subscription | Contacts on non-subscribing records / K04 × 100 | Does not mean all other contacts were necessary. |
| K09 | Observed / expected | Observed subscriptions / sum of each record's month-wide subscription rate | A value above 1 means the group responded more than its month mix predicts. Descriptive only. |
| K10 | Subscription capture | Subscriptions in selected tiers / subscriptions in the evaluation period | Measures concentration of observed responses. |
| K11 | Response lift | Selected group's subscription rate / overall subscription rate in the same period | Not causal or incremental uplift. |
| K12 | Contacts above cap | Sum of max(contacts − proposed cap, 0) | Retrospective scenario; does not show realized savings. |
| K13 | Unknown client-data rate | Records with at least one unknown client field / K01 | Data-quality monitoring. |

## Proposed pilot KPIs

These require data that the historical dataset does not contain.

| KPI | Proposed definition | Owner |
|---|---|---|
| Incremental subscription rate | Treatment subscription rate minus randomized control subscription rate, per assigned eligible client | Marketing Analytics |
| Contacts per assigned client | All campaign contacts / all clients assigned to that arm | Campaign Manager |
| Opt-out and complaint rate | Clients opting out or complaining / clients assigned to that arm | Compliance |
| Unauthorised contact count | Contacts made after an opt-out or beyond three contacts without approval | Contact Centre Supervisor |
| Approval turnaround | Time from exception request to supervisor decision; proposed target is one business day | Contact Centre Supervisor |
| Queue routing accuracy | Correctly routed records / records reviewed in UAT | Business Analyst |

## Priority tiers

Apply tiers in order. Tier 1: previous campaign success. Tier 2: otherwise, student or retired. Tier 3: otherwise, previous campaign failure. Tier 4: remaining clients.

The development period is 2008–2009. The holdout period is 2010. The final dashboard recommendation is to place **only tier 1** in the first-priority queue, because the ordering of lower tiers changed in 2010.

## Sample-size planning

The illustrative channel-test calculation uses equal arms, a two-sided significance level of 5%, and 80% power. Its baseline is the 2009 subscription rate. Differences of 3 and 5 percentage points are planning assumptions. If a contact-cap pilot is a non-inferiority test, its sample size must be calculated separately using an agreed margin.
