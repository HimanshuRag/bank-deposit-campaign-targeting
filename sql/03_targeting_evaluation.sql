-- DuckDB SQL. Transparent prioritisation rule and chronological holdout evaluation.
-- Rule inputs: previous campaign outcome and job only.
CREATE OR REPLACE TABLE bi_dim_priority AS
SELECT * FROM (VALUES
 (1, 'Previous success', 'Previous campaign ended in success'),
 (2, 'Student or retired', 'No previous success; student or retired'),
 (3, 'Previous failure', 'Previous campaign failed; other job'),
 (4, 'Remaining clients', 'No previous campaign; other job')
) AS t(priority_tier, tier_name, tier_rule);

CREATE OR REPLACE TABLE kpi_tier_segments AS
SELECT c.priority_tier, t.tier_name, c.split,
       COUNT(*) AS records, SUM(c.subscribed) AS subscriptions, SUM(c.contacts) AS contacts,
       ROUND(100.0 * SUM(c.subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(100.0 * SUM(c.subscribed) / SUM(c.contacts), 2) AS subscriptions_per_100_contacts
FROM campaign c JOIN bi_dim_priority t USING (priority_tier)
GROUP BY c.priority_tier, t.tier_name, c.split
ORDER BY c.split, c.priority_tier;

CREATE OR REPLACE TABLE kpi_tier_cumulative AS
WITH base AS (
 SELECT split, priority_tier, COUNT(*) AS records, SUM(subscribed) AS subscriptions, SUM(contacts) AS contacts
 FROM campaign GROUP BY split, priority_tier
), cumulative AS (
 SELECT split, priority_tier,
        SUM(records) OVER w AS records,
        SUM(subscriptions) OVER w AS subscriptions,
        SUM(contacts) OVER w AS contacts
 FROM base
 WINDOW w AS (PARTITION BY split ORDER BY priority_tier ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
), totals AS (
 SELECT split, COUNT(*) AS total_records, SUM(subscribed) AS total_subscriptions, SUM(contacts) AS total_contacts
 FROM campaign GROUP BY split
)
SELECT c.split, c.priority_tier AS through_tier,
       CASE WHEN c.priority_tier=1 THEN 'Tier 1' ELSE 'Tiers 1-' || CAST(c.priority_tier AS VARCHAR) END AS selection,
       c.records, c.subscriptions, c.contacts,
       ROUND(100.0*c.records/t.total_records,2) AS record_share_pct,
       ROUND(100.0*c.subscriptions/t.total_subscriptions,2) AS subscription_capture_pct,
       ROUND(100.0*c.contacts/t.total_contacts,2) AS contact_share_pct,
       ROUND(100.0*c.subscriptions/c.records,2) AS subscription_rate_pct,
       ROUND(100.0*t.total_subscriptions/t.total_records,2) AS baseline_rate_pct,
       ROUND((1.0*c.subscriptions/c.records)/(1.0*t.total_subscriptions/t.total_records),2) AS response_lift,
       t.total_subscriptions-c.subscriptions AS subscriptions_outside_selection
FROM cumulative c JOIN totals t USING(split)
ORDER BY c.split, c.priority_tier;

CREATE OR REPLACE TABLE kpi_priority_comparison AS
SELECT split,
       CASE WHEN priority_tier <= 2 THEN 'Priority (tiers 1-2)' ELSE 'Standard (tiers 3-4)' END AS queue,
       COUNT(*) AS records, SUM(subscribed) AS subscriptions, SUM(contacts) AS contacts,
       ROUND(100.0*SUM(subscribed)/COUNT(*),2) AS subscription_rate_pct,
       ROUND(100.0*SUM(subscribed)/SUM(contacts),2) AS subscriptions_per_100_contacts
FROM campaign
GROUP BY 1,2
ORDER BY 1,2;

CREATE OR REPLACE TABLE kpi_holdout_monthly AS
WITH m AS (
 SELECT period,
        COUNT(*) AS records,
        COUNT(*) FILTER (WHERE priority_tier <= 2) AS priority_records,
        COALESCE(SUM(subscribed) FILTER (WHERE priority_tier <= 2),0) AS priority_subscriptions,
        COUNT(*) FILTER (WHERE priority_tier > 2) AS other_records,
        COALESCE(SUM(subscribed) FILTER (WHERE priority_tier > 2),0) AS other_subscriptions
 FROM campaign WHERE year=2010 GROUP BY period
)
SELECT *,
 ROUND(100.0*priority_subscriptions/NULLIF(priority_records,0),2) AS priority_rate_pct,
 ROUND(100.0*other_subscriptions/NULLIF(other_records,0),2) AS other_rate_pct,
 ROUND(100.0*priority_subscriptions/NULLIF(priority_records,0)
       - 100.0*other_subscriptions/NULLIF(other_records,0),2) AS difference_pp
FROM m ORDER BY period;

-- Retrospective workload scenario. No call-level history exists to show which contact led to a subscription.
CREATE OR REPLACE TABLE kpi_contact_cap_scenarios AS
WITH caps AS (SELECT * FROM (VALUES (1),(2),(3),(4),(5)) AS t(proposed_cap)),
scopes AS (
 SELECT 'All years' AS scope, contacts, subscribed FROM campaign
 UNION ALL
 SELECT '2010 holdout', contacts, subscribed FROM campaign WHERE year=2010
)
SELECT s.scope, p.proposed_cap,
       COUNT(*) FILTER (WHERE s.contacts > p.proposed_cap) AS records_above_cap,
       SUM(GREATEST(s.contacts-p.proposed_cap,0)) AS contacts_above_cap,
       ROUND(100.0*SUM(GREATEST(s.contacts-p.proposed_cap,0))/SUM(s.contacts),2) AS contacts_above_cap_pct,
       COALESCE(SUM(s.subscribed) FILTER (WHERE s.contacts > p.proposed_cap),0) AS subscriptions_on_records_above_cap,
       ROUND(100.0*COALESCE(SUM(s.subscribed) FILTER (WHERE s.contacts > p.proposed_cap),0)
             /NULLIF(COUNT(*) FILTER (WHERE s.contacts > p.proposed_cap),0),2) AS subscription_rate_above_cap_pct
FROM scopes s CROSS JOIN caps p
GROUP BY s.scope,p.proposed_cap
ORDER BY s.scope,p.proposed_cap;

-- Proposed contact queue for demonstration, using the final observed month.
-- No current outcome, call duration or current contact count is exported to this queue.
CREATE OR REPLACE TABLE proposed_contact_queue AS
SELECT ROW_NUMBER() OVER (
           ORDER BY c.priority_tier, c.previous_contacts DESC, c.record_id
       ) AS queue_position,
       c.record_id, c.period, c.priority_tier, t.tier_name,
       c.previous_outcome, c.job,
       CASE WHEN c.priority_tier = 1 THEN 'First priority' WHEN c.priority_tier = 2 THEN 'Secondary priority' ELSE 'Standard' END AS queue
FROM campaign c JOIN bi_dim_priority t USING(priority_tier)
WHERE c.period=(SELECT MAX(period) FROM campaign)
ORDER BY queue_position;

CREATE OR REPLACE TABLE bi_fact_campaign AS
SELECT record_id, period, priority_tier, contact, previous_outcome, job,
       contact_band, contacts, duration_seconds, subscribed
FROM campaign ORDER BY record_id;

CREATE OR REPLACE TABLE bi_dim_period AS
SELECT period, MIN(year) AS year, MIN(month) AS month,
       CAST(period || '-01' AS DATE) AS period_start,
       MIN(split) AS split
FROM campaign GROUP BY period ORDER BY period;

-- Year-by-year drift check for each tier.
CREATE OR REPLACE TABLE kpi_tier_by_year AS
SELECT c.year, c.priority_tier, t.tier_name,
       COUNT(*) AS records, SUM(c.subscribed) AS subscriptions, SUM(c.contacts) AS contacts,
       ROUND(100.0*SUM(c.subscribed)/COUNT(*),2) AS subscription_rate_pct,
       ROUND(100.0*SUM(c.subscribed)/SUM(c.contacts),2) AS subscriptions_per_100_contacts
FROM campaign c JOIN bi_dim_priority t USING(priority_tier)
GROUP BY c.year,c.priority_tier,t.tier_name
ORDER BY c.year,c.priority_tier;
