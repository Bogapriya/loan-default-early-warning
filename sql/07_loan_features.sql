-- Week 2 result: one row per loan with every pre-loan warning sign.
-- Only transactions BEFORE the loan date are used.

DROP TABLE IF EXISTS mart.loan_features;

CREATE TABLE mart.loan_features AS
WITH tx AS (
    SELECT l.loan_id,
           min(t.balance) FILTER (WHERE t.trans_date >= l.granted_date - 90) AS min_balance_90d,
           min(t.balance) < 0                                                AS ever_negative,
           count(*) FILTER (WHERE t.purpose = 'penalty_interest') > 0        AS ever_penalised,
           sum(t.amount) FILTER (WHERE t.direction = 'credit'
                                   AND t.trans_date >= l.granted_date - 90) / 3 AS avg_monthly_income_90d
    FROM staging.loan l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date < l.granted_date
    GROUP BY l.loan_id
)
SELECT b.loan_id,
       b.account_id,
       b.granted_date,
       b.granted_year,
       b.amount,
       b.duration_months,
       b.monthly_payment,
       b.region,
       b.status_code,
       b.is_default,
       tx.min_balance_90d,
       tx.ever_negative,
       tx.ever_penalised,
       round(tx.avg_monthly_income_90d, 2)                                 AS avg_monthly_income_90d,
       round(b.monthly_payment / NULLIF(tx.avg_monthly_income_90d, 0), 3)  AS payment_to_income
FROM mart.loan_base b
JOIN tx USING (loan_id);

ALTER TABLE mart.loan_features ADD PRIMARY KEY (loan_id);

\echo 'Check: expect 682 loans, 76 defaults, 0 missing'
SELECT count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       count(*) FILTER (WHERE min_balance_90d IS NULL) AS missing_balance,
       count(*) FILTER (WHERE payment_to_income IS NULL) AS missing_ratio
FROM mart.loan_features;

\echo 'Early-warning score: number of independent warning signs (0-3) vs default rate'
WITH s AS (
    SELECT loan_id, is_default,
           (min_balance_90d < 15600)::int
         + ever_negative::int
         + (payment_to_income > 0.20)::int AS warning_signs
    FROM mart.loan_features
)
SELECT warning_signs,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * avg(is_default::int), 1) AS default_rate_pct,
       round(100 * mart.wilson_low(count(*) FILTER (WHERE is_default), count(*)), 1)  AS ci_low_pct,
       round(100 * mart.wilson_high(count(*) FILTER (WHERE is_default), count(*)), 1) AS ci_high_pct
FROM s
GROUP BY warning_signs
ORDER BY warning_signs;