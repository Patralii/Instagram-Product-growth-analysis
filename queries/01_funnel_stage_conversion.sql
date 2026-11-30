-- ============================================================================
-- 01_funnel_stage_conversion.sql
-- ============================================================================
-- QUESTION: How many users reach each funnel stage, and what % of the
--           original signup cohort does each stage represent?
-- WHY IT MATTERS: This produces the project's headline number (-64.3% at
--           First Post). Everything downstream depends on establishing
--           where the funnel actually leaks.
-- APPROACH: funnel_events is tidy/long -- COUNT(DISTINCT user_id) per
--           stage, divided by the signup count, gives "% of cohort still
--           present" -- the right denominator for a funnel.
-- ============================================================================

WITH stage_counts AS (
    SELECT stage, COUNT(DISTINCT user_id) AS n_users
    FROM funnel_events
    GROUP BY stage
),
ordered AS (
    SELECT stage, n_users,
        CASE stage
            WHEN 'signup'       THEN 1
            WHEN 'first_post'   THEN 2
            WHEN 'first_follow' THEN 3
            WHEN 'dau'          THEN 4
        END AS stage_order
    FROM stage_counts
)
SELECT
    stage,
    n_users,
    ROUND(100.0 * n_users / FIRST_VALUE(n_users) OVER (ORDER BY stage_order), 1) AS pct_of_signups,
    ROUND(100.0 * (1 - n_users * 1.0 / LAG(n_users) OVER (ORDER BY stage_order)), 1) AS stage_drop_off_pct
FROM ordered
ORDER BY stage_order;
