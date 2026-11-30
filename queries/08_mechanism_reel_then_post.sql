-- ============================================================================
-- 08_mechanism_reel_then_post.sql
-- ============================================================================
-- QUESTION: When someone posts a Story, how often did they watch a Reel
--           right before it, in the same session -- and more so in
--           treatment than control?
-- WHY IT MATTERS: The closest thing to direct evidence for the
--           "inspiration" mechanism, not just a correlation.
-- APPROACH: Aggregate the preceded_by_reel flag by variant.
-- NOTE: In this simulated dataset the flag is 73.6% in treatment and 0.0%
--           in control. A real control group would not be exactly zero, so
--           treat this as a design check of the simulation, not as evidence
--           of effect size.
-- ============================================================================

SELECT
    ea.variant,
    COUNT(*) AS n_posts,
    ROUND(100.0 * AVG(CASE WHEN se.preceded_by_reel THEN 1 ELSE 0 END), 1) AS pct_posts_preceded_by_reel
FROM stories_events se
JOIN experiment_assignments ea ON se.user_id = ea.user_id
WHERE se.event_type = 'post' AND ea.affected_by_srm_bug = FALSE
GROUP BY ea.variant;
