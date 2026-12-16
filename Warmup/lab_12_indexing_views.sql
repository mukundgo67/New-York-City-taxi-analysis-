USE WarmupDb;
GO

CREATE OR ALTER VIEW dbo.vw_daily_zone_trips
AS
SELECT 
CAST(pickup_ts AS date) AS trip_date,
pu_zone,
COUNT(*)  AS trips,
SUM(fare) AS total_fare
FROM dbo.big_trip
GROUP BY CAST(pickup_ts AS date), pu_zone;
GO


SET STATISTICS IO ON;
SET STATISTICS TIME ON;


-- Step 1: Non indexed view
-- Q1: total fare per zone for the whole year
SELECT pu_zone, SUM(total_fare) AS year_fare
FROM dbo.vw_daily_zone_trips
GROUP BY pu_zone;

-- Q2: total fare per zone for March
SELECT pu_zone, SUM(total_fare) AS march_fare
FROM dbo.vw_daily_zone_trips
WHERE trip_date >= '2024-03-01' AND trip_date < '2024-04-01'
GROUP BY pu_zone;

--Step 2: the write-cost baseline, before any indexed view exists

BEGIN TRAN;

INSERT INTO dbo.big_trip (trip_id, pickup_ts, pu_zone, fare, filler)
SELECT TOP (1000)
1000000 + ROW_NUMBER() OVER (ORDER BY (SELECT NULL)),
DATEADD(minute, ABS(CHECKSUM(NEWID())) % 525600, '2024-01-01'),
ABS(CHECKSUM(NEWID())) % 260 + 1,
CAST(5 + (ABS(CHECKSUM(NEWID())) % 9000) / 100.0 AS decimal(8,2)),
'x'
FROM sys.all_objects;

ROLLBACK;

--Step 3: Indexed view 
CREATE OR ALTER VIEW dbo.vw_daily_zone_trips_ix
WITH SCHEMABINDING
AS
SELECT 
CAST(pickup_ts AS date) AS trip_date,
pu_zone,
COUNT_BIG(*) AS trips,
SUM(fare) AS total_fare
FROM dbo.big_trip
GROUP BY CAST(pickup_ts AS date), pu_zone;
GO

CREATE UNIQUE CLUSTERED INDEX ucix_vw_daily_zone
ON dbo.vw_daily_zone_trips_ix (trip_date, pu_zone);
GO

--Step 4: the summary table

DROP TABLE IF EXISTS dbo.summary_daily_zone;

SELECT CAST(pickup_ts AS date) AS trip_date,
       pu_zone,
       COUNT(*)  AS trips,
       SUM(fare) AS total_fare
INTO dbo.summary_daily_zone
FROM dbo.big_trip
GROUP BY CAST(pickup_ts AS date), pu_zone;

CREATE UNIQUE CLUSTERED INDEX ucix_summary_daily_zone
ON dbo.summary_daily_zone (trip_date, pu_zone);

--Altering index to tweak the stats
ALTER INDEX ALL ON dbo.big_trip REBUILD

--Altering index to tweak the stats
ALTER INDEX ucix_vw_daily_zone ON dbo.vw_daily_zone_trips_ix REBUILD;

--Query 1 After the rebuild
SELECT pu_zone, SUM(total_fare) AS year_fare
FROM dbo.summary_daily_zone 
GROUP BY pu_zone;

--Query 2 After the rebuild
SELECT pu_zone, SUM(total_fare) AS march_fare
FROM dbo.summary_daily_zone
WHERE trip_date >= '2024-03-01' AND trip_date < '2024-04-01'
GROUP BY pu_zone;

SELECT 
(SELECT SUM(total_fare) FROM dbo.vw_daily_zone_trips) AS plain_view,
(SELECT SUM(total_fare) FROM dbo.vw_daily_zone_trips_ix WITH (NOEXPAND))  AS indexed_view,
(SELECT SUM(total_fare) FROM dbo.summary_daily_zone) AS summary_table;