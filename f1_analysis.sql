USE F1;
GO

-- Q1: Who are the top 10 drivers by career wins?
SELECT TOP 10
    d.forename + ' ' + d.surname AS driver,
    COUNT(*) AS wins
FROM results_clean r
JOIN drivers d 
ON r.driverId = d.driverId
WHERE r.positionOrder = 1
GROUP BY d.forename, d.surname
ORDER BY wins DESC;


-- Q2: How many races were held each season?

select year,count(*) as total_races
from races
group by year
order by year;


-- Q3: Which 10 constructors have scored the most points all time?

select TOP 10 
c.name as Constructor,
Round(sum(r.points),1) as total_points
from results_clean as r
join constructors as c
on r.constructorId = c.constructorId
group by c.name
ORDER BY total_points DESC;



-- Q4: Which nationalities have won the most races?
select d.nationality,COUNT(*) as Wins 
from results_clean as r
join drivers as d
on r.driverId = d.driverId
where r.positionOrder=1
group by d.nationality
order by Wins  desc;

-- Q5: Which drivers have won more races than the average winner?

select d.forename + ' ' + d.surname as driver, count(*) as total_wins
from results_clean as r 
join drivers as d
on r.driverId = d.driverId
where r.positionOrder=1
group by d.driverId,d.forename,d.surname
having count(*) > 
(

select avg(cast(wins as float)) as  avg_wins from     
(
select count(*)  as wins
from results_clean
where positionOrder=1
group by driverId
) as t
)
order by total_wins desc;



-- Q6: Races where the winner started outside the top 5

select r.year,r.name AS Race,d.forename + ' ' + d.surname as driver,c.grid
from results_clean as c
join races as r
on c.raceId = r.raceId
join drivers as d
on c.driverId = d.driverId
where c.grid > 5 AND c.positionOrder = 1         
order by c.grid desc,r.year;


-- Q6b: Share of all races won by a driver starting outside the top 5
SELECT
    COUNT(*) AS wins_from_outside_top5,
    (SELECT COUNT(*) FROM results_clean WHERE positionOrder = 1) AS total_races,
    CAST(ROUND(100.0 * COUNT(*) /
        (SELECT COUNT(*) FROM results_clean WHERE positionOrder = 1), 1) AS decimal(5,1)) AS pct
FROM results_clean
WHERE positionOrder = 1
  AND grid > 5;






-- Q7: Which constructors have won a race but never started from grid position 1?
-- Note: grid = 1 approximates pole; early-era data and Indy 500 rounds can distort this.
select c.constructorId as Id,c.name as team_name,count(*) as wins
from constructors as c
join results_clean as r
on c.constructorId = r.constructorId
where r.positionOrder = 1 
and r.constructorId not in 
(select constructorId from results_clean where grid = 1)
group by c.name,c.constructorId
order by wins desc;

-- Q9: Pole-to-win conversion rate by decade
-- Of all drivers who started from grid = 1, what % won the race?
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



-- Q10: Which constructors fail to finish races most often?
-- DNF = any status other than 'Finished' or a lapped finish ('+1 Lap', etc.)
-- Only teams with 200+ entries, so tiny teams don't distort the ranking
WITH constructor_stats AS (
    SELECT
        c.name AS constructor,
        COUNT(*) AS total_entries,
        SUM(CASE WHEN s.status <> 'Finished' AND s.status NOT LIKE '+%' THEN 1 ELSE 0 END) AS dnfs
    FROM results_clean r
    JOIN status s ON r.statusId = s.statusId
    JOIN constructors c ON r.constructorId = c.constructorId
    GROUP BY c.constructorId, c.name
)
SELECT
    constructor,
    total_entries,
    dnfs,
    CAST(ROUND(100.0 * dnfs / total_entries, 1) AS DECIMAL(5,1)) AS dnf_rate
FROM constructor_stats
WHERE total_entries >= 200
ORDER BY dnf_rate DESC;

-- Q10b: What are the most common reasons for not finishing?
SELECT TOP 10
    s.status,
    COUNT(*) AS occurrences
FROM results_clean as r
JOIN status as  s 
ON r.statusId = s.statusId
WHERE s.status <> 'Finished' AND s.status NOT LIKE '+%'
GROUP BY s.status
ORDER BY occurrences DESC;

