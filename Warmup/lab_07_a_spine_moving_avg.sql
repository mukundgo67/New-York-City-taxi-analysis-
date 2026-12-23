USE WarmupDb
GO

WITH spine AS (
SELECT CAST('2024-03-01' AS date) AS d -- anchor: the first row
UNION ALL
SELECT DATEADD(day, 1, d) -- recursive part: previous row plus one day
FROM spine 
WHERE d < '2024-03-10' -- stop condition (maximum recursion is stopped at 100 by default but for our purposes we only want 10 days)
),

daily AS (
SELECT 
s.d,
COALESCE(t.trips, 0) AS trips,
COALESCE(t.total_fare,0) AS total_fare
FROM spine s
LEFT JOIN dbo.daily_trips t on t.full_date = s.d
)

SELECT 
d,
trips,
AVG(CAST(trips AS DECIMAL(10,3))) OVER (ORDER BY d ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS three_moving_avg
FROM daily
