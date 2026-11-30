-- ============================================================================
-- 10_new_creator_engagement_share.sql
-- ============================================================================
-- QUESTION: Of what got clicked, what share belonged to new/small
--           creators -- and is that share higher in treatment?
-- WHY IT MATTERS: The metric that actually answers the equity question.
--           A CTR win alone doesn't tell you WHO benefited.
-- APPROACH: Join to creator_profile, restrict to clicked rows, compute
--           % new/small per variant.
-- ============================================================================

SELECT
    ei.variant,
    COUNT(*) AS n_clicks,
    ROUND(100.0 * AVG(CASE WHEN cp.is_new_creator THEN 1 ELSE 0 END), 1) AS pct_clicks_to_new_creators
FROM explore_impressions ei
JOIN creator_profile cp ON ei.creator_id = cp.creator_id
WHERE ei.clicked = TRUE
GROUP BY ei.variant
ORDER BY ei.variant;
