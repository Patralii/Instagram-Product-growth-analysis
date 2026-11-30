-- ============================================================================
-- 06_funnel_linked_segment_cut.sql
-- ============================================================================
-- QUESTION: Is the posting lift spread evenly, or concentrated in users
--           who hadn't posted before the test -- the segment the funnel
--           flagged as stuck?
-- WHY IT MATTERS: Connects Part 1 and Part 2 -- changes the recommendation
--           from "ship broadly" to "ship broadly, target the nudge here."
-- APPROACH: Cross variant with had_posted_pre_test, compare posting rate.
-- ============================================================================

SELECT
    ea.variant, ea.had_posted_pre_test,
    COUNT(DISTINCT ea.user_id) AS n_users,
    ROUND(100.0 * COUNT(DISTINCT CASE WHEN se.event_type = 'post' THEN se.user_id END)
        / COUNT(DISTINCT ea.user_id), 2) AS posting_rate_pct
FROM experiment_assignments ea
LEFT JOIN stories_events se ON ea.user_id = se.user_id
WHERE ea.affected_by_srm_bug = FALSE
GROUP BY ea.variant, ea.had_posted_pre_test
ORDER BY ea.had_posted_pre_test, ea.variant;
