USE WarmupDb
GO

--Task 2: version 1: PIVOT
SELECT p.zone_name, p.[1] AS pay_1, p.[2] AS pay_2 --reads the data from the pivoted table so no need for a 'src.' identifier rather 'p.'
FROM 
(
SELECT z.zone_name, f.pay_type, f.trip_id --reads from facttrip and dimzone tables 
FROM dbo.FactTrip f
JOIN dbo.DimZone z ON z.zone_key = f.pickup_zone_key
) src
PIVOT (COUNT(trip_id) FOR pay_type IN ([1],[2])) p; --p holds the newly pivtoed table with 3 columns

--Task 3: version 2: Conditional Aggregate
SELECT 
z.zone_name,
COUNT((CASE WHEN f.pay_type = 1 THEN 1 END)) AS pay_1,
COUNT((CASE WHEN f.pay_type=2 THEN 2 END)) AS pay_2
FROM dbo.FactTrip f
JOIN dbo.DimZone z ON z.zone_key = f.pickup_zone_key
GROUP BY z.zone_name;