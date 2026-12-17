# Loan Default Early Warning (SQL + Power BI)

**Question:** Using only what a bank knows *before* it approves a loan, which warning signs predict default, and how many defaults could a simple review rule catch?

**Data:** 682 real loans, 4,500 accounts and 1.06 million transactions from a Czech bank, 1993–1998 (the PKDD'99 "Berka" dataset, anonymised).
**Stack:** PostgreSQL (CTEs, window functions, FILTER aggregates), Power BI (star schema, DAX), Python for validation.

> 🚧 **Status: in progress.** Weeks 1–2 (data pipeline and pre-loan warning signs) are complete. See the [roadmap](#roadmap).


![Power BI dashboard: overview page](docs/images/dashboard_overview.png)


## Headline result
I combined three independent pre-loan warning signs into a simple **0–3 early-warning score**:

| Warning signs | Loans | Defaults | Default rate (95% CI) |
|---:|---:|---:|---|
| 0 | 406 | 13 | **3.2%** (1.9–5.4%) |
| 1 | 191 | 22 | **11.5%** (7.7–16.8%) |
| 2 | 71 | 27 | **38.0%** (27.6–49.7%) |
| 3 | 14 | 14 | **100%** (78.5–100%) |

**Reviewing only loans with 2+ signs (12.5% of applications) would catch 54% of all defaults (41 of 76).**

The cut-offs were chosen on this same data, so these numbers are optimistic. Week 4 tests the score fairly on held-out loans.

## The warning signs (week 2)
All signs use **only transactions before the loan date**, which is what the bank could see on approval day. Using later data would leak the outcome: 64 loans went negative *after* approval, and all 64 defaulted.

1. **Low balance before the loan.** Applicants in the lowest quarter by minimum balance over the previous 90 days defaulted at **31.0%** (CI 24.5–38.3%), against 2.9–5.9% for the other quarters. This group held **70% of all defaults**.
2. **Overdrawn account.** All **27** applicants whose balance went negative before the loan defaulted (CI 87.5–100%). Based on few loans, so treated as a very strong sign rather than a guarantee.
3. **Penalty interest: redundant.** 90% of penalised applicants defaulted, but a cross-tab showed 25 of the 29 had already gone negative. It's the same signal as sign 2, so it was **not counted twice**.
4. **Payment burden.** Default rose steadily with the loan payment as a share of income: **4.7% → 7.6% → 10.6% → 21.8%** across quarters. An extreme outlier (payment 446× visible income) was investigated rather than deleted: 14 applicants had payments above their visible income (likely salary paid elsewhere), and **9 of the 14 defaulted**.

## Earlier findings (week 1)
- **11.1% of loans defaulted** (76 of 682; 95% CI 9.0–13.7%). "Default" means finished unpaid (B) or running and in debt (D).
- **Large loans are riskier.** The top amount quartile defaulted at **20.0%** (CI 14.7–26.6%), against **7.6%** for each of the two lowest quartiles.
- **No clear effect** from loan length (8–12% across terms) or region (wide, overlapping intervals).
- **Fairness check:** default rates by owner gender were 10.5% (M) and 11.8% (F), with heavily overlapping intervals, so no evidence of a difference. Gender is not used as a risk signal.
- **Watch the timeline.** Loans granted in 1998 show only 2.5% default because they have had little time to go bad.

## How it's built
```
raw (files as delivered) ──► staging (typed, translated, cleaned) ──► mart (analysis tables)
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

Cleaning decisions (for example, the undocumented `VYBER` transaction type and district 69's missing values) are explained in [`docs/data_dictionary.md`](docs/data_dictionary.md).

## Run it
1. Install PostgreSQL (version 15 or later).
2. Download the data into `data/raw/` (see [`data/README.md`](data/README.md)).
3. From the project root:
```bash
createdb -U postgres berka
psql -U postgres -d berka -f sql/run_all.sql
psql -U postgres -d berka -f sql/06_warning_signs.sql
```

## Roadmap
- [x] **Week 1:** load, clean and quality-check the 8 tables; first default-rate exploration
- [x] **Week 2:** pre-loan warning signs from transactions *before* the loan date; `mart.loan_features` and a 0–3 early-warning score
- [ ] **Week 3:** Power BI star schema with DAX measures. Two pages: portfolio overview and an early-warning watchlist.
- [ ] **Week 4:** fair validation of the score on held-out loans (earlier loans to set cut-offs, later loans to test)
- [ ] **Week 5:** final findings, limitations, dashboard screenshots

## Limitations
- Only 682 loans (76 defaults), so results carry wide uncertainty. Confidence intervals are always shown.
- Score cut-offs were chosen on the same data they're evaluated on (fixed in week 4).
- "Income" means all money paid into the account, which approximates salary but includes transfers and cash deposits.
- 1990s Czech banking data, so the patterns and methods transfer but the exact numbers don't.
- The currency is not stated in the source documentation, so amounts are unlabelled.

---
Bogapriya Muralikannan · [LinkedIn](https://www.linkedin.com/in/boga-priya-96008hb)
