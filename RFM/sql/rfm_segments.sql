CREATE OR REPLACE VIEW public.vw_rfm_segments AS
-- ============================================================
-- STEP 1: Calculate raw RFM metrics per customer
-- ============================================================
WITH rfm_base AS (
    SELECT
        "UserId",
        -- Recency: days since last purchase (lower = better)
        CURRENT_DATE - MAX("TransactionTime"::DATE)         AS recency_days,
        -- Frequency: distinct transactions
        COUNT(DISTINCT "TransactionId")                      AS frequency,
        -- Monetary: total spend
        SUM("NumberOfItemsPurchased" * "CostPerItem")        AS monetary
    FROM "Transaction"
    WHERE
        "TransactionTime" IS NOT NULL
        AND "NumberOfItemsPurchased" > 0
        AND "CostPerItem" > 0
    GROUP BY "UserId"
),

-- ============================================================
-- STEP 2: Score R, F, M from 1–5 using NTILE(5)
-- Note: Recency is INVERTED — lower days = higher score (5)
-- ============================================================
rfm_scored AS (
    SELECT
        "UserId",
        recency_days,
        frequency,
        monetary,

        -- R: best (most recent) customers get score 5
        6 - NTILE(5) OVER (ORDER BY recency_days ASC)  AS r_score,

        -- F: most frequent customers get score 5
        NTILE(5) OVER (ORDER BY frequency ASC)          AS f_score,

        -- M: highest spenders get score 5
        NTILE(5) OVER (ORDER BY monetary ASC)           AS m_score
    FROM rfm_base
),

-- ============================================================
-- STEP 3: Concatenate scores into RFM_score string
-- ============================================================
rfm_combined AS (
    SELECT
        "UserId",
        recency_days,
        frequency,
        ROUND(monetary::NUMERIC, 2)                     AS monetary,
        r_score,
        f_score,
        m_score,
        -- Build composite key to match rfm_mapping table
        (r_score::TEXT || f_score::TEXT || m_score::TEXT) AS "RFM_score"
    FROM rfm_scored
)

-- ============================================================
-- ============================================================
-- STEP 4: Join with rfm_mapping to assign Segment labels
-- ============================================================
SELECT
    rc."UserId",
    rc.recency_days,
    rc.frequency,
    rc.monetary,
    rc.r_score,
    rc.f_score,
    rc.m_score,
    rc."RFM_score",
    COALESCE(rm."Segments", 'Unclassified') AS segment  -- Changed "Segment" to "Segments"
FROM rfm_combined rc
LEFT JOIN rfm_mapping rm
    ON rc."RFM_score" = rm."RFM_score"::TEXT
ORDER BY rc.monetary DESC;