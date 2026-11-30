-- ============================================================================
-- 11_category_diversity_guardrail.sql
-- ============================================================================
-- QUESTION: Do treatment users see FEWER distinct categories per week
--           than control -- the filter-bubble risk?
-- WHY IT MATTERS: Checks whether the serendipity-injection mitigation is
--           actually working, not just assumed to be working.
-- APPROACH: COUNT(DISTINCT cluster_category) per user, averaged per
--           variant.
-- ============================================================================

WITH per_user_diversity AS (
    SELECT user_id, variant, COUNT(DISTINCT cluster_category) AS distinct_categories_seen
    FROM explore_impressions
    GROUP BY user_id, variant
)
SELECT
    variant,
    ROUND(AVG(distinct_categories_seen), 2) AS avg_distinct_categories_per_user
FROM per_user_diversity
GROUP BY variant
ORDER BY variant;
