-- DuckDB SQL. raw_campaign contains the original text columns and source_row.
CREATE OR REPLACE TABLE typed_campaign AS
SELECT
    CAST(source_row AS INTEGER) AS record_id,
    TRY_CAST(age AS INTEGER) AS age,
    job, marital, education, "default" AS credit_default, housing, loan,
    contact, month, day_of_week,
    TRY_CAST(duration AS INTEGER) AS duration_seconds,
    TRY_CAST(campaign AS INTEGER) AS contacts,
    TRY_CAST(pdays AS INTEGER) AS pdays_raw,
    TRY_CAST(previous AS INTEGER) AS previous_contacts,
    poutcome AS previous_outcome,
    TRY_CAST("emp.var.rate" AS DOUBLE) AS emp_var_rate,
    TRY_CAST("cons.price.idx" AS DOUBLE) AS cons_price_idx,
    TRY_CAST("cons.conf.idx" AS DOUBLE) AS cons_conf_idx,
    TRY_CAST(euribor3m AS DOUBLE) AS euribor3m,
    TRY_CAST("nr.employed" AS DOUBLE) AS nr_employed,
    y AS outcome,
    CASE month WHEN 'jan' THEN 1 WHEN 'feb' THEN 2 WHEN 'mar' THEN 3
         WHEN 'apr' THEN 4 WHEN 'may' THEN 5 WHEN 'jun' THEN 6
         WHEN 'jul' THEN 7 WHEN 'aug' THEN 8 WHEN 'sep' THEN 9
         WHEN 'oct' THEN 10 WHEN 'nov' THEN 11 WHEN 'dec' THEN 12 END AS month_number
FROM raw_campaign;

-- UCI documents that records are ordered from May 2008 to November 2010.
-- The file only stores month names, so the year advances when the month wraps.
CREATE OR REPLACE TABLE campaign AS
WITH lagged AS (
    SELECT *, LAG(month_number) OVER (ORDER BY record_id) AS previous_month
    FROM typed_campaign
), dated AS (
    SELECT *, CAST(2008 + SUM(CASE WHEN month_number < previous_month THEN 1 ELSE 0 END)
           OVER (ORDER BY record_id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS INTEGER) AS year
    FROM lagged
), flagged AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY age, job, marital, education, credit_default, housing, loan,
                     contact, month, day_of_week, duration_seconds, contacts,
                     pdays_raw, previous_contacts, previous_outcome, emp_var_rate,
                     cons_price_idx, cons_conf_idx, euribor3m, nr_employed, outcome
        ORDER BY record_id
    ) AS identical_row_number
    FROM dated
)
SELECT record_id, year,
       printf('%04d-%02d', year, month_number) AS period,
       CASE WHEN year < 2010 THEN '2008-2009 development' ELSE '2010 holdout' END AS split,
       age, job, marital, education, credit_default, housing, loan,
       contact, month, day_of_week, duration_seconds, contacts, pdays_raw,
       CASE WHEN pdays_raw = 999 THEN NULL ELSE pdays_raw END AS days_since_previous_contact,
       previous_contacts, previous_outcome, emp_var_rate, cons_price_idx,
       cons_conf_idx, euribor3m, nr_employed,
       CASE WHEN outcome = 'yes' THEN 1 ELSE 0 END AS subscribed,
       CASE WHEN identical_row_number > 1 THEN 1 ELSE 0 END AS is_repeated_exact_row,
       CASE WHEN contacts = 1 THEN '1' WHEN contacts = 2 THEN '2'
            WHEN contacts = 3 THEN '3' WHEN contacts <= 5 THEN '4-5'
            WHEN contacts <= 10 THEN '6-10' ELSE '11+' END AS contact_band,
       CASE WHEN contacts <= 3 THEN contacts WHEN contacts <= 5 THEN 4
            WHEN contacts <= 10 THEN 5 ELSE 6 END AS contact_band_order,
       CASE WHEN duration_seconds <= 60 THEN '0-60 s'
            WHEN duration_seconds <= 180 THEN '61-180 s'
            WHEN duration_seconds <= 300 THEN '181-300 s'
            WHEN duration_seconds <= 600 THEN '301-600 s'
            ELSE 'Over 600 s' END AS duration_band,
       CASE WHEN duration_seconds <= 60 THEN 1 WHEN duration_seconds <= 180 THEN 2
            WHEN duration_seconds <= 300 THEN 3 WHEN duration_seconds <= 600 THEN 4
            ELSE 5 END AS duration_band_order,
       CASE WHEN previous_outcome = 'success' THEN 1
            WHEN job IN ('student', 'retired') THEN 2
            WHEN previous_outcome = 'failure' THEN 3
            ELSE 4 END AS priority_tier
FROM flagged;

CREATE OR REPLACE TABLE dq_checks AS
WITH checks(check_order, check_name, severity, result_value, treatment) AS (
 SELECT 1, 'source_rows', 'info', COUNT(*), 'Published records; the source has no customer identifier.' FROM typed_campaign
 UNION ALL SELECT 2, 'staged_rows', 'info', COUNT(*), 'Must equal source rows.' FROM campaign
 UNION ALL SELECT 3, 'duplicate_record_id', 'critical', COUNT(*) - COUNT(DISTINCT record_id), 'Source row number must be unique.' FROM campaign
 UNION ALL SELECT 4, 'invalid_or_missing_required_values', 'critical', COUNT(*) FILTER (
   WHERE age IS NULL OR age < 17 OR age > 120 OR duration_seconds IS NULL OR duration_seconds < 0
      OR contacts IS NULL OR contacts < 1 OR pdays_raw IS NULL OR pdays_raw < 0
      OR previous_contacts IS NULL OR previous_contacts < 0 OR month_number IS NULL
      OR outcome IS NULL OR outcome NOT IN ('yes','no')
      OR contact IS NULL OR contact NOT IN ('cellular','telephone')
      OR previous_outcome IS NULL OR previous_outcome NOT IN ('success','failure','nonexistent')
      OR job IS NULL OR marital IS NULL OR education IS NULL OR credit_default IS NULL
      OR housing IS NULL OR loan IS NULL OR emp_var_rate IS NULL OR cons_price_idx IS NULL
      OR cons_conf_idx IS NULL OR euribor3m IS NULL OR nr_employed IS NULL),
   'Pipeline stops if any required value is invalid.' FROM typed_campaign
 UNION ALL SELECT 5, 'outside_documented_period', 'critical', COUNT(*) FILTER (WHERE period < '2008-05' OR period > '2010-11'), 'Reconstructed period must be within the documented range.' FROM campaign
 UNION ALL SELECT 6, 'exact_repeated_rows', 'warning', COALESCE(SUM(is_repeated_exact_row),0), 'Retained because identical rows may be different clients; see deduplicated sensitivity.' FROM campaign
 UNION ALL SELECT 7, 'unknown_job', 'warning', COUNT(*) FILTER (WHERE job='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 8, 'unknown_marital', 'warning', COUNT(*) FILTER (WHERE marital='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 9, 'unknown_education', 'warning', COUNT(*) FILTER (WHERE education='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 10, 'unknown_credit_default', 'warning', COUNT(*) FILTER (WHERE credit_default='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 11, 'unknown_housing', 'warning', COUNT(*) FILTER (WHERE housing='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 12, 'unknown_loan', 'warning', COUNT(*) FILTER (WHERE loan='unknown'), 'Retained as unknown; not imputed.' FROM campaign
 UNION ALL SELECT 13, 'rows_with_any_unknown_client_field', 'warning', COUNT(*) FILTER (WHERE 'unknown' IN (job, marital, education, credit_default, housing, loan)), 'Rows with at least one unknown client field.' FROM campaign
 UNION ALL SELECT 14, 'previous_contact_days_sentinel', 'warning', COUNT(*) FILTER (WHERE pdays_raw=999), '999 sentinel converted to NULL for elapsed days.' FROM campaign
 UNION ALL SELECT 15, 'previous_history_without_day_count', 'warning', COUNT(*) FILTER (WHERE pdays_raw=999 AND previous_contacts>0), 'History is identified from previous contacts, not only from pdays.' FROM campaign
 UNION ALL SELECT 16, 'inconsistent_previous_history', 'critical', COUNT(*) FILTER (WHERE (previous_contacts=0) <> (previous_outcome='nonexistent') OR (pdays_raw<>999 AND previous_contacts=0)), 'Checks consistency of previous outcome, contacts and days.' FROM campaign
 UNION ALL SELECT 17, 'zero_duration_calls', 'warning', COUNT(*) FILTER (WHERE duration_seconds=0), 'Retained; duration is used only for post-call reporting.' FROM campaign
)
SELECT check_order, check_name, severity, CAST(result_value AS BIGINT) AS result_value, treatment
FROM checks ORDER BY check_order;
