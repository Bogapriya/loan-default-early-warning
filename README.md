# Loan Default Early Warning (SQL + Power BI)

**Question:** Using only what a bank knows *before* it approves a loan, which warning signs predict default, and how many defaults could a simple review rule catch?

**Data:** 682 real loans, 4,500 accounts and 1.06 million transactions from a Czech bank, 1993–1998 (the PKDD'99 "Berka" dataset, anonymised).
**Stack:** PostgreSQL (CTEs, window functions, FILTER aggregates, percentiles), Power BI (DAX measures, conditional formatting, slicers), Git.

![Power BI dashboard: overview page](docs/images/dashboard_overview.png)

## Headline result
A simple **0–3 early-warning score**, built only from pre-loan account behaviour, **held up on loans it had never seen**:

| Loans | Share reviewed (2+ signs) | Share of defaults caught |
|---|---:|---:|
| Training, 1993–96 (cut-offs chosen here) | 12.8% | 47.8% |
| **Unseen test loans, 1997** | **13.3%** | **57.7%** (15 of 26) |

**Reviewing about 1 in 8 new applications would catch more than half of the loans that go bad.**

## The warning signs
All signs use **only transactions before the loan date**, which is what the bank could see on approval day. Using later data would leak the outcome: 64 loans went negative *after* approval, and all 64 defaulted.

1. **Low balance before the loan.** Applicants in the lowest quarter by minimum balance over the previous 90 days defaulted at **31.0%** (95% CI 24.5–38.3%), against 2.9–5.9% for the other quarters. This group held **70% of all defaults**.
2. **Overdrawn account.** All **27** applicants whose balance went negative before the loan defaulted (CI 87.5–100%). It's based on few loans, so I treat it as a very strong sign rather than a guarantee.
3. **Penalty interest: redundant.** 90% of penalised applicants defaulted, but a cross-tab showed 25 of the 29 had already gone negative. It's the same signal as sign 2, so it was **not counted twice**.
4. **Payment burden.** Default rose steadily with the loan payment as a share of income: **4.7% → 7.6% → 10.6% → 21.8%** across quarters. An extreme outlier (payment 446× visible income) was investigated rather than deleted: 14 applicants had payments above their visible income (likely salary paid elsewhere), and **9 of the 14 defaulted**.

Combining signs 1, 2 and 4 into a score (all 682 loans):

| Warning signs | Loans | Defaults | Default rate (95% CI) |
|---:|---:|---:|---|
| 0 | 406 | 13 | **3.2%** (1.9–5.4%) |
| 1 | 191 | 22 | **11.5%** (7.7–16.8%) |
| 2 | 71 | 27 | **38.0%** (27.6–49.7%) |
| 3 | 14 | 14 | **100%** (78.5–100%) |

## Validation
The score's cut-offs were chosen using **only 1993–96 loans** (lowest-balance quarter below 15,705; payment burden above 0.208) and tested on **1997 loans the score had never seen**. Performance on new loans matched training (57.7% vs 47.8% of defaults caught at a similar review rate), so the result isn't just a fit to the data. 1998 loans were excluded from the headline: they were too new to have defaulted (only 4 had when the data ended).

## Power BI dashboard
- **Overview:** KPI cards, default rate by number of warning signs, and share of loans vs. share of defaults, with a year filter.
- **Watchlist:** the 85 loans with 2+ warning signs, most risky first, highlighted in red, with the actual outcome. All 14 loans with three signs defaulted.

File: [`powerbi/loan_early_warning.pbix`](powerbi/loan_early_warning.pbix)

## Earlier findings
- **11.1% of loans defaulted** (76 of 682; 95% CI 9.0–13.7%). "Default" means finished unpaid (B) or running and in debt (D).
- **Large loans are riskier.** The top amount quartile defaulted at **20.0%** (CI 14.7–26.6%), against **7.6%** for each of the two lowest quartiles.
- **No clear effect** from loan length (8–12% across terms) or region (wide, overlapping intervals).
- **Fairness check:** default rates by owner gender were 10.5% (M) and 11.8% (F), with heavily overlapping intervals, so no evidence of a difference. Gender is not used as a risk signal.
- **Watch the timeline.** Loans granted in 1998 show only 2.5% default because they have had little time to go bad.

## How it's built
```
raw (files as delivered) ──► staging (typed, translated, cleaned) ──► mart (analysis tables) ──► Power BI
```
| Step | File | What it does |
|---|---|---|
| 0 | `sql/00_schemas.sql` | Creates the `raw`, `staging` and `mart` layers |
| 1 | `sql/01_load_raw.sql` | Loads the 8 files as text, so nothing is silently converted |
| 2 | `sql/02_staging.sql` | Fixes types and dates, decodes gender from birth numbers, translates Czech codes |
| 3 | `sql/03_quality_checks.sql` | Runs 24 checks (row counts, orphaned keys, business rules); all pass |
| 4 | `sql/04_loan_base.sql` | One row per loan with account, district and owner, plus a Wilson confidence-interval function |
| 5 | `sql/05_explore_defaults.sql` | Default rates by segment, each with a 95% confidence interval |
| 6 | `sql/06_warning_signs.sql` | Each warning sign tested separately, plus the redundancy and outlier checks |
| 7 | `sql/07_loan_features.sql` | `mart.loan_features`: one row per loan with all warning signs, and the 0–3 score |
| 8 | `sql/08_validation.sql` | Out-of-time validation: cut-offs from 1993–96, tested on 1997 |

Cleaning decisions (for example, the undocumented `VYBER` transaction type and district 69's missing values) are explained in [`docs/data_dictionary.md`](docs/data_dictionary.md).

## Run it
1. Install PostgreSQL (version 15 or later).
2. Download the data into `data/raw/` (see [`data/README.md`](data/README.md)).
3. From the project root:
```bash
createdb -U postgres berka
psql -U postgres -d berka -f sql/run_all.sql
psql -U postgres -d berka -f sql/08_validation.sql
```
4. Open `powerbi/loan_early_warning.pbix` in Power BI Desktop and refresh (Server `localhost`, Database `berka`).

## Limitations
- Only 682 loans (76 defaults), so results carry wide uncertainty. Confidence intervals are shown throughout.
- The test set is one year (196 loans, 26 defaults), so the validation numbers are encouraging but not precise.
- "Income" means all money paid into the account, which approximates salary but includes transfers and cash deposits.
- 1990s Czech banking data, so the patterns and methods transfer but the exact numbers don't.
- The currency is not stated in the source documentation, so amounts are unlabelled.

---
Bogapriya Muralikannan · [LinkedIn](https://www.linkedin.com/in/boga-priya-96008hb)
