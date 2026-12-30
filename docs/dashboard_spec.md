# Power BI and Tableau dashboard specification

This is a dashboard design with generated extracts and static charts. A packaged Power BI or Tableau workbook is not included.

## Data model

| Table | Key | Contents |
|---|---|---|
| [bi_fact_campaign](../outputs/bi/bi_fact_campaign.csv) | record_id | One row per campaign record; period, priority tier, channel, previous outcome, job, contacts, final-call duration and subscription flag |
| [bi_dim_period](../outputs/bi/bi_dim_period.csv) | period | Reconstructed year and month, period start and evaluation split |
| [bi_dim_priority](../outputs/bi/bi_dim_priority.csv) | priority_tier | Tier name and routing rule |

Create single-direction, one-to-many relationships from bi_dim_period[period] to bi_fact_campaign[period] and from bi_dim_priority[priority_tier] to bi_fact_campaign[priority_tier].

## Power BI DAX measures

```DAX
Campaign Records = COUNTROWS(bi_fact_campaign)
Subscriptions = SUM(bi_fact_campaign[subscribed])
Contacts = SUM(bi_fact_campaign[contacts])
Subscription Rate = DIVIDE([Subscriptions], [Campaign Records])
Contacts per Subscription = DIVIDE([Contacts], [Subscriptions])
Subscriptions per 100 Contacts = DIVIDE(100 * [Subscriptions], [Contacts])
Contacts above Three =
SUMX(bi_fact_campaign, MAX(bi_fact_campaign[contacts] - 3, 0))
Contacts above Three Share = DIVIDE([Contacts above Three], [Contacts])
First Tier Share = DIVIDE(
    CALCULATE([Campaign Records], bi_fact_campaign[priority_tier] = 1),
    CALCULATE([Campaign Records], REMOVEFILTERS(bi_dim_priority), REMOVEFILTERS(bi_fact_campaign[priority_tier]))
)
```

Format rates as percentages. Do not average precomputed percentage columns across groups.

## Tableau calculated fields

```text
Subscription Rate: SUM([subscribed]) / COUNT([record_id])
Contacts per Subscription: SUM([contacts]) / SUM([subscribed])
Subscriptions per 100 Contacts: 100 * SUM([subscribed]) / SUM([contacts])
Contacts above Three (row level): MAX([contacts] - 3, 0)
```

## Pages

| Page | Visuals | Filters | Decision supported |
|---|---|---|---|
| 1. Campaign overview | Cards for records, subscriptions, subscription rate and contacts per subscription; monthly bars for records with a subscription-rate line | Year, month, channel, previous outcome | Is campaign performance changing because of response or volume? |
| 2. Targeting | Tier matrix with counts, rates and capture; development versus 2010 comparison | Year, job, previous outcome | Which tier should be called first, and has the ranking drifted? |
| 3. Contact strategy | Contact-band stacked or clustered columns; channel comparison within each year; contacts above three | Year, tier, channel | Where should the contact-limit pilot focus? |
| 4. Data quality | Data-quality checks imported from outputs/tables/dq_checks.csv | Severity | Is the monthly load safe to publish? |

The data-quality table is a separate, disconnected table for page 4. Holdout and monthly-adjusted analysis outputs can be added as supplementary tables; do not join aggregate tables directly to the fact table.

## Reporting notes

Show a footer with the UCI Bank Marketing attribution and CC BY 4.0 licence. Label final-call duration as post-call information. Restrict access to authorised marketing and operations users. Sort periods chronologically.
