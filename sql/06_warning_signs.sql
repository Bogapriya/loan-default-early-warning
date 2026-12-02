-- Week 2: pre-loan warning signs.
-- Rule: use ONLY transactions before the loan date (the bank cannot see the future).

\echo 'Warning sign 1: lowest balance in the 90 days before the loan'
WITH f AS (
    SELECT l.loan_id, l.is_default, min(t.balance) AS min_balance_90d
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON  t.account_id = l.account_id
      AND t.trans_date <  l.granted_date
      AND t.trans_date >= l.granted_date - 90
    GROUP BY l.loan_id, l.is_default
),
q AS (
    SELECT *, ntile(4) OVER (ORDER BY min_balance_90d) AS balance_quartile
    FROM f
)
SELECT balance_quartile,
       min(min_balance_90d)::int AS from_balance,
       max(min_balance_90d)::int AS to_balance,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * avg(is_default::int), 1) AS default_rate_pct,
       round(100 * mart.wilson_low(count(*) FILTER (WHERE is_default), count(*)), 1)  AS ci_low_pct,
       round(100 * mart.wilson_high(count(*) FILTER (WHERE is_default), count(*)), 1) AS ci_high_pct
FROM q
GROUP BY balance_quartile
ORDER BY balance_quartile;



\echo 'Warning sign 2: balance went negative at any time before the loan'
WITH f AS (
    SELECT l.loan_id, l.is_default,
           min(t.balance) < 0 AS ever_negative
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date < l.granted_date
    GROUP BY l.loan_id, l.is_default
)
SELECT ever_negative,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * avg(is_default::int), 1) AS default_rate_pct,
       round(100 * mart.wilson_low(count(*) FILTER (WHERE is_default), count(*)), 1)  AS ci_low_pct,
       round(100 * mart.wilson_high(count(*) FILTER (WHERE is_default), count(*)), 1) AS ci_high_pct
FROM f
GROUP BY ever_negative
ORDER BY ever_negative;



\echo 'Warning sign 3: penalty interest before the loan'
WITH f AS (
    SELECT l.loan_id, l.is_default,
           count(*) FILTER (WHERE t.purpose = 'penalty_interest') > 0 AS ever_penalised
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date < l.granted_date
    GROUP BY l.loan_id, l.is_default
)
SELECT ever_penalised,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * avg(is_default::int), 1) AS default_rate_pct,
       round(100 * mart.wilson_low(count(*) FILTER (WHERE is_default), count(*)), 1)  AS ci_low_pct,
       round(100 * mart.wilson_high(count(*) FILTER (WHERE is_default), count(*)), 1) AS ci_high_pct
FROM f
GROUP BY ever_penalised
ORDER BY ever_penalised;

\echo 'Overlap check: penalty interest vs negative balance (is sign 3 new information?)'
WITH f AS (
    SELECT l.loan_id, l.is_default,
           min(t.balance) < 0 AS ever_negative,
           count(*) FILTER (WHERE t.purpose = 'penalty_interest') > 0 AS ever_penalised
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date < l.granted_date
    GROUP BY l.loan_id, l.is_default
)
SELECT ever_negative, ever_penalised,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults
FROM f
GROUP BY ever_negative, ever_penalised
ORDER BY ever_negative, ever_penalised;



\echo 'Warning sign 4: monthly loan payment as a share of monthly income (90 days before the loan)'
WITH f AS (
    SELECT l.loan_id, l.is_default,
           l.monthly_payment
             / NULLIF(sum(t.amount) FILTER (WHERE t.direction = 'credit') / 3, 0) AS payment_to_income
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date <  l.granted_date
     AND t.trans_date >= l.granted_date - 90
    GROUP BY l.loan_id, l.is_default, l.monthly_payment
),
q AS (
    SELECT *, ntile(4) OVER (ORDER BY payment_to_income) AS ratio_quartile
    FROM f
)
SELECT ratio_quartile,
       round(min(payment_to_income), 2) AS from_ratio,
       round(max(payment_to_income), 2) AS to_ratio,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * avg(is_default::int), 1) AS default_rate_pct,
       round(100 * mart.wilson_low(count(*) FILTER (WHERE is_default), count(*)), 1)  AS ci_low_pct,
       round(100 * mart.wilson_high(count(*) FILTER (WHERE is_default), count(*)), 1) AS ci_high_pct
FROM q
GROUP BY ratio_quartile
ORDER BY ratio_quartile;

\echo 'Outlier check: loans whose monthly payment is larger than visible monthly income'
WITH f AS (
    SELECT l.loan_id, l.is_default, l.monthly_payment,
           sum(t.amount) FILTER (WHERE t.direction = 'credit') AS money_in_90d,
           l.monthly_payment
             / NULLIF(sum(t.amount) FILTER (WHERE t.direction = 'credit') / 3, 0) AS payment_to_income
    FROM mart.loan_base l
    JOIN staging.transactions t
      ON t.account_id = l.account_id
     AND t.trans_date <  l.granted_date
     AND t.trans_date >= l.granted_date - 90
    GROUP BY l.loan_id, l.is_default, l.monthly_payment
)
SELECT loan_id, is_default, monthly_payment, money_in_90d,
       round(payment_to_income, 2) AS payment_to_income
FROM f
WHERE payment_to_income > 1
ORDER BY payment_to_income DESC;