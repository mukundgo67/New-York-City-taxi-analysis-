--Task 1: grouping the values by both their zones and pay types	
SELECT 
z.zone_name,
f.pay_type,
SUM(f.fare) AS total_fare,
CASE
WHEN GROUPING(z.zone_name) = 0 AND GROUPING(f.pay_type) = 1 THEN 'Zone: ' + z.zone_name -- GROUPING(when zone_is_real)=0 AND GROUPING(pay_type_is_empty)=1 
WHEN GROUPING(z.zone_name) = 1 AND GROUPING(f.pay_type) = 0 THEN 'Pay type: ' + CAST(f.pay_type AS varchar(10)) -- GROUPING(when zone_is_empty)=1 AND GROUPING(pay_type_exists)=0
ELSE 'Grand total'
END AS row_label
FROM dbo.FactTrip f
JOIN dbo.DimZone z ON z.zone_key = f.pickup_zone_key
GROUP BY GROUPING SETS (
(z.zone_name),
(f.pay_type),
()
)
ORDER BY GROUPING(z.zone_name), GROUPING(f.pay_type), total_fare DESC;