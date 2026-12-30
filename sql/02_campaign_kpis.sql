-- DuckDB SQL. Descriptive campaign KPIs; grain is one published campaign record.
CREATE OR REPLACE TABLE kpi_overall AS
SELECT COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       COUNT(*) - SUM(subscribed) AS non_subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / SUM(subscribed), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       SUM(CASE WHEN subscribed = 0 THEN contacts ELSE 0 END) AS contacts_on_non_subscriptions,
       ROUND(100.0 * SUM(CASE WHEN subscribed = 0 THEN contacts ELSE 0 END) / SUM(contacts), 2) AS contacts_on_non_subscriptions_pct,
       ROUND(AVG(pdays_raw), 2) AS naive_avg_previous_days,
       ROUND(AVG(days_since_previous_contact), 2) AS corrected_avg_previous_days,
       COUNT(days_since_previous_contact) AS records_with_previous_days,
       COUNT(DISTINCT period) AS observed_months,
       MIN(period) AS first_period,
       MAX(period) AS last_period
FROM campaign;

CREATE OR REPLACE TABLE kpi_duplicate_sensitivity AS
SELECT scenario, COUNT(*) AS records, SUM(subscribed) AS subscriptions, SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct
FROM (
 SELECT 'All published records' AS scenario, subscribed, contacts FROM campaign
 UNION ALL
 SELECT 'Repeated exact rows removed', subscribed, contacts FROM campaign WHERE is_repeated_exact_row = 0
)
GROUP BY scenario ORDER BY scenario;

CREATE OR REPLACE TABLE kpi_by_year AS
SELECT year,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY year
ORDER BY year;

CREATE OR REPLACE TABLE kpi_by_month AS
SELECT period, year,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY period, year
ORDER BY period;

CREATE OR REPLACE TABLE kpi_by_previous_outcome AS
SELECT previous_outcome,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY previous_outcome
ORDER BY subscription_rate_pct DESC;

CREATE OR REPLACE TABLE kpi_by_channel AS
SELECT contact,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY contact
ORDER BY subscription_rate_pct DESC;

CREATE OR REPLACE TABLE kpi_by_job AS
SELECT job,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY job
ORDER BY subscription_rate_pct DESC, job;

CREATE OR REPLACE TABLE kpi_by_contact_band AS
SELECT contact_band, contact_band_order,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY contact_band, contact_band_order
ORDER BY contact_band_order;

CREATE OR REPLACE TABLE kpi_by_duration AS
SELECT duration_band, duration_band_order,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY duration_band, duration_band_order
ORDER BY duration_band_order;

CREATE OR REPLACE TABLE kpi_by_year_channel AS
SELECT year, contact,
       COUNT(*) AS records,
       SUM(subscribed) AS subscriptions,
       SUM(contacts) AS contacts,
       ROUND(100.0 * SUM(subscribed) / COUNT(*), 2) AS subscription_rate_pct,
       ROUND(1.0 * SUM(contacts) / COUNT(*), 2) AS contacts_per_record,
       ROUND(1.0 * SUM(contacts) / NULLIF(SUM(subscribed), 0), 2) AS contacts_per_subscription,
       ROUND(100.0 * SUM(subscribed) / SUM(contacts), 2) AS subscriptions_per_100_contacts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS record_share_pct,
       ROUND(100.0 * SUM(subscribed) / SUM(SUM(subscribed)) OVER (), 2) AS subscription_share_pct,
       ROUND(100.0 * SUM(contacts) / SUM(SUM(contacts)) OVER (), 2) AS contact_share_pct
FROM campaign
GROUP BY year, contact
ORDER BY year, contact;


-- Expected subscriptions use each record's month-wide subscription rate.
-- Descriptive comparison only; not a causal adjustment.
CREATE OR REPLACE TABLE kpi_month_adjusted AS
WITH monthly AS (
 SELECT period, 1.0 * SUM(subscribed) / COUNT(*) AS month_rate FROM campaign GROUP BY period
), dimensions AS (
 SELECT 'Previous outcome' AS dimension, previous_outcome AS category, period, subscribed FROM campaign
 UNION ALL
 SELECT 'Contact channel', contact, period, subscribed FROM campaign
 UNION ALL
 SELECT 'Job group', CASE WHEN job IN ('student','retired') THEN 'Student or retired' ELSE 'Other jobs' END, period, subscribed FROM campaign
)
SELECT d.dimension, d.category, COUNT(*) AS records, SUM(d.subscribed) AS observed_subscriptions,
       ROUND(SUM(m.month_rate), 1) AS expected_subscriptions,
       ROUND(SUM(d.subscribed) / SUM(m.month_rate), 2) AS observed_to_expected
FROM dimensions d JOIN monthly m USING (period)
GROUP BY d.dimension, d.category
ORDER BY d.dimension, observed_to_expected DESC;
