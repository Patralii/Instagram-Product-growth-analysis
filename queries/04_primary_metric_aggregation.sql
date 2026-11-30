-- ============================================================================
-- 04_primary_metric_aggregation.sql
-- ============================================================================
-- QUESTION: Did treatment users spend more time in the app per day?
-- WHY IT MATTERS: The metric the experiment was powered and pre-
--           registered to detect.
-- APPROACH: Aggregate session_duration_sec per user, average per variant.
--           Always filter SRM-affected rows first.
-- ============================================================================

WITH daily_time AS (
    SELECT s.user_id, ea.variant, s.session_duration_sec / 60.0 AS minutes
    FROM sessions s
    JOIN experiment_assignments ea ON s.user_id = ea.user_id
    WHERE ea.affected_by_srm_bug = FALSE
)
SELECT
    variant,
    COUNT(DISTINCT user_id) AS n_users,
    ROUND(AVG(minutes), 2) AS avg_minutes,
    ROUND(SQRT(AVG(minutes*minutes) - AVG(minutes)*AVG(minutes)), 2) AS stddev_minutes
FROM daily_time
GROUP BY variant;
