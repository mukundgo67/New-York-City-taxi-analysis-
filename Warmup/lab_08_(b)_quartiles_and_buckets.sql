--TASK 2: quartile values
USE WarmupDb;
GO

WITH q AS (
SELECT DISTINCT
PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY fare) OVER () AS q1,
PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY fare) OVER () AS q3
FROM dbo.mini_trip_outliers
)
SELECT 
t.trip_id,
t.fare,
(q3 + 1.5 * (q3 - q1)) AS fence_value, --standard formula to calculate the limit of outlier values
CASE WHEN t.fare > q3 + 1.5 * (q3 - q1) THEN 'outlier' ELSE 'ok' END AS fare_flag 
FROM dbo.mini_trip_outliers t
CROSS JOIN q
ORDER BY t.fare DESC;


--Task 3: bucketed values
SELECT 
b.fare_bucket,
COUNT(b.fare_bucket) trips_per_bucket, -- number of trips in the bucket
MIN(b.fare) AS min_fare,
MAX(b.fare) AS max_fare
FROM
(
SELECT fare,
NTILE(4) OVER (ORDER BY fare) AS fare_bucket
FROM dbo.mini_trip_outliers
) b

GROUP BY fare_bucket
ORDER BY fare_bucket;

