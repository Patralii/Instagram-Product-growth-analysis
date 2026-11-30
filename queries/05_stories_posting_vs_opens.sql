-- ============================================================================
-- 05_stories_posting_vs_opens.sql
-- ============================================================================
-- QUESTION: Did treatment users open Stories less (as assumed) -- and
--           separately, did they POST Stories more or less?
-- WHY IT MATTERS: Treating open/post as two separate metrics rather than
--           one blended "Stories activity" number is what reveals the
--           headline twist -- consumption stayed flat, creation rose.
-- APPROACH: Build one row per test user first (so the denominator is every
--           user, not only users who have that event), then compare:
--             - opens per user  (consumption)
--             - % of users who posted at least once  (creation)
-- EXPECTED: control 134.29 opens / 25.48% posting,
--           treatment 137.10 opens / 29.60% posting.
-- ============================================================================

WITH test_users AS (
    SELECT user_id, variant
    FROM experiment_assignments
    WHERE affected_by_srm_bug = FALSE
),
per_user AS (
    SELECT
        tu.variant,
        tu.user_id,
        SUM(CASE WHEN se.event_type = 'open' THEN 1 ELSE 0 END) AS n_opens,
        MAX(CASE WHEN se.event_type = 'post' THEN 1 ELSE 0 END) AS posted
    FROM test_users tu
    LEFT JOIN stories_events se ON se.user_id = tu.user_id
    GROUP BY tu.variant, tu.user_id
)
SELECT
    variant,
    COUNT(*)                          AS n_users,
    ROUND(AVG(n_opens), 2)            AS opens_per_user,
    ROUND(100.0 * AVG(posted), 2)     AS posting_rate_pct
FROM per_user
GROUP BY variant
ORDER BY variant;
