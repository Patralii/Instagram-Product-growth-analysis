-- ============================================================================
-- schema.sql
-- ============================================================================
-- WHAT: Full data model for the Instagram three-part project --
--       Part 1 (Funnel), Part 2 (Reels A/B Test), Part 3 (Discovery Equity).
-- WHY:  One schema, ten tables, shared across all three analyses -- this is
--       what makes Part 3's "did the experiment's new creators actually get
--       discovered" question answerable with a JOIN instead of a separate
--       disconnected dataset per part.
-- LOAD ORDER: run top to bottom so foreign keys resolve.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- PART 1: FUNNEL TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE users (
    user_id             VARCHAR(20)   PRIMARY KEY,
    account_created_at  TIMESTAMP     NOT NULL,
    country             VARCHAR(2)    NOT NULL,      -- US / CA
    first_post_at       TIMESTAMP,                  -- NULL if user never posted
    first_follow_at     TIMESTAMP                   -- NULL if user never followed anyone
);

-- WHAT: One row per user per funnel stage reached -- a long/tidy table.
-- WHY: A user who never reaches a stage simply has no row for it, which
-- is what makes drop-off computable via plain COUNT().
CREATE TABLE funnel_events (
    event_id             VARCHAR(20)   PRIMARY KEY,
    user_id               VARCHAR(20)   NOT NULL REFERENCES users(user_id),
    stage                  VARCHAR(20)   NOT NULL,     -- signup / first_post / first_follow / dau
    reached_at              TIMESTAMP     NOT NULL,
    days_since_signup        NUMERIC(6,1)  NOT NULL
);

-- ----------------------------------------------------------------------------
-- PART 2: REELS A/B TEST TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE experiment_assignments (
    user_id               VARCHAR(20)   PRIMARY KEY,   -- separate cohort from users, not a FK
    experiment_id          VARCHAR(30)   NOT NULL,
    variant                 VARCHAR(10)   NOT NULL,       -- 'treatment' / 'control'
    assigned_at              TIMESTAMP     NOT NULL,
    bucketing_method          VARCHAR(30)   NOT NULL,
    affected_by_srm_bug        BOOLEAN       NOT NULL,      -- TRUE = exclude from analysis
    had_posted_pre_test         BOOLEAN       NOT NULL,       -- the funnel-linked segment flag
    platform                     VARCHAR(10)   NOT NULL,       -- ios / android
    att_status                    VARCHAR(20)   NOT NULL        -- granted / denied / not_applicable
);

CREATE TABLE sessions (
    session_id               VARCHAR(20)   PRIMARY KEY,
    user_id                    VARCHAR(20)   NOT NULL REFERENCES experiment_assignments(user_id),
    session_start                TIMESTAMP     NOT NULL,
    session_duration_sec          INT           NOT NULL,
    distinct_creators_seen          INT           NOT NULL,
    crashed                           BOOLEAN       NOT NULL,
    p50_feed_latency_ms                INT           NOT NULL
);

-- WHAT: One row per Stories open (consumption) or post (creation).
-- WHY: The single most important table -- separating event_type is what
-- surfaces the headline twist (posting rose while opens stayed flat).
CREATE TABLE stories_events (
    event_id              VARCHAR(20)   PRIMARY KEY,
    user_id                 VARCHAR(20)   NOT NULL REFERENCES experiment_assignments(user_id),
    event_type                VARCHAR(10)   NOT NULL,     -- 'open' / 'post'
    event_at                    TIMESTAMP     NOT NULL,
    preceded_by_reel              BOOLEAN       NOT NULL     -- mechanism check
);

CREATE TABLE feed_impressions (
    impression_id           VARCHAR(20)   PRIMARY KEY,
    user_id                    VARCHAR(20)   NOT NULL REFERENCES experiment_assignments(user_id),
    served_at                     TIMESTAMP     NOT NULL,
    slot_type                       VARCHAR(15)   NOT NULL,   -- 'reel'
    creator_id                        VARCHAR(20)              -- nullable: upstream join can fail
);

CREATE TABLE reel_engagement_events (
    event_id                VARCHAR(20)   PRIMARY KEY,
    impression_id              VARCHAR(20)   NOT NULL REFERENCES feed_impressions(impression_id),
    event_type                    VARCHAR(15)   NOT NULL,    -- like / comment / share / save
    event_at                        TIMESTAMP     NOT NULL
);

-- ----------------------------------------------------------------------------
-- PART 3: DISCOVERY EQUITY TABLES
-- ----------------------------------------------------------------------------

CREATE TABLE category_taxonomy (
    category_id             VARCHAR(10)   PRIMARY KEY,
    category_name              VARCHAR(30)   NOT NULL,
    description                   VARCHAR(100)
);

-- WHAT: is_new_creator is a DERIVED flag: follower_count < 100 OR
-- account_age_days < 30. WHY: this must be recomputed from source columns
-- at query/clean time, never trusted as a stored value -- a stale cached
-- flag silently corrupts the equity metric.
CREATE TABLE creator_profile (
    creator_id               VARCHAR(20)   PRIMARY KEY,
    follower_count               INT           NOT NULL,
    account_age_days                INT           NOT NULL,
    category                          VARCHAR(30)   NOT NULL,
    is_new_creator                      BOOLEAN       NOT NULL
);

-- WHAT: One row per Explore/Search impression -- which variant, which
-- cluster, which creator, whether clicked. WHY: every Part 3 query runs
-- against this table.
CREATE TABLE explore_impressions (
    impression_id             VARCHAR(20)   PRIMARY KEY,
    user_id                      VARCHAR(20)   NOT NULL,    -- separate Discovery-test cohort
    variant                        VARCHAR(15)   NOT NULL,    -- 'A_control' / 'B_treatment'
    cluster_category                  VARCHAR(30),             -- nullable: upstream join can fail
    creator_id                          VARCHAR(20)   NOT NULL REFERENCES creator_profile(creator_id),
    shown_at                              TIMESTAMP     NOT NULL,
    clicked                                 BOOLEAN       NOT NULL
);

-- NOTE: cluster_category stores the category name directly rather than a
-- formal FK to category_taxonomy (keyed on category_id) -- keeps the table
-- queryable without an extra join for the common case.
