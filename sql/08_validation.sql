-- Week 4: out-of-time validation of the 0-3 early-warning score.
-- Cut-offs are chosen ONLY on 1993-96 loans (training), then tested on
-- 1997 loans the score has never seen. 1998 loans are too new to judge
-- (only 4 had defaulted when the data ended).

\echo 'Train / test split'
SELECT CASE WHEN granted_year <= 1996 THEN 'train (1993-96)' ELSE 'test (1997-98)' END AS part,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults
FROM mart.loan_features
GROUP BY 1
ORDER BY 1 DESC;

\echo 'Cut-offs chosen from training loans only'
SELECT round(percentile_cont(0.25) WITHIN GROUP (ORDER BY min_balance_90d)::numeric, 0) AS balance_cutoff,
       round(percentile_cont(0.75) WITHIN GROUP (ORDER BY payment_to_income)::numeric, 3) AS burden_cutoff
FROM mart.loan_features
WHERE granted_year <= 1996;

\echo 'Review rule (2+ signs) on training vs. unseen test loans'
WITH cut AS (
    SELECT percentile_cont(0.25) WITHIN GROUP (ORDER BY min_balance_90d) AS bal_cut,
           percentile_cont(0.75) WITHIN GROUP (ORDER BY payment_to_income) AS bur_cut
    FROM mart.loan_features
    WHERE granted_year <= 1996
),
s AS (
    SELECT f.loan_id, f.granted_year, f.is_default,
           (f.min_balance_90d < c.bal_cut)::int
         + f.ever_negative::int
         + (f.payment_to_income > c.bur_cut)::int AS warning_signs
    FROM mart.loan_features f
    CROSS JOIN cut c
)
SELECT CASE WHEN granted_year <= 1996 THEN '1 train 1993-96'
            WHEN granted_year = 1997  THEN '2 test 1997'
            ELSE '3 test 1998' END AS part,
       count(*) AS loans,
       count(*) FILTER (WHERE is_default) AS defaults,
       round(100.0 * count(*) FILTER (WHERE warning_signs >= 2) / count(*), 1) AS pct_reviewed,
       round(100.0 * count(*) FILTER (WHERE warning_signs >= 2 AND is_default)
                   / count(*) FILTER (WHERE is_default), 1) AS pct_defaults_caught
FROM s
GROUP BY 1
ORDER BY 1;