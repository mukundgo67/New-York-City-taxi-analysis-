--The highest-fare trip per pickup zone using CROSS APPLY
SELECT d.zone_name, t.trip_id, t.fare
FROM dbo.DimZone d
CROSS APPLY (
    SELECT TOP (1) f.trip_id, f.fare
    FROM dbo.FactTrip f
    WHERE f.pickup_zone_key = d.zone_key            -- tie the subquery to the current zone D
    ORDER BY f.fare DESC             -- which trip counts as "best"?
) t
ORDER BY d.zone_name;