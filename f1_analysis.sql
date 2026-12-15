/* ============================================================
   FORMULA 1 ANALYSIS (1950-2024) - SQL Server
   Dataset: Kaggle "Formula 1 World Championship (1950 - 2024)"
   Sections:
     0. Setup, cleaning and validation
     1. Joins and aggregation        (Q1-Q4)
     2. Subqueries                   (Q5-Q7b)
     3. CTEs                         (Q8-Q10c)
     4. Window functions             (Q11-Q15)
     5. Pit stop analysis            (Q16-Q18)
   Tip: run one section or one query at a time (highlight, then F5).
   ============================================================ */

USE F1;
GO


/* ============================================================
   0. SETUP, CLEANING AND VALIDATION
   ============================================================ */

-- 0.1 Row counts after import (expected: races 1125, drivers 861,
--     constructors 212, results 26759, pit_stops 11371)
SELECT 'races' AS tbl, COUNT(*) AS total_rows FROM races
UNION ALL SELECT 'drivers',      COUNT(*) FROM drivers
UNION ALL SELECT 'constructors', COUNT(*) FROM constructors
UNION ALL SELECT 'results',      COUNT(*) FROM results
UNION ALL SELECT 'pit_stops',    COUNT(*) FROM pit_stops
UNION ALL SELECT 'qualifying',   COUNT(*) FROM qualifying
UNION ALL SELECT 'status',       COUNT(*) FROM status
UNION ALL SELECT 'circuits',     COUNT(*) FROM circuits;
GO

-- 0.2 Clean copy of results: '\N' text becomes real NULLs, numbers get proper types.
--     The raw table is kept untouched.
DROP TABLE IF EXISTS results_clean;
GO

SELECT
    resultId, raceId, driverId, constructorId, statusId,
    grid,
    positionOrder,
    points,
    TRY_CAST(NULLIF(position, '\N') AS INT)          AS position,
    TRY_CAST(NULLIF(milliseconds, '\N') AS BIGINT)   AS milliseconds,
    TRY_CAST(NULLIF(fastestLapSpeed, '\N') AS FLOAT) AS fastestLapSpeed
INTO results_clean
FROM results;
GO

-- 0.3 Clean copy of pit stops (milliseconds was imported as int, so no NULLIF needed)
DROP TABLE IF EXISTS pit_stops_clean;
GO

SELECT raceId, driverId, stop, lap, milliseconds
INTO pit_stops_clean
FROM pit_stops;
GO

-- 0.4 Validation checks (write these numbers in the README)
-- Expected: 26759 rows and 10953 NULL positions (non-finishers)
SELECT COUNT(*) AS total_rows,
       SUM(CASE WHEN position IS NULL THEN 1 ELSE 0 END) AS null_position
FROM results_clean;

-- Expected: 0 duplicate result IDs
SELECT COUNT(*) - COUNT(DISTINCT resultId) AS duplicate_ids
FROM results_clean;

-- Seasons covered
SELECT MIN(year) AS first_season, MAX(year) AS last_season FROM races;

-- Expected: grid = 0 rows exist (pit lane starts / missing grid data)
SELECT COUNT(*) AS grid_zero_rows FROM results_clean WHERE grid = 0;

-- 0.5 Why are there 1128 "winner" rows but only 1125 races?
--     Run these and record what you find in the README (limitations).
SELECT COUNT(*) AS winner_rows,
       (SELECT COUNT(*) FROM races) AS race_rows
FROM results_clean
WHERE positionOrder = 1;

-- Races with more than one winner row
SELECT raceId, COUNT(*) AS winner_rows
FROM results_clean
WHERE positionOrder = 1
GROUP BY raceId
HAVING COUNT(*) > 1;

-- Races with no results at all
SELECT COUNT(*) AS races_without_results
FROM races ra
WHERE NOT EXISTS (SELECT 1 FROM results_clean r WHERE r.raceId = ra.raceId);
GO


/* ============================================================
   1. JOINS AND AGGREGATION
   ============================================================ */

-- Q1: Who are the top 10 drivers by career wins?
SELECT TOP 10
    d.forename + ' ' + d.surname AS driver,
    COUNT(*) AS wins
FROM results_clean r
JOIN drivers d ON r.driverId = d.driverId
WHERE r.positionOrder = 1
GROUP BY d.driverId, d.forename, d.surname
ORDER BY wins DESC;


-- Q2: How many races were held each season?
SELECT year, COUNT(*) AS total_races
FROM races
GROUP BY year
ORDER BY year;


-- Q3: Which 10 constructors have scored the most points all time?
-- Note: renamed teams (e.g. Force India / Racing Point) appear as separate entries.
SELECT TOP 10
    c.name AS constructor,
    ROUND(SUM(r.points), 1) AS total_points
FROM results_clean r
JOIN constructors c ON r.constructorId = c.constructorId
GROUP BY c.constructorId, c.name
ORDER BY total_points DESC;


-- Q4: Which nationalities have won the most races?
SELECT
    d.nationality,
    COUNT(*) AS wins
FROM results_clean r
JOIN drivers d ON r.driverId = d.driverId
WHERE r.positionOrder = 1
GROUP BY d.nationality
ORDER BY wins DESC;


/* ============================================================
   2. SUBQUERIES
   ============================================================ */

-- Q5: Which drivers have won more races than the average race winner?
-- The inner query counts wins per driver; AVG is taken over those counts.
SELECT
    d.forename + ' ' + d.surname AS driver,
    COUNT(*) AS total_wins
FROM results_clean r
JOIN drivers d ON r.driverId = d.driverId
WHERE r.positionOrder = 1
GROUP BY d.driverId, d.forename, d.surname
HAVING COUNT(*) > (
    SELECT AVG(CAST(wins AS FLOAT))
    FROM (
        SELECT COUNT(*) AS wins
        FROM results_clean
        WHERE positionOrder = 1
        GROUP BY driverId
    ) AS t
)
ORDER BY total_wins DESC;


-- Q6: Which races were won by a driver starting outside the top 5?
-- grid > 5 also excludes grid = 0 (pit lane starts / missing grid data).
SELECT
    r.year,
    r.name AS race,
    d.forename + ' ' + d.surname AS driver,
    c.grid
FROM results_clean c
JOIN races r   ON c.raceId = r.raceId
JOIN drivers d ON c.driverId = d.driverId
WHERE c.positionOrder = 1
  AND c.grid > 5
ORDER BY c.grid DESC, r.year;


-- Q6b: Share of all races won by a driver starting outside the top 5
SELECT
    COUNT(*) AS wins_from_outside_top5,
    (SELECT COUNT(*) FROM results_clean WHERE positionOrder = 1) AS total_races,
    CAST(ROUND(100.0 * COUNT(*) /
        (SELECT COUNT(*) FROM results_clean WHERE positionOrder = 1), 1) AS DECIMAL(5,1)) AS pct
FROM results_clean
WHERE positionOrder = 1
  AND grid > 5;


-- Q7: Which constructors have won a race but never started from grid position 1?
-- Note: grid = 1 approximates pole; early-era data and Indy 500 rounds
-- (counted as World Championship rounds 1950-1960) can distort this.
SELECT
    c.name AS team_name,
    COUNT(*) AS wins
FROM constructors c
JOIN results_clean r ON c.constructorId = r.constructorId
WHERE r.positionOrder = 1
  AND r.constructorId NOT IN (
      SELECT constructorId FROM results_clean WHERE grid = 1
  )
GROUP BY c.constructorId, c.name
ORDER BY wins DESC;


-- Q7b: Same question using NOT EXISTS (safer if the subquery could contain NULLs:
--      NOT IN returns nothing when the subquery has a NULL). Should match Q7.
SELECT
    c.name AS team_name,
    COUNT(*) AS wins
FROM constructors c
JOIN results_clean r ON c.constructorId = r.constructorId
WHERE r.positionOrder = 1
  AND NOT EXISTS (
      SELECT 1
      FROM results_clean r2
      WHERE r2.constructorId = r.constructorId
        AND r2.grid = 1
  )
GROUP BY c.constructorId, c.name
ORDER BY wins DESC;


/* ============================================================
   3. CTEs
   ============================================================ */

-- Q8: Who won the most races in each season?
-- In a year where two drivers share the most wins, both get rank 1 and both rows appear.
WITH driver_wins AS (
    SELECT
        ra.year,
        d.forename + ' ' + d.surname AS driver,
        COUNT(*) AS wins
    FROM results_clean r
    JOIN races ra   ON r.raceId = ra.raceId
    JOIN drivers d  ON r.driverId = d.driverId
    WHERE r.positionOrder = 1
    GROUP BY ra.year, d.driverId, d.forename, d.surname
),
with_ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY year ORDER BY wins DESC) AS win_rank
    FROM driver_wins
)
SELECT year, driver, wins, win_rank
FROM with_ranked
WHERE win_rank = 1
ORDER BY year;


-- Q9: Pole-to-win conversion rate by decade
-- Of all drivers who started from grid = 1, what % won the race?
-- The 2020s row is partial (2020-2024).
WITH pole_starts AS (
    SELECT
        (ra.year / 10) * 10 AS decade,
        COUNT(*) AS pole_starts,
        SUM(CASE WHEN r.positionOrder = 1 THEN 1 ELSE 0 END) AS pole_wins
    FROM results_clean r
    JOIN races ra ON r.raceId = ra.raceId
    WHERE r.grid = 1
    GROUP BY (ra.year / 10) * 10
)
SELECT
    decade,
    pole_starts,
    pole_wins,
    CAST(ROUND(100.0 * pole_wins / pole_starts, 1) AS DECIMAL(5,1)) AS win_pct
FROM pole_starts
ORDER BY decade;


-- Q10: Which constructors fail to finish races most often? (starters only, 200+ starts)
WITH constructor_stats AS (
    SELECT
        c.name AS constructor,
        COUNT(*) AS starters,
        SUM(CASE WHEN s.status <> 'Finished' AND s.status NOT LIKE '+%' THEN 1 ELSE 0 END) AS dnfs
    FROM results_clean r
    JOIN status s       ON r.statusId = s.statusId
    JOIN constructors c ON r.constructorId = c.constructorId
    WHERE s.status NOT IN ('Did not qualify', 'Did not prequalify', 'Withdrew')
    GROUP BY c.constructorId, c.name
)
SELECT
    constructor,
    starters,
    dnfs,
    CAST(ROUND(100.0 * dnfs / starters, 1) AS DECIMAL(5,1)) AS dnf_rate
FROM constructor_stats
WHERE starters >= 200
ORDER BY dnf_rate DESC;


-- Q10b: What are the most common reasons for not finishing?
SELECT TOP 10
    s.status,
    COUNT(*) AS occurrences
FROM results_clean r
JOIN status s ON r.statusId = s.statusId
WHERE s.status <> 'Finished' AND s.status NOT LIKE '+%' AND s.status NOT IN ('Did not qualify', 'Did not prequalify', 'Withdrew')
GROUP BY s.status
ORDER BY occurrences DESC;


-- Q10c: DNF rate by decade, counting only drivers who actually started the race
-- Excludes 'Did not qualify', 'Did not prequalify' and 'Withdrew' (never started).
WITH decade_stats AS (
    SELECT
        (ra.year / 10) * 10 AS decade,
        COUNT(*) AS starters,
        SUM(CASE WHEN s.status <> 'Finished' AND s.status NOT LIKE '+%' THEN 1 ELSE 0 END) AS dnfs
    FROM results_clean r
    JOIN races ra  ON r.raceId = ra.raceId
    JOIN status s  ON r.statusId = s.statusId
    WHERE s.status NOT IN ('Did not qualify', 'Did not prequalify', 'Withdrew')
    GROUP BY (ra.year / 10) * 10
)
SELECT
    decade,
    starters,
    dnfs,
    CAST(ROUND(100.0 * dnfs / starters, 1) AS DECIMAL(5,1)) AS dnf_rate
FROM decade_stats
ORDER BY decade;


/* ============================================================
   4. WINDOW FUNCTIONS
   ============================================================ */

-- Q11: Top 3 drivers by points in each season (RANK within each year)
-- RANK gives tied drivers the same rank (e.g. 2022: Perez and Leclerc both 2nd on 291).
-- Points come from race results only (no sprint points), so recent totals can be
-- slightly below official standings.
WITH driver_season AS (
    SELECT
        ra.year,
        d.forename + ' ' + d.surname AS driver,
        SUM(r.points) AS total_points
    FROM results_clean r
    JOIN races ra   ON r.raceId = ra.raceId
    JOIN drivers d  ON r.driverId = d.driverId
    GROUP BY ra.year, d.driverId, d.forename, d.surname
),
ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY year ORDER BY total_points DESC) AS season_rank
    FROM driver_season
)
SELECT
    year,
    season_rank,
    driver,
    ROUND(total_points, 1) AS total_points
FROM ranked
WHERE season_rank <= 3
ORDER BY year, season_rank;


-- Q12: Which drivers gain the most positions on average from grid to finish?
-- Excludes grid = 0 (pit lane / missing data) and non-finishers (position IS NULL),
-- so retirements don't count as lost positions. Minimum 50 races.
-- Comparison: remove the "position IS NOT NULL" line to see the version where
-- retirements count as last place (different names, e.g. Palmer +6.14 vs Surer +8.29).
SELECT TOP 10
    d.forename + ' ' + d.surname AS driver,
    COUNT(*) AS races,
    CAST(AVG(CAST(r.grid - r.positionOrder AS FLOAT)) AS DECIMAL(5,2)) AS avg_positions_gained
FROM results_clean r
JOIN drivers d ON r.driverId = d.driverId
WHERE r.grid <> 0
  AND r.position IS NOT NULL
GROUP BY d.driverId, d.forename, d.surname
HAVING COUNT(*) >= 50
ORDER BY avg_positions_gained DESC;


-- Q13: Which drivers improved the most in season points vs their previous season?
-- LAG(year) is used so only consecutive seasons are compared.
-- Points are from race results only (no sprint points). 2010 is inflated by the
-- points-system change (win = 25 points instead of 10).
WITH driver_season AS (
    SELECT
        ra.year,
        d.driverId,
        d.forename + ' ' + d.surname AS driver,
        SUM(r.points) AS total_points
    FROM results_clean r
    JOIN races ra   ON r.raceId = ra.raceId
    JOIN drivers d  ON r.driverId = d.driverId
    GROUP BY ra.year, d.driverId, d.forename, d.surname
),
with_prev AS (
    SELECT *,
           LAG(total_points) OVER (PARTITION BY driverId ORDER BY year) AS prev_points,
           LAG(year)         OVER (PARTITION BY driverId ORDER BY year) AS prev_year
    FROM driver_season
)
SELECT TOP 10
    year,
    driver,
    ROUND(prev_points, 1)                AS prev_points,
    ROUND(total_points, 1)               AS total_points,
    ROUND(total_points - prev_points, 1) AS change
FROM with_prev
WHERE prev_points IS NOT NULL
  AND year - prev_year = 1   -- only consecutive seasons
ORDER BY change DESC;


-- Q14: Race-by-race running points total, 2021 title fight (Verstappen vs Hamilton)
-- Final totals (388.5 / 385.5) are below the official 395.5 / 387.5 because
-- sprint points are not in the results table.
SELECT
    ra.round,
    ra.name AS race,
    d.forename + ' ' + d.surname AS driver,
    r.points,
    SUM(r.points) OVER (
        PARTITION BY d.driverId
        ORDER BY ra.round
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM results_clean r
JOIN races ra   ON r.raceId = ra.raceId
JOIN drivers d  ON r.driverId = d.driverId
WHERE ra.year = 2021
  AND d.surname IN ('Verstappen', 'Hamilton')
ORDER BY ra.round, driver;


-- Q15: Share of each season's points scored by each constructor
-- Shows the top-scoring constructor per season, 2014-2020.
WITH constructor_season AS (
    SELECT
        ra.year,
        c.name AS constructor,
        SUM(r.points) AS points
    FROM results_clean r
    JOIN races ra       ON r.raceId = ra.raceId
    JOIN constructors c ON r.constructorId = c.constructorId
    GROUP BY ra.year, c.constructorId, c.name
),
with_share AS (
    SELECT
        year,
        constructor,
        points,
        SUM(points) OVER (PARTITION BY year) AS season_total,
        CAST(ROUND(100.0 * points / SUM(points) OVER (PARTITION BY year), 1) AS DECIMAL(5,1)) AS pct
    FROM constructor_season
),
ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY year ORDER BY pct DESC) AS share_rank
    FROM with_share
)
SELECT
    year,
    constructor,
    ROUND(points, 1)       AS points,
    ROUND(season_total, 1) AS season_total,
    pct
FROM ranked
WHERE share_rank = 1
  AND year BETWEEN 2014 AND 2020
ORDER BY year;


/* ============================================================
   5. PIT STOP ANALYSIS
   Pit stop data only exists from 2011 onward.
   "Pit stop time" here is time spent in the pit lane (about 20-25 s),
   not just the time the car is stationary.
   Stops of 60 s or more are excluded: they are mostly red-flag or
   repair stops and would distort the averages.
   ============================================================ */

-- Q16: How has the average pit stop time changed by season?
SELECT
    ra.year,
    COUNT(*) AS stops,
    CAST(AVG(CAST(p.milliseconds AS FLOAT)) / 1000.0 AS DECIMAL(5,2)) AS avg_pit_seconds
FROM pit_stops_clean p
JOIN races ra ON p.raceId = ra.raceId
WHERE p.milliseconds < 60000
GROUP BY ra.year
ORDER BY ra.year;


-- Q17: Which constructors have the fastest average pit stops, 2018-2024?
-- Pit stops have no constructor column, so join through results_clean
-- (one row per driver per race). Minimum 100 stops.
SELECT TOP 10
    c.name AS constructor,
    COUNT(*) AS stops,
    CAST(AVG(CAST(p.milliseconds AS FLOAT)) / 1000.0 AS DECIMAL(5,2)) AS avg_pit_seconds
FROM pit_stops_clean p
JOIN races ra         ON p.raceId = ra.raceId
JOIN results_clean r  ON p.raceId = r.raceId AND p.driverId = r.driverId
JOIN constructors c   ON r.constructorId = c.constructorId
WHERE ra.year BETWEEN 2018 AND 2024
  AND p.milliseconds < 60000
GROUP BY c.constructorId, c.name
HAVING COUNT(*) >= 100
ORDER BY avg_pit_seconds;


-- Q18: Do drivers who finish higher have faster pit stops? (finishers only, 2011+)
-- Correlation, not causation: faster teams tend to be quick in the pits AND finish higher.
WITH race_pits AS (
    SELECT
        raceId,
        driverId,
        AVG(CAST(milliseconds AS FLOAT)) / 1000.0 AS avg_pit_s
    FROM pit_stops_clean
    WHERE milliseconds < 60000
    GROUP BY raceId, driverId
),
grouped AS (
    SELECT
        CASE
            WHEN r.position <= 3  THEN '1 Podium (1-3)'
            WHEN r.position <= 10 THEN '2 Points zone (4-10)'
            ELSE                       '3 Outside points (11+)'
        END AS finish_group,
        rp.avg_pit_s
    FROM race_pits rp
    JOIN results_clean r ON rp.raceId = r.raceId AND rp.driverId = r.driverId
    WHERE r.position IS NOT NULL
)
SELECT
    finish_group,
    COUNT(*) AS driver_races,
    CAST(AVG(avg_pit_s) AS DECIMAL(5,2)) AS avg_pit_seconds
FROM grouped
GROUP BY finish_group
ORDER BY finish_group;
