"""
data_cleaning.py
==================
WHAT: Reads the messy raw data in /raw_data, cleans each table step by
      step, and writes the result directly to /data -- the clean working
      dataset every SQL query and the dashboard use.

WHY:  /raw_data holds the messy extracts, which simulate what this data
      would actually look like arriving from a real event pipeline
      (raw_data/ is not committed to this repo, data/ is its cleaned
      output). This script is the real cleaning work -- every step states what issue
      it fixes and why that issue would otherwise break a downstream
      query (e.g. `WHERE variant = 'treatment'` silently drops every row
      stored as 'Treatment' or ' treatment ').

FLOW: raw_data/  --[this script]-->  data/
      (messy, 10 CSVs)                (clean, 10 CSVs -- the only
                                        "clean" folder in this project)

Run with: python3 data_cleaning.py
(Run from the repo root.)
"""

import pandas as pd
import numpy as np

RAW_DIR = "raw_data/"
OUT_DIR = "data/"

log = []


def record(table, message):
    log.append(f"[{table}] {message}")


# ----------------------------------------------------------------------------
# Shared cleaning helpers
# ----------------------------------------------------------------------------

def clean_categorical(series, valid_values):
    """WHAT: strip whitespace + lowercase, then map back to the canonical
    value. WHY: 'Treatment', ' treatment ', 'TREATMENT' are the same value
    to a human but three different strings to SQL."""
    cleaned = series.astype(str).str.strip().str.lower()
    lookup = {v.lower(): v for v in valid_values}
    return cleaned.map(lookup)


def clean_boolean(series):
    """WHAT: map every realistic true/false representation (TRUE/FALSE,
    1/0, yes/no, Y/N, mixed case, stray whitespace) to an actual bool.
    WHY: a column meant to be boolean but stored as mixed strings won't
    behave correctly in SQL boolean logic."""
    s = series.astype(str).str.strip().str.lower()
    true_set = {"true", "1", "yes", "y"}
    false_set = {"false", "0", "no", "n"}
    out = s.map(lambda v: True if v in true_set else (False if v in false_set else None))
    n_unmapped = out.isna().sum()
    if n_unmapped:
        record("clean_boolean", f"{n_unmapped} values didn't match any known boolean representation -- left NULL for review")
    return out


def clean_null_markers(series):
    """WHAT: treat literal 'NULL' and 'NaT' strings as missing, alongside
    true empty/NaN. WHY: pandas won't catch these as NA on its own."""
    return series.replace({"NULL": pd.NA, "NaT": pd.NA, "": pd.NA})


def parse_messy_dates(series):
    """WHAT: parse a mix of date formats (ISO, MM/DD/YYYY, DD-Mon-YYYY)
    into one consistent datetime type. WHY: getting mixed-format parsing
    wrong silently (e.g. misreading 01/02/2026) is a dangerous, common
    cleaning bug -- format='mixed' makes the assumption explicit."""
    return pd.to_datetime(series, format="mixed", dayfirst=False, errors="coerce")


def drop_exact_duplicates(df, table_name, subset=None):
    """WHAT: drop duplicated rows (optionally on a key subset).
    WHY: at-least-once event delivery is the most common real source of
    duplicate rows -- leaving them in inflates every COUNT()-based metric."""
    before = len(df)
    df = df.drop_duplicates(subset=subset, keep="first")
    n_dropped = before - len(df)
    if n_dropped:
        record(table_name, f"dropped {n_dropped:,} duplicate row(s)" + (f" (on {subset})" if subset else ""))
    return df


print("=" * 60)
print("Cleaning raw data -> data/ (the clean working dataset)")
print("=" * 60)

# ----------------------------------------------------------------------------
# users.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "users.csv", keep_default_na=False, na_values=[""])

df["country"] = df["country"].astype(str).str.strip().str.upper()
record("users", "normalized country casing/whitespace")

df["account_created_at"] = parse_messy_dates(df["account_created_at"])
record("users", "parsed account_created_at from 3 mixed date formats into one datetime type")

df["first_post_at"] = parse_messy_dates(clean_null_markers(df["first_post_at"]))
df["first_follow_at"] = parse_messy_dates(clean_null_markers(df["first_follow_at"]))
record("users", "standardized 3 null representations in first_post_at/first_follow_at, then parsed dates")

df = drop_exact_duplicates(df, "users", subset=["user_id"])
df.to_csv(OUT_DIR + "users.csv", index=False)
print(f"users.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# funnel_events.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "funnel_events.csv", keep_default_na=False, na_values=[""])

VALID_STAGES = ["signup", "first_post", "first_follow", "dau"]
df["stage"] = clean_categorical(df["stage"], VALID_STAGES)
record("funnel_events", "normalized stage casing to canonical lowercase values")

n_negative = (df["days_since_signup"] < 0).sum()
df.loc[df["days_since_signup"] < 0, "days_since_signup"] = 0
if n_negative:
    record("funnel_events", f"floored {n_negative} negative days_since_signup values to 0 (clock-skew artifact)")

# WHAT: parse reached_at (ISO datetime, MM/DD/YYYY and DD-Mon-YYYY are all
#       mixed in this column) into one datetime type.
# WHY:  left as text, any date filter or ORDER BY on this column compares
#       strings, and loading into the TIMESTAMP column in schema.sql fails.
#       MM/DD (not DD/MM) was confirmed against days_since_signup: parsed
#       as MM/DD, 99.9% of rows agree with account_created_at + days_since_signup.
df["reached_at"] = parse_messy_dates(df["reached_at"])
n_unparsed = df["reached_at"].isna().sum()
record("funnel_events", "parsed reached_at from 3 mixed date formats into one datetime type"
       + (f" ({n_unparsed} unparsed)" if n_unparsed else ""))

df = drop_exact_duplicates(df, "funnel_events", subset=["event_id"])
df.to_csv(OUT_DIR + "funnel_events.csv", index=False)
print(f"funnel_events.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# experiment_assignments.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "experiment_assignments.csv", keep_default_na=False, na_values=[""])

VALID_VARIANTS = ["treatment", "control"]
df["variant"] = clean_categorical(df["variant"], VALID_VARIANTS)
record("experiment_assignments", "normalized variant casing/whitespace")

df["affected_by_srm_bug"] = clean_boolean(df["affected_by_srm_bug"])
df["had_posted_pre_test"] = clean_boolean(df["had_posted_pre_test"])
record("experiment_assignments", "standardized affected_by_srm_bug and had_posted_pre_test to true booleans")

mask = (df["platform"] == "android") & (df["att_status"].isna() | (df["att_status"] == ""))
n_filled = mask.sum()
df.loc[mask, "att_status"] = "not_applicable"
record("experiment_assignments", f"filled {n_filled} blank att_status values with 'not_applicable' for android rows")

df = drop_exact_duplicates(df, "experiment_assignments", subset=["user_id"])
df.to_csv(OUT_DIR + "experiment_assignments.csv", index=False)
print(f"experiment_assignments.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# sessions.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "sessions.csv", keep_default_na=False, na_values=[""])

n_negative = (df["session_duration_sec"] < 0).sum()
df.loc[df["session_duration_sec"] < 0, "session_duration_sec"] = df.loc[df["session_duration_sec"] < 0, "session_duration_sec"].abs()
if n_negative:
    record("sessions", f"took absolute value of {n_negative} negative session_duration_sec values")

CAP_SECONDS = 14_400
n_capped = (df["session_duration_sec"] > CAP_SECONDS).sum()
df.loc[df["session_duration_sec"] > CAP_SECONDS, "session_duration_sec"] = CAP_SECONDS
if n_capped:
    record("sessions", f"capped {n_capped} extreme outlier session_duration_sec values at {CAP_SECONDS}s (likely unclosed sessions)")

df["crashed"] = clean_boolean(df["crashed"])
record("sessions", "standardized crashed to true boolean")

df = drop_exact_duplicates(df, "sessions", subset=["session_id"])
df.to_csv(OUT_DIR + "sessions.csv", index=False)
print(f"sessions.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# stories_events.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "stories_events.csv", keep_default_na=False, na_values=[""])

VALID_EVENT_TYPES = ["open", "post"]
df["event_type"] = clean_categorical(df["event_type"], VALID_EVENT_TYPES)
record("stories_events", "normalized event_type casing/whitespace")

df["preceded_by_reel"] = clean_boolean(df["preceded_by_reel"])
record("stories_events", "standardized preceded_by_reel to true boolean")

df = drop_exact_duplicates(df, "stories_events", subset=["event_id"])
df.to_csv(OUT_DIR + "stories_events.csv", index=False)
print(f"stories_events.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# feed_impressions.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "feed_impressions.csv", keep_default_na=False, na_values=[""])

df["slot_type"] = df["slot_type"].astype(str).str.strip()
record("feed_impressions", "stripped whitespace from slot_type")

n_missing_creator = df["creator_id"].isna().sum()
record("feed_impressions", f"flagged {n_missing_creator} rows with missing creator_id as NULL (likely an upstream join failure) -- kept the impression row since engagement-rate metrics don't require creator_id")

df = drop_exact_duplicates(df, "feed_impressions", subset=["impression_id"])
df.to_csv(OUT_DIR + "feed_impressions.csv", index=False)
print(f"feed_impressions.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# reel_engagement_events.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "reel_engagement_events.csv", keep_default_na=False, na_values=[""])

VALID_ENGAGEMENT_TYPES = ["like", "comment", "share", "save"]
df["event_type"] = clean_categorical(df["event_type"], VALID_ENGAGEMENT_TYPES)
record("reel_engagement_events", "normalized event_type casing")

df = drop_exact_duplicates(df, "reel_engagement_events", subset=["event_id"])
df.to_csv(OUT_DIR + "reel_engagement_events.csv", index=False)
print(f"reel_engagement_events.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# category_taxonomy.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "category_taxonomy.csv", keep_default_na=False, na_values=[""])
df["category_name"] = df["category_name"].astype(str).str.strip()
record("category_taxonomy", "stripped whitespace from category_name -- critical since every downstream join keys off this exact string")
df.to_csv(OUT_DIR + "category_taxonomy.csv", index=False)
print(f"category_taxonomy.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# creator_profile.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "creator_profile.csv", keep_default_na=False, na_values=[""])

df["follower_count"] = df["follower_count"].astype(str).str.replace(",", "", regex=False).astype(int)
record("creator_profile", "stripped thousands-separator commas from follower_count before converting to integer")

n_negative = (df["follower_count"] < 0).sum()
df.loc[df["follower_count"] < 0, "follower_count"] = 0
if n_negative:
    record("creator_profile", f"floored {n_negative} negative follower_count values to 0")

# WHAT: is_new_creator is a DERIVED flag -- recompute it from source
# columns rather than trusting the stored value.
# WHY: this is the single most important fix in this table. A stale
# cached flag silently corrupts the equity metric (query 10) downstream.
df["is_new_creator"] = clean_boolean(df["is_new_creator"])  # normalize type first
recomputed = (df["follower_count"] < 100) | (df["account_age_days"] < 30)
n_corrected = (df["is_new_creator"] != recomputed).sum()
df["is_new_creator"] = recomputed
record("creator_profile", f"recomputed is_new_creator from source columns rather than trusting the stored flag -- corrected {n_corrected} stale values")

df = drop_exact_duplicates(df, "creator_profile", subset=["creator_id"])
df.to_csv(OUT_DIR + "creator_profile.csv", index=False)
print(f"creator_profile.csv: {len(df):,} rows after cleaning")

# ----------------------------------------------------------------------------
# explore_impressions.csv
# ----------------------------------------------------------------------------
df = pd.read_csv(RAW_DIR + "explore_impressions.csv", keep_default_na=False, na_values=[""])

df["clicked"] = clean_boolean(df["clicked"])
record("explore_impressions", "standardized clicked to true boolean")

n_missing_cat = df["cluster_category"].isna().sum()
record("explore_impressions", f"flagged {n_missing_cat} rows with missing cluster_category as NULL (upstream join failure)")

df = drop_exact_duplicates(df, "explore_impressions", subset=["impression_id"])
df.to_csv(OUT_DIR + "explore_impressions.csv", index=False)
print(f"explore_impressions.csv: {len(df):,} rows after cleaning")

# ============================================================================
# CLEANING SUMMARY
# ============================================================================
print("\n" + "=" * 60)
print("CLEANING SUMMARY")
print("=" * 60)
for line in log:
    print(" -", line)

# ============================================================================
# VALIDATION -- do the headline numbers reproduce from the cleaned data?
# WHAT: recompute every number used in the README and dashboard directly
#       from the cleaned /data and compare against the published value.
# WHY:  a cleaning script that runs without errors isn't proof it produced
#       correct data -- this is the actual proof. Any FAIL exits non-zero.
# ============================================================================
print("\n" + "=" * 60)
print("VALIDATION -- headline numbers from the cleaned data/")
print("=" * 60)

import sys

users = pd.read_csv(OUT_DIR + "users.csv", keep_default_na=False, na_values=[""])
ea = pd.read_csv(OUT_DIR + "experiment_assignments.csv", keep_default_na=False, na_values=[""])
sess = pd.read_csv(OUT_DIR + "sessions.csv", keep_default_na=False, na_values=[""])
se = pd.read_csv(OUT_DIR + "stories_events.csv", keep_default_na=False, na_values=[""])
fe = pd.read_csv(OUT_DIR + "funnel_events.csv", keep_default_na=False, na_values=[""])
ei = pd.read_csv(OUT_DIR + "explore_impressions.csv", keep_default_na=False, na_values=[""])
cp = pd.read_csv(OUT_DIR + "creator_profile.csv", keep_default_na=False, na_values=[""])

failures = []


def check(name, actual, expected, tol=0.05):
    ok = abs(actual - expected) <= tol
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}: {actual:.2f} (expected {expected})")
    if not ok:
        failures.append(name)


# Part 1: funnel
stage_counts = fe.groupby("stage")["user_id"].nunique()
n_signup = stage_counts["signup"]
check("Funnel Signup users", n_signup, 50000, 0)
check("Funnel Signup->First Post drop-off %", 100 * (1 - stage_counts["first_post"] / n_signup), 64.3)
check("Funnel First Post->First Follow drop-off %", 100 * (1 - stage_counts["first_follow"] / stage_counts["first_post"]), 35.3)
check("Funnel First Follow->DAU drop-off %", 100 * (1 - stage_counts["dau"] / stage_counts["first_follow"]), 52.1)

# reached_at must agree with the user's signup date + days_since_signup
m = fe.merge(users[["user_id", "account_created_at"]], on="user_id")
calc_days = (pd.to_datetime(m["reached_at"]).dt.normalize() - pd.to_datetime(m["account_created_at"])).dt.days
check("reached_at consistent with days_since_signup (% rows within 1 day)", 100 * ((calc_days - m["days_since_signup"]).abs() <= 1).mean(), 100, 0.5)

# Part 2: A/B test (SRM-flagged rows excluded)
check("Flagged (SRM) users excluded", int(ea["affected_by_srm_bug"].sum()), 379, 0)
ea_clean = ea[~ea["affected_by_srm_bug"]]
m = sess.merge(ea_clean[["user_id", "variant"]], on="user_id")
t = m.groupby("variant")["session_duration_sec"].mean() / 60
check("Time spent control (min)", t["control"], 33.42, 0.005)
check("Time spent treatment (min)", t["treatment"], 34.07, 0.005)
check("Time spent lift %", 100 * (t["treatment"] / t["control"] - 1), 1.9)

posts = se[se["event_type"] == "post"].merge(ea_clean, on="user_id")
rate = 100 * posts.groupby("variant")["user_id"].nunique() / ea_clean.groupby("variant")["user_id"].nunique()
check("Stories posting rate control %", rate["control"], 25.48, 0.005)
check("Stories posting rate treatment %", rate["treatment"], 29.60, 0.005)
check("Stories posting lift %", 100 * (rate["treatment"] / rate["control"] - 1), 16.2)

seg = ea_clean.assign(posted=ea_clean["user_id"].isin(posts["user_id"])).groupby(["had_posted_pre_test", "variant"])["posted"].mean().unstack()
check("Posting lift, never-posted segment %", 100 * (seg.loc[False, "treatment"] / seg.loc[False, "control"] - 1), 48.4)
check("Posting lift, prior-poster segment %", 100 * (seg.loc[True, "treatment"] / seg.loc[True, "control"] - 1), 4.3)

# Part 3: Discovery equity
ei["clicked"] = ei["clicked"].astype(str).str.lower().eq("true")
ctr = 100 * ei.groupby("variant")["clicked"].mean()
check("Discovery CTR control %", ctr["A_control"], 5.16, 0.005)
check("Discovery CTR treatment %", ctr["B_treatment"], 7.12, 0.005)

clicked = ei[ei["clicked"]].merge(cp[["creator_id", "is_new_creator"]], on="creator_id")
share = 100 * clicked.groupby("variant")["is_new_creator"].mean()
check("New/small creator click share control %", share["A_control"], 9.0)
check("New/small creator click share treatment %", share["B_treatment"], 30.7)
check("New/small creator click share lift %", 100 * (share["B_treatment"] / share["A_control"] - 1), 243.2, 0.1)

div = ei.groupby(["variant", "user_id"])["cluster_category"].nunique().groupby("variant").mean()
check("Avg distinct categories/user control", div["A_control"], 6.35, 0.005)
check("Avg distinct categories/user treatment", div["B_treatment"], 1.98, 0.005)

print()
if failures:
    print(f"VALIDATION FAILED on {len(failures)} check(s): {failures}")
    sys.exit(1)
print("All validation checks passed. /data holds the clean working dataset.")
