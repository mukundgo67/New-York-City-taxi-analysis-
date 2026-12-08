USE WarmupDb
GO

SELECT 
d.zone_name,
COUNT(*) AS trips_per_zone,
SUM(f.fare) AS total_fare_per_zone
FROM dbo.FactTrip f
JOIN dbo.DimZone d ON d.zone_key= f.pickup_zone_key
GROUP BY ROLLUP(d.zone_name)
ORDER BY GROUPING(d.zone_name), total_fare_per_zone DESC;
