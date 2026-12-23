USE WarmupDb;
GO

--Records the statistics from the query's performance
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

DROP TABLE IF EXISTS dbo.big_trip;
GO

--Creating the table
CREATE TABLE dbo.big_trip (
trip_id int NOT NULL,
pickup_ts datetime2(0) NOT NULL,
pu_zone int NOT NULL,
fare decimal(8,2) NOT NULL,
filler char(100) NOT NULL    -- stands in for the many other columns real taxi rows have
);
GO

--Loading the rows into the table
WITH n AS (SELECT TOP (1000000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
FROM sys.all_objects a
CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.big_trip (trip_id, pickup_ts, pu_zone, fare, filler)
SELECT 
n,
DATEADD(minute, (n * 7) % 525600, '2024-01-01'),   -- spread across about a year
(n % 260) + 1, -- zones 1 to 260
5 + (n % 9000) / 100.0, -- fares 5.00 to 94.99
'x'
FROM n;
GO

SELECT COUNT(*) FROM dbo.big_trip;    -- expect 1,000,000

-- Query A: one day's trips (about 2,700 rows)
SELECT trip_id, pickup_ts, fare
FROM dbo.big_trip
WHERE pickup_ts >= '2024-03-15' AND pickup_ts < '2024-03-16';

-- Query B: total fare per zone
SELECT pu_zone, SUM(fare) AS total_fare
FROM dbo.big_trip
GROUP BY pu_zone;

--Clustered Index on pickup_ts
CREATE CLUSTERED INDEX cix_big_trip_pickup ON dbo.big_trip (pickup_ts);

-- Query C: function wrapped around the column
SELECT COUNT(*) FROM dbo.big_trip
WHERE YEAR(pickup_ts) = 2024 AND MONTH(pickup_ts) = 3;

-- Query D: a range on the raw column
SELECT COUNT(*) FROM dbo.big_trip
WHERE pickup_ts >= '2024-03-01' AND pickup_ts < '2024-04-01';

--Covering Index on pu_zone including fare
CREATE NONCLUSTERED INDEX ix_big_trip_zone ON dbo.big_trip (pu_zone) INCLUDE (fare);

