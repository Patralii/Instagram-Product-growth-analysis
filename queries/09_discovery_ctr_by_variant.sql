-- ============================================================================
-- 09_discovery_ctr_by_variant.sql
-- ============================================================================
-- QUESTION: Did Interest-Based Clusters (treatment) get a higher CTR than
--           the flat, popularity-ranked feed (control)?
-- WHY IT MATTERS: Part 3's primary metric -- the most basic test of
--           whether clustering helped people find things they wanted.
-- APPROACH: clicks / impressions, by variant.
-- ============================================================================

SELECT
    variant,
    COUNT(*) AS n_impressions,
    SUM(CASE WHEN clicked THEN 1 ELSE 0 END) AS n_clicks,
    ROUND(100.0 * AVG(CASE WHEN clicked THEN 1 ELSE 0 END), 2) AS ctr_pct
FROM explore_impressions
GROUP BY variant
ORDER BY variant;
