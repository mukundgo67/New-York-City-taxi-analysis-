USE WarmupDb;
GO

DROP TABLE IF EXISTS dbo.daily_trips;
GO
--Importing data into the daily trips table
SELECT d.full_date,
COUNT(*)    AS trips,
SUM(f.fare) AS total_fare
INTO dbo.daily_trips
FROM dbo.FactTrip f
JOIN dbo.DimDate d ON d.date_key = f.date_key
GROUP BY d.full_date;
GO

--Using window functions to calculate 3 day moving avg and the lag of the previous day's trip
WITH base AS (
SELECT 
full_date,
trips,
AVG(CAST(1.0 * trips AS decimal(10,2))) OVER (ORDER BY full_date ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS moving_avg_3,
LAG(trips) OVER (ORDER BY full_date) AS prev_day_trips
FROM dbo.daily_trips
)

SELECT full_date,
trips,
moving_avg_3,
prev_day_trips,
trips - prev_day_trips AS change_vs_prev
FROM base
ORDER BY full_date;
