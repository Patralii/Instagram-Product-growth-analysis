-- ============================================================================
-- 02_funnel_time_to_convert.sql
-- ============================================================================
-- QUESTION: Among users who DO reach each stage, how many days does it
--           typically take, measured from signup?
-- WHY IT MATTERS: Defines the intervention window -- a nudge sent on day
--           10 is too late for most users who were ever going to convert
--           quickly (median is 2.3 days to First Post).
-- APPROACH: PERCENTILE_CONT gives the median directly. Real PostgreSQL
--           syntax (target engine) -- SQLite fallback included below.
-- ============================================================================

SELECT
    stage,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_since_signup) AS median_days,
    ROUND(AVG(days_since_signup), 1) AS mean_days,
    COUNT(*) AS n_users
FROM funnel_events
WHERE stage != 'signup'
GROUP BY stage
ORDER BY CASE stage WHEN 'first_post' THEN 1 WHEN 'first_follow' THEN 2 WHEN 'dau' THEN 3 END;

-- ----------------------------------------------------------------------------
-- SQLite-compatible equivalent (local testing only -- SQLite has no
-- percentile function; PostgreSQL's PERCENTILE_CONT above is the real,
-- intended version)
-- ----------------------------------------------------------------------------
WITH ranked AS (
    SELECT stage, days_since_signup,
        ROW_NUMBER() OVER (PARTITION BY stage ORDER BY days_since_signup) AS rn,
        COUNT(*) OVER (PARTITION BY stage) AS cnt
    FROM funnel_events
    WHERE stage != 'signup'
)
SELECT stage, AVG(days_since_signup) AS median_days_approx
FROM ranked
WHERE rn IN (CAST((cnt+1)/2 AS INT), CAST((cnt+2)/2 AS INT))
GROUP BY stage;
