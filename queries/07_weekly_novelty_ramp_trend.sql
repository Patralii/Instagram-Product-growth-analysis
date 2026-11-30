-- ============================================================================
-- 07_weekly_novelty_ramp_trend.sql
-- ============================================================================
-- QUESTION: Does Reels engagement lift and Stories posting lift behave
--           the same way over 4 weeks, or does one decay while the other
--           builds?
-- WHY IT MATTERS: Reveals whether the posting lift is a durable habit
--           forming or a novelty spike about to vanish.
-- APPROACH: Bucket by test week (days 1-7, 8-14, 15-21, 22-28 from the
--           2026-04-01 start) so every week is a full 7 days. A calendar
--           DATE_TRUNC('week') would split the 28 days into 5 buckets with
--           partial first and last weeks. Denominators are every test user
--           (not only users active that week).
-- EXPECTED: Reels engagement lift decays: +13.9%, +7.4%, +4.6%, +3.6%.
--           Stories posting lift builds then eases but holds: +4.2%,
--           +25.0%, +28.2%, +18.8%.
-- ============================================================================

-- Weekly Reels engagement rate (reel engagement events / reel impressions)
SELECT
    FLOOR((fi.served_at::date - DATE '2026-04-01') / 7.0) + 1 AS test_week,
    ea.variant,
    ROUND(100.0 * COUNT(DISTINCT ree.event_id) / COUNT(DISTINCT fi.impression_id), 2) AS engagement_rate_pct
FROM feed_impressions fi
JOIN experiment_assignments ea ON fi.user_id = ea.user_id
LEFT JOIN reel_engagement_events ree ON fi.impression_id = ree.impression_id
WHERE ea.affected_by_srm_bug = FALSE
GROUP BY 1, 2
ORDER BY 1, 2;

-- Weekly Stories posting rate (% of all test users who posted that week)
WITH test_users AS (
    SELECT user_id, variant
    FROM experiment_assignments
    WHERE affected_by_srm_bug = FALSE
),
n_users AS (
    SELECT variant, COUNT(*) AS n FROM test_users GROUP BY variant
),
posters AS (
    SELECT
        tu.variant,
        FLOOR((se.event_at::date - DATE '2026-04-01') / 7.0) + 1 AS test_week,
        COUNT(DISTINCT se.user_id) AS n_posters
    FROM stories_events se
    JOIN test_users tu ON se.user_id = tu.user_id
    WHERE se.event_type = 'post'
    GROUP BY 1, 2
)
SELECT
    p.test_week,
    p.variant,
    ROUND(100.0 * p.n_posters / n.n, 2) AS posting_rate_pct
FROM posters p
JOIN n_users n ON p.variant = n.variant
ORDER BY 1, 2;
