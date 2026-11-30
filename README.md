# Should Instagram Expand Reels, and Is Discovery Fair to the New Creators It Creates?

**A funnel analysis, a Reels A/B test, and a Discovery equity test, run on a 10-table simulated dataset with data cleaning, SQL analysis and a three-page dashboard.**

> Everyone assumed Reels was stealing from Stories. The data had other plans.

---

## TL;DR

| | |
|---|---|
| **Question** | Should Instagram put more Reels in the feed, and does Discovery give the new creators that creates a fair shot? |
| **Biggest leak** | 64.3% of signups never make a first post |
| **Reels test** | Time spent +1.9%, Stories posting +16.2%, Stories opens per user did not fall (+2.1%) |
| **The twist** | Posting lift is +48.4% for users who had never posted, but only +4.3% for users who had |
| **Discovery test** | CTR +38.0%, share of clicks to new or small creators 9.0% to 30.7%, but category diversity falls 68.8% |
| **Decision** | **Ship + Pilot.** Ship Reels at 1-in-3 with a Stories creation nudge. Pilot the Discovery redesign before going global |

All numbers in this README are recomputed from the files in `/data`, and `data_cleaning.py` re-checks them on every run (see [Validation](#validation)).

> **About the data:** this is a simulated dataset built for the project, not real Instagram data. Some patterns are cleaner than real data would be (for example, 0.0% of control Story posts follow a Reel, see query 08). The analysis workflow is the point.

---

## The business problem

Before expanding Reels in the feed, three questions had to be answered in order:

1. **Where does Instagram lose people today?** (Funnel)
2. **Does more Reels exposure help or hurt overall engagement?** (A/B test)
3. **If Reels turns silent users into first-time creators, does the rest of the product give those creators a fair chance to be seen?** (Discovery equity test)

Each part feeds the next. Part 1 finds the leak, Part 2 tests a fix, Part 3 checks the side effect of the fix.

---

## Dashboard (Power BI report style)

One page per part, with only the charts needed to answer each question.

### Page 1: Funnel

![Funnel dashboard page](dashboard/1_funnel.png)

### Page 2: Reels A/B test

![Reels A/B test dashboard page](dashboard/2_reels_ab_test.png)

### Page 3: Discovery equity

![Discovery equity dashboard page](dashboard/3_discovery_equity.png)

**Colour code:** yellow is control, purple is treatment, green chips are lifts, yellow chips are warnings.

---

## Part 1: The Funnel

Tracked 50,000 signups through **Signup, First Post, First Follow, Daily Active User (DAU)**.

| Stage | Users | % of signups | Drop-off vs previous stage | Median days after signup |
|---|---|---|---|---|
| Signup | 50,000 | 100.0% | n/a | 0 |
| First Post | 17,844 | 35.7% | **-64.3%** | 2.3 |
| First Follow | 11,550 | 23.1% | -35.3% | 3.0 |
| DAU | 5,531 | 11.1% | -52.1% | 10.0 |

**Steepest drop-off: Signup to First Post.** 32,156 users signed up and never created anything. Of those who do post, the typical user does it within about 2 days, so any nudge has to land in the first days after signup.

Queries: [`01`](queries/01_funnel_stage_conversion.sql), [`02`](queries/02_funnel_time_to_convert.sql)

---

## Part 2: The Reels A/B test

**Experiment:** Reels feed density goes from 1-in-5 to 1-in-3 feed positions. 9,000 users assigned, 28-day window (1 to 28 April 2026), randomized at `user_id`.

**Assumption under test:** more Reels would cannibalize Stories.

**Validity check first.** 379 users (4.2%) are flagged `affected_by_srm_bug`, and every one of them went through the `session_hash_fallback` bucketing path. The overall split looks fine (4,508 control vs 4,492 treatment), but inside the flagged group it is badly skewed (262 control vs 117 treatment, chi-square p < 0.0001). The mismatch is hidden in the total, so it only shows up when the flagged rows are checked on their own. The flagged share is similar across platform and ATT status (4.0% to 5.8%), so the cause is the bucketing path, not ATT. These users are excluded from all results below, leaving **8,621 users** (4,246 control, 4,375 treatment).

**Robustness:** including the flagged users gives 33.42 vs 34.05 minutes and a 25.27% vs 29.56% posting rate, so the conclusions do not depend on the exclusion.

| Metric | Control | Treatment | Relative change |
|---|---|---|---|
| Daily time spent (primary) | 33.42 min | 34.07 min | **+1.9%** (p < 0.001) |
| Stories opens per user (consumption) | 134.29 | 137.10 | +2.1%, not down |
| **Stories posting rate (creation)** | 25.48% | 29.60% | **+16.2%** (p < 0.001) |

**The twist.** Stories consumption held steady while Stories posting rose. The rise is concentrated in users who had never posted before the test (query 06):

| Segment | Users (control / treatment) | Posting rate control | Posting rate treatment | Lift |
|---|---|---|---|---|
| Never posted before | 1,527 / 1,542 | 18.93% | 28.08% | **+48.4%** |
| Posted before | 2,719 / 2,833 | 29.17% | 30.43% | +4.3% |

Reels did not steal from Stories. It appears to have pushed non-posters to start creating, which links straight back to the Part 1 leak.

**Durability check (query 07, four full 7-day weeks).**

| Week | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Reels engagement lift | +13.9% | +7.4% | +4.6% | +3.6% |
| Stories posting lift | +4.2% | +25.0% | +28.2% | +18.8% |

Reels engagement decays every week, like a classic novelty effect. Stories posting lift is small in week 1, builds through week 3, and eases in week 4 while staying well above week 1. That is more consistent with habit building than with a novelty spike, but week 4 shows it is worth tracking for longer.

Queries: [`03`](queries/03_srm_bucket_check.sql) randomization check, [`04`](queries/04_primary_metric_aggregation.sql) primary metric, [`05`](queries/05_stories_posting_vs_opens.sql) opens vs posting, [`06`](queries/06_funnel_linked_segment_cut.sql) segment cut, [`07`](queries/07_weekly_novelty_ramp_trend.sql) novelty vs ramp, [`08`](queries/08_mechanism_reel_then_post.sql) mechanism check

---

## Part 3: The Discovery equity test

Part 2 created a wave of first-time creators. Part 3 asks whether anyone sees them.

**Experiment:** Explore and Search is split into two groups over 1 to 7 April 2026. Group A is a flat, popularity-ranked feed. Group B uses Interest-Based Clusters with a serendipity injection and a deliberate boost for new creators. 10,000 users (4,976 control, 5,024 treatment), 12 impressions each, 120,000 in total.

| Metric | Control | Treatment | Change |
|---|---|---|---|
| Click-through rate | 5.16% (3,081 of 59,712) | 7.12% (4,293 of 60,288) | **+38.0%** relative, +1.96 points |
| Share of clicks to new or small creators | 9.0% | 30.7% | **+243%** relative, +21.8 points |
| Distinct categories seen per user | 6.35 | 1.98 | **-68.8%** |

All three differences are statistically significant (p < 0.001).

**How to read the diversity result.** In control, most users see 6 or 7 categories. In treatment, 33.6% of users see 1 category and 41.3% see 2. That is the filter bubble risk, and it is larger than the small, monitorable risk the team expected.

**The honest read.** Both wins are real: more clicks, and far more clicks reaching new creators. But the diversity drop means this does not support a clean global launch. It supports a pilot.

Queries: [`09`](queries/09_discovery_ctr_by_variant.sql) CTR, [`10`](queries/10_new_creator_engagement_share.sql) the equity metric, [`11`](queries/11_category_diversity_guardrail.sql) the filter bubble guardrail

---

## The decision: Ship + Pilot

1. **Ship Reels at 1-in-3 globally.** Time spent is up and Stories consumption is not hurt.
2. **Pair it with a Stories creation prompt aimed at users who have not made a first post.** That segment drives most of the posting lift and is exactly where the funnel leaks.
3. **Pilot the Discovery redesign** on a handful of categories with a higher serendipity rate.
4. **Re-measure the diversity guardrail** before deciding on a full rollout.

---

## How the three parts connect

```
Part 1: 64.3% never make a first post
        |
        v
Part 2: Reels lifts posting 16.2%, mostly from never-posted users (+48.4%)
        |
        v
Part 3: New creators now exist. Does Discovery show them?
        Yes (30.7% of clicks), but diversity drops 68.8%
        |
        v
Decision: Ship + Pilot
```

---

## Metric notes

- **Percent vs percentage points.** Stories posting went from 25.48% to 29.60%: +4.12 points, +16.2% relative. CTR: +1.96 points, +38.0% relative. New creator click share: +21.8 points, +243% relative. The tables quote relative change unless they say otherwise. Lifts are computed from unrounded rates, so they can differ by a rounding step from a lift worked out from the displayed rates.
- **Relative lifts on small bases look big.** The +243% is real, but it starts from a control share of only 9.0%.
- **Time spent is a small lift.** +1.9% is about 0.65 minutes a day. It is the primary metric, but it is not the headline.
- **Daily time spent** is the average session length per user per day. Every user has exactly one session on each of the 28 days.
- **DAU is not a Day-30 metric.** Users reach the DAU stage anywhere from day 0 to day 75 after signup (median day 10), so it is labelled DAU, not DAU (Day 30).
- **`is_new_creator` is derived.** It is recomputed as `follower_count < 100 OR account_age_days < 30`, never trusted from the stored column.

---

## Data model

Ten tables share one schema ([`schema.sql`](schema.sql)), which lets Part 3 answer "did the new creators get discovered" with a JOIN instead of a separate dataset. Column order in the schema matches the CSV headers, so files load with a plain `COPY` or `\copy`.

| Part | Tables |
|---|---|
| Funnel | `users` (50,000), `funnel_events` (84,925) |
| Reels A/B test | `experiment_assignments` (9,000), `sessions` (252,000), `stories_events` (1,223,840), `feed_impressions` (518,500), `reel_engagement_events` (26,151) |
| Discovery equity | `category_taxonomy` (8), `creator_profile` (2,000), `explore_impressions` (120,000) |

## Data cleaning

[`data_cleaning.py`](data_cleaning.py) reads the messy raw extracts and writes the clean tables in `/data`. The raw extracts are not committed to this repo, so `/data` is the cleaned output. Each step states what it fixes and why that would break a downstream query.

| Issue | Fix | Why it matters |
|---|---|---|
| `Treatment`, ` treatment `, `TREATMENT` | Trim, lowercase, map to canonical values | `WHERE variant = 'treatment'` would silently drop rows |
| Booleans stored as TRUE, 1, yes, Y | Map to real booleans | Boolean logic in SQL breaks on mixed strings |
| Three null styles (`NULL`, `NaT`, blank) | Standardize to one null | pandas misses literal `NULL` strings |
| Three mixed date formats (users and funnel events) | Parse with an explicit mixed-format rule | Text dates sort and filter wrongly and fail to load into TIMESTAMP columns |
| Duplicate rows | Drop on the key column | At-least-once delivery inflates every COUNT |
| Negative durations and days | Floor or take the absolute value | Clock-skew artifacts |
| Session durations above 14,400 s | Cap at 14,400 s | Likely unclosed sessions |
| `follower_count` stored with commas | Strip commas, cast to integer | Text values break the new creator rule |
| Stale `is_new_creator` flag | Recompute from source columns | Protects the equity metric |
| Missing `creator_id` or `cluster_category` | Keep the row, leave NULL | Upstream join failures: 5,163 of 518,500 feed impressions and 1,157 of 120,000 Explore impressions (about 1% each) |

## Validation

At the end of every run the script recomputes 21 headline numbers from the cleaned data (funnel drop-offs, SRM exclusion count, time spent, posting rates and lifts, segment lifts, Discovery CTR, new creator share, category diversity, and date consistency in `funnel_events`) and exits with an error if any differs from the values in this README.

The SQL has also been run end to end: all 10 CSVs load into `schema.sql` with primary and foreign keys enforced, and all 11 queries run on that database.

---

## Repo structure

```
.
├── README.md
├── requirements.txt
├── schema.sql                   10-table data model
├── data_cleaning.py             raw_data/ to data/, self-validating
├── queries/                     11 SQL analyses, each with What/Why comments
│   ├── 01_funnel_stage_conversion.sql
│   ├── 02_funnel_time_to_convert.sql
│   ├── 03_srm_bucket_check.sql
│   ├── 04_primary_metric_aggregation.sql
│   ├── 05_stories_posting_vs_opens.sql
│   ├── 06_funnel_linked_segment_cut.sql
│   ├── 07_weekly_novelty_ramp_trend.sql
│   ├── 08_mechanism_reel_then_post.sql
│   ├── 09_discovery_ctr_by_variant.sql
│   ├── 10_new_creator_engagement_share.sql
│   └── 11_category_diversity_guardrail.sql
├── data/                        clean working dataset (10 CSVs)
└── dashboard/                   the three dashboard pages
    ├── 1_funnel.png
    ├── 2_reels_ab_test.png
    └── 3_discovery_equity.png
```

## How to run

**Run the SQL:** create a PostgreSQL database, run `schema.sql`, load each CSV from `/data` in the order the tables appear in the schema, then run any file in `/queries`. File `02` includes a SQLite fallback for the median calculation.

**Re-run the cleaning and validation** (needs the raw extracts in `raw_data/`):
```bash
pip install -r requirements.txt
python3 data_cleaning.py
```

## Tech stack

Python (pandas, NumPy), SQL (PostgreSQL syntax), and a three-page dashboard in a Power BI report style.

---

## Limitations and next steps

- **Short Discovery window.** The test ran for 7 days, so the diversity drop could shrink as users adapt or grow as the bubble tightens. A pilot with weekly tracking would answer that.
- **Diversity is a proxy.** Distinct categories seen is a simple guardrail. How evenly impressions spread across categories would show whether the bubble is deep or shallow.
- **Creation is not retention.** The posting lift is real, but the next question is whether new posters are still posting weeks later. That would tie Part 2 back to the Part 1 funnel.
- **Tune the serendipity rate.** Pilot it as its own experiment arm.

---

*Built by Patrali Mondal.*
