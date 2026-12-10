USE WarmupDb
GO
--Task 1: Inserting records and mean and medians

--Creating outliers table for mini_trip
SELECT * INTO dbo.mini_trip_outliers FROM dbo.mini_trip;
SELECT * FROM dbo.mini_trip_outliers

--Inserting absurd records with absurd fares
INSERT INTO dbo.mini_trip_outliers
(trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type) VALUES
(101, '2024-03-08 10:00', '2024-03-08 10:20', 1, 2, 9999.00, 0.00, 1),
(102, '2024-03-08 11:00', '2024-03-08 11:20', 2, 3, 5000.00, 0.00, 1),
(103, '2024-03-09 09:00', '2024-03-09 09:20', 3, 1, 1200.00, 0.00, 2);

--Seeing their mean and median percentiles per pickup zone 
SELECT DISTINCT
pu_zone,
CAST(AVG(fare) OVER (PARTITION BY pu_zone) AS decimal(10,2)) AS mean_fare,
CAST(PERCENTILE_CONT(0.50) WITHIN GROUP(ORDER BY fare) OVER(PARTITION BY pu_zone) AS decimal(10,2)) AS p50,--what value do 50% entries fall under
CAST(PERCENTILE_CONT(0.90) WITHIN GROUP(ORDER BY fare) OVER(PARTITION BY pu_zone) AS decimal(10,2))AS p90,--what value do 90% entries fall under
CAST(PERCENTILE_CONT(0.99) WITHIN GROUP(ORDER BY fare) OVER(PARTITION BY pu_zone) AS decimal(10,2))AS p99 --what value do 99% entries fall under 
FROM dbo.mini_trip_outliers
ORDER BY pu_zone