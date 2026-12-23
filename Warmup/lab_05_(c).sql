--The highest-fare trip per pickup zone using ROW_NUMBER
WITH ranked AS(
SELECT
f.trip_id,
d.zone_name,
ROW_NUMBER() OVER (PARTITION BY d.zone_number ORDER BY f.fare DESC) AS ranked_fares,
f.fare AS fare
FROM dbo.FactTrip f
JOIN dbo.DimZone d ON d.zone_key = f.pickup_zone_key
)

SELECT * FROM ranked
WHERE ranked_fares = 1
ORDER BY zone_name,ranked_fares