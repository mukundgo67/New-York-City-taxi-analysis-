USE WarmupDb
GO

CREATE TABLE dbo.DimZone (
    zone_key int IDENTITY(1,1) NOT NULL PRIMARY KEY,  -- surrogate key (the fact table will store this)
    zone_number int NOT NULL,                            -- the number from mini_trip (pu_zone / do_zone)
    zone_name varchar(50) NOT NULL,
    borough varchar(50) NOT NULL
);
GO

-- Unknown member first: an identity column refuses explicit values unless you allow it
SET IDENTITY_INSERT dbo.DimZone ON;
INSERT INTO dbo.DimZone (zone_key, zone_number, zone_name, borough)
VALUES (-1, -1, 'Unknown', 'Unknown');
SET IDENTITY_INSERT dbo.DimZone OFF;
GO

-- The four real zones, zone_key is generated automatically (1, 2, 3, 4)
INSERT INTO dbo.DimZone (zone_number, zone_name, borough) VALUES
(1, 'Midtown', 'Manhattan'),
(2, 'Downtown','Manhattan'),
(3, 'Astoria','Queens'),
(4, 'Williamsburg','Brooklyn');
GO

SELECT * FROM dbo.DimZone ORDER BY zone_key;


--Creating DimDate table
CREATE TABLE dbo.DimDate (
date_key int NOT NULL PRIMARY KEY,   -- yyyymmdd
full_date date NOT NULL,
year_num smallint NOT NULL,
month_num tinyint NOT NULL,
day_of_month tinyint NOT NULL,
day_name varchar(10) NOT NULL,
is_weekend bit NOT NULL
);
GO

--Inserting values into DimDate
INSERT INTO dbo.DimDate
(date_key, full_date, year_num, month_num, day_of_month, day_name, is_weekend) VALUES
(20240301, '2024-03-01', 2024, 3,  1, 'Friday',    0),
(20240302, '2024-03-02', 2024, 3,  2, 'Saturday',  1),
(20240303, '2024-03-03', 2024, 3,  3, 'Sunday',    1),
(20240304, '2024-03-04', 2024, 3,  4, 'Monday',    0),
(20240305, '2024-03-05', 2024, 3,  5, 'Tuesday',   0),
(20240306, '2024-03-06', 2024, 3,  6, 'Wednesday', 0),
(20240307, '2024-03-07', 2024, 3,  7, 'Thursday',  0),
(20240308, '2024-03-08', 2024, 3,  8, 'Friday',    0),
(20240309, '2024-03-09', 2024, 3,  9, 'Saturday',  1),
(20240310, '2024-03-10', 2024, 3, 10, 'Sunday',    1);
GO

SELECT * FROM dbo.DimDate ORDER BY full_date


CREATE TABLE dbo.FactTrip (
trip_key int IDENTITY(1,1) NOT NULL PRIMARY KEY,
trip_id int NOT NULL,   -- the source's own id
pickup_zone_key  int NOT NULL FOREIGN KEY REFERENCES dbo.DimZone(zone_key),
dropoff_zone_key int NOT NULL FOREIGN KEY REFERENCES dbo.DimZone(zone_key),
date_key int NOT NULL FOREIGN KEY REFERENCES dbo.DimDate(date_key),
pay_type tinyint NOT NULL,
fare decimal(8,2) NOT NULL,
tip decimal(8,2) NOT NULL
);
GO

INSERT INTO dbo.FactTrip
(trip_id, pickup_zone_key, dropoff_zone_key, date_key, pay_type, fare, tip)
SELECT
m.trip_id,
pz.zone_key, -- surrogate key for the pickup zone
dz.zone_key, -- surrogate key for the dropoff zone
d.date_key,
m.pay_type,
m.fare,
m.tip
FROM dbo.mini_trip m
JOIN dbo.DimZone pz ON pz.zone_number = m.pu_zone
JOIN dbo.DimZone dz ON dz.zone_number = m.do_zone
JOIN dbo.DimDate d  ON d.full_date = CAST(m.pickup_ts AS date);

SELECT pz.zone_name AS pickup_zone,
       dz.zone_name AS dropoff_zone,
       COUNT(*)     AS trips
FROM dbo.FactTrip f
JOIN dbo.DimZone pz ON pz.zone_key = f.pickup_zone_key
JOIN dbo.DimZone dz ON dz.zone_key = f.dropoff_zone_key
GROUP BY pz.zone_name, dz.zone_name
-- add the GROUP BY and ORDER BY yourself

-- 1. Copy the source and add a trip with a zone that doesn't exist
SELECT * INTO dbo.mini_trip_test FROM dbo.mini_trip;

INSERT INTO dbo.mini_trip_test
    (trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type)
VALUES (99, '2024-03-04 09:00', '2024-03-04 09:15', 99, 1, 15.00, 2.00, 1);

-- 2. Empty copy of the fact table (keeps the column types and the identity on trip_key)
SELECT * INTO dbo.FactTrip_test FROM dbo.FactTrip WHERE 1 = 0;

-- 3. Load with LEFT JOINs; unmatched zones fall back to the Unknown key (-1)
INSERT INTO dbo.FactTrip_test
    (trip_id, pickup_zone_key, dropoff_zone_key, date_key, pay_type, fare, tip)
SELECT
    m.trip_id,
    COALESCE(pz.zone_key, -1),
    COALESCE(dz.zone_key, -1),
    d.date_key,
    m.pay_type,
    m.fare,
    m.tip
FROM dbo.mini_trip_test m
LEFT JOIN dbo.DimZone pz ON pz.zone_number = m.pu_zone
LEFT JOIN dbo.DimZone dz ON dz.zone_number = m.do_zone
JOIN dbo.DimDate d       ON d.full_date = CAST(m.pickup_ts AS date);

-- 4. Check: 16 rows, and trip 99 should show pickup_zone_key = -1, dropoff_zone_key = 1
SELECT COUNT(*) AS fact_rows FROM dbo.FactTrip_test;
SELECT * FROM dbo.FactTrip_test WHERE trip_id = 99;

-- 5. Now see what inner joins would have done: expect 15, trip 99 silently gone
SELECT COUNT(*) AS rows_with_inner_joins
FROM dbo.mini_trip_test m
JOIN dbo.DimZone pz ON pz.zone_number = m.pu_zone
JOIN dbo.DimZone dz ON dz.zone_number = m.do_zone
JOIN dbo.DimDate d  ON d.full_date = CAST(m.pickup_ts AS date);

-- 6. Anti-join: list the trips that don't match any pickup zone (expect trip 99)
SELECT m.trip_id, m.pu_zone
FROM dbo.mini_trip_test m
LEFT JOIN dbo.DimZone pz ON pz.zone_number = m.pu_zone
WHERE pz.zone_key IS NULL;

-- 7. Clean up
DROP TABLE dbo.mini_trip_test, dbo.FactTrip_test;