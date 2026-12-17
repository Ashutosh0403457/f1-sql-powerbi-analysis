# Formula 1 Analysis (1950-2024): SQL Server + Power BI

## Goal
Analyse 70+ years of Formula 1 data to answer questions about drivers,
constructors, reliability and pit stops, using SQL for the analysis and
Power BI for the visuals.

## Tools
- **SQL Server (SSMS):** data import, cleaning, analysis
- **Power BI:** 3-page dashboard (Overview, Title Battle, Constructors) with a
  custom dark theme and page navigation


## Dataset
Formula 1 World Championship (1950-2024), Kaggle (Ergast-based).
Tables used: `results`, `races`, `drivers`, `constructors`, `status`, `pit_stops`.

## Data cleaning and validation
- Imported the CSVs with the Import Flat File wizard. The wizard guessed some
  column types wrongly and warned about dropped cells, so I re-imported with
  explicit types. Columns containing `\N` were imported as text, so no values
  were lost.
- Created `results_clean` and `pit_stops_clean`, converting `\N` to real NULLs
  with `NULLIF` and `TRY_CAST`. The raw tables are kept unchanged.
- Row counts verified: results 26,759; pit stops 11,371; races 1,125;
  drivers 861; constructors 212; status 139.
- Checks run: 0 duplicate result IDs, 0 races without results, seasons
  covered 1950-2024.
- 211 of the 212 constructors have race results. The one without (Eagle) is
  why the dashboard's Constructors card shows 211.
- `position` is NULL for 10,953 non-finishers, so `positionOrder` is used for
  ranking and `position IS NOT NULL` is used to identify finishers.
- 1,638 results (about 6%) have `grid = 0` (pit lane start or missing grid
  data). They are excluded from grid-based questions.

## SQL techniques used
Joins, GROUP BY / HAVING, subqueries (NOT IN and NOT EXISTS), CTEs, RANK(),
LAG(), running totals with SUM() OVER, percentage-of-total with a window sum,
conditional aggregation with CASE WHEN.

## Key findings

### Drivers and races
1. **All-time wins:** Lewis Hamilton (105), Michael Schumacher (91) and
   Max Verstappen (63) lead the list.
2. **Comebacks are rare but real:** about 11% of races (125 of 1,128 winner
   rows) were won by a driver starting outside the top 5. The biggest was
   John Watson, from 22nd on the grid at Long Beach in 1983.
3. **Pole position has become more valuable:** it converted to a win 28% of
   the time in the 1980s, but 50% or more in the 2000s (50.0%), 2010s (50.5%)
   and 2020s (52.3%). The data shows that the rate rose, not why.
4. **Definitions change answers:** counting retirements as last place makes
   unreliable drivers look like they lost positions. Marc Surer gained +8.3
   places per finished race, versus +5.1 when retirements were included.
5. **Car quality drives results:** the biggest year-on-year points jumps came
   from drivers moving to stronger cars, for example George Russell
   (+246 points) when he joined Mercedes in 2022. The data shows the jump;
   the car change is background knowledge.
6. **2021 title fight:** the lead changed hands late in the season. Hamilton
   led after round 21, and Verstappen finished ahead after Abu Dhabi.

### Constructors and reliability
7. **Reliability improved dramatically:** among drivers who started a race,
   the DNF rate was about 48-50% in the 1950s to 1970s, peaked at 55.9% in
   the 1980s, was 49.8% in the 1990s, then fell to 31.9% in the 2000s, 19.4%
   in the 2010s and 14.3% in the 2020s.
8. **Older teams had the worst reliability:** among teams with 200+ race
   starts, Larrousse (59.5%), March (57.5%) and Minardi (55.1%) had the
   highest DNF rates, and even Team Lotus failed to finish 51.4% of its starts.
9. **Mercedes dominance:** 31-37% of all constructor points in every season
   from 2014 to 2020, roughly three times an average team's share.

### Pit stops (2011-2024)
10. **Pit stops have not got faster:** average pit-lane time was 23.3-23.6
    seconds in 2011-2013, then rose to between 24.2 and 25.4 seconds in every
    season from 2014. The data does not say why.
11. **Fastest teams, 2018-2024:** Red Bull (24.07 s), Mercedes (24.24 s) and
    Ferrari (24.43 s) had the fastest average stops. Among the top 10 teams,
    the gap between first and tenth is under one second.
12. **Faster pit stops go with better finishes:** podium finishers averaged
    23.72 s, points finishers (4th-10th) 24.23 s and drivers outside the points
    24.98 s. This is a correlation: faster teams are quick in the pits and also
    finish higher, so the pit stop alone does not explain the result.

## Dashboard
Three-page Power BI report built on the SQL Server database, using DAX
measures, slicers and a custom dark theme. Figures were reconciled with the
SQL results.

### Overview
![Overview](dashboard/page1_overview.png)

### Title Battle: 2021 (race points only)
![Title Battle](dashboard/page2_title_battle.png)

### Constructors and strategy
![Constructors](dashboard/page3_constructors.png)

## Limitations
- **Sprint points are missing.** Points come from race results only, so
  sprint points (2021 onward) are excluded and some recent totals are lower
  than official standings (for example 2021: 388.5 vs 395.5 for Verstappen).
- **Shared drives.** There are 1,128 rows with `positionOrder = 1` but 1,125
  races, because 3 early races have two winner rows: the 1951 French GP
  (Fangio and Fagioli), the 1956 Argentine GP (Fangio and Musso) and the 1957
  British GP (Moss and Brooks). In each, both drivers have the same grid
  position and a split share of the points, which is the pattern of two
  drivers sharing one car. Win counts therefore credit both drivers, and Q6
  counts the 1951 French GP twice (both started 7th). The effect is 0.3% and
  does not change any conclusion.
- **Renamed teams are separate.** Constructors that changed name (for example
  Force India / Racing Point / Aston Martin, or Renault / Alpine) appear as
  separate teams.
- **Pole approximation.** `grid = 1` is used as pole position, and early
  seasons include Indy 500 rounds, which can distort early-era results.
- **Points systems changed** over time (for example in 2010), so compare
  within a season rather than across eras.
- **DNF definition.** Drivers who never started (Did not qualify, Did not
  prequalify, Withdrew) are excluded from both the DNF count and the
  denominator. A first version counted them as DNFs and overstated the rates,
  for example 61.5% instead of 55.9% for the 1980s. A DNF is any other status
  except "Finished" or a lapped finish, so it still includes disqualifications
  and non-mechanical retirements such as accidents and collisions.
- **Pit stop data starts in 2011.** The recorded time is time in the pit lane
  (about 20-25 seconds), not only the time the car is stationary. Stops of
  60 seconds or more are excluded because they are mostly red-flag or repair
  stops. Pit lane length differs by circuit, so season averages also reflect
  which circuits were on the calendar.

## Files
- `f1_analysis.sql`: setup and validation scripts, then 18 questions each with the question as a comment
-  dashboard/: Power BI file (f1_dashboard.pbix), theme, icons, background image and page screenshots

