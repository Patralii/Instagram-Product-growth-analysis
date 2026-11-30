-- ============================================================================
-- 03_srm_bucket_check.sql
-- ============================================================================
-- QUESTION: Did the 50/50 random assignment land at 50/50, and where did
--           the 379 users flagged affected_by_srm_bug come from?
-- WHY IT MATTERS: A sample ratio mismatch (SRM) means randomization broke --
--           treatment and control are no longer comparable. This is the
--           validity gate every other result depends on.
-- APPROACH: Check the split on all rows, on the clean rows, and on the
--           flagged rows alone, then trace the flagged rows to their cause.
-- WHAT THE DATA SHOWS (chi-square goodness-of-fit against 50/50):
--           all 9,000 rows      4,508 control / 4,492 treatment  p = 0.87
--           clean 8,621 rows    4,246 control / 4,375 treatment  p = 0.16
--           flagged 379 rows      262 control /   117 treatment  p < 0.0001
--           The skew is hidden in the total because it sits in a small
--           subgroup, so the check has to be run on the flagged rows too.
-- ============================================================================

-- Run 1: all rows
SELECT variant, COUNT(DISTINCT user_id) AS n_users
FROM experiment_assignments
GROUP BY variant;

-- Run 2: excluding SRM-affected rows
SELECT variant, COUNT(DISTINCT user_id) AS n_users
FROM experiment_assignments
WHERE affected_by_srm_bug = FALSE
GROUP BY variant;

-- Run 3: the flagged rows alone (this is where the mismatch lives)
SELECT variant, COUNT(DISTINCT user_id) AS n_users
FROM experiment_assignments
WHERE affected_by_srm_bug = TRUE
GROUP BY variant;

-- Cause: every flagged row used the fallback bucketing path
SELECT
    bucketing_method, affected_by_srm_bug,
    COUNT(*) AS n_users,
    SUM(CASE WHEN variant = 'control' THEN 1 ELSE 0 END)   AS n_control,
    SUM(CASE WHEN variant = 'treatment' THEN 1 ELSE 0 END) AS n_treatment
FROM experiment_assignments
GROUP BY bucketing_method, affected_by_srm_bug
ORDER BY bucketing_method;

-- Supplementary: the flagged share is similar on every platform / ATT
-- status (4.0% to 5.8%), so the cause is the bucketing path, not ATT.
SELECT
    platform, att_status,
    COUNT(*) AS n_users,
    ROUND(100.0 * AVG(CASE WHEN affected_by_srm_bug THEN 1 ELSE 0 END), 1) AS pct_affected
FROM experiment_assignments
GROUP BY platform, att_status
ORDER BY pct_affected DESC;
