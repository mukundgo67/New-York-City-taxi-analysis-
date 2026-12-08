USE WarmupDb
GO

CREATE TABLE dbo.stg_trip_messy (
row_id int IDENTITY(1,1),   -- lets you point at one exact row later
trip_id varchar(50),
pickup_ts varchar(50),
dropoff_ts varchar(50),
pu_zone varchar(50),
do_zone varchar(50),
fare varchar(50),
tip varchar(50),
pay_type varchar(50)
);
GO

--inserting into staging table
INSERT INTO dbo.stg_trip_messy
(trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type) VALUES
('101', '2024-03-01 08:05:00', '2024-03-01 08:20:00', '1', '2', '14.50', '3.00', '1'),  -- good row
('102', '2024-03-01 09:00:00', '2024-03-01 09:20:00', '1', '3', 'abc',   '2.00', '1'),  -- non-numeric fare
('103', '2024-03-01 10:00:00', '2024-03-01 10:15:00', '2', '3', '',      '1.00', '1'),  -- empty fare
('104', '2024-03-01 11:00:00', '2024-03-01 11:10:00', '3', '1', '-4.00', '0.00', '2'),  -- negative fare
('105', '2024-03-02 09:40:00', '2024-03-02 09:15:00', '2', '4', '19.00', '2.00', '1'),  -- dropoff before pickup
('106', '2024-02-30 10:00:00', '2024-02-30 10:20:00', '1', '2', '12.00', '2.00', '1'),  -- impossible date
('107', '2024-03-01 08:05:00', '2024-03-01 08:20:00', '1', '2', '14.50', '3.00', '1'),  -- duplicated row from trip_id='101'
('108', '2024-03-02 11:20:00', '2024-03-02 11:00:00', '2', '3', 'twenty','0.00','2');	-- dropoff before pickup and non-numeric fare 
GO

select * from dbo.stg_trip_messy

SELECT TRY_CAST('' AS decimal(8,2)) AS empty_as_decimal;

--insertion of clean rows
INSERT INTO dbo.stg_trip_messy
    (trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type) VALUES
('109', '2024-03-03 08:00:00', '2024-03-03 08:25:00', '1', '2', '18.00', '3.50', '1'),
('110', '2024-03-03 12:30:00', '2024-03-03 12:50:00', '3', '4', '21.75', '0.00', '2'),
('111', '2024-03-04 17:15:00', '2024-03-04 17:55:00', '2', '1', '33.40', '6.00', '1'),
('112', '2024-03-04 22:05:00', '2024-03-04 22:30:00', '4', '3', '26.10', '4.50', '1');

--Converting columns into respective datatype and ranking them before inserting 
WITH typed AS (
    SELECT
        row_id,
        TRY_CAST(NULLIF(trip_id,'') AS INT) AS trip_id,
        TRY_CAST(NULLIF(pickup_ts,'') AS datetime2(0)) AS pickup_ts,
        TRY_CAST(NULLIF(dropoff_ts,'') AS datetime2(0)) AS dropoff_ts,
        TRY_CAST(NULLIF(pu_zone,'') AS int) AS pu_zone,
        TRY_CAST(NULLIF(do_zone,'') AS int) AS do_zone,-- ...the same for dropoff_ts, pu_zone, do_zone, tip, pay_type...
        TRY_CAST(NULLIF(fare, '') AS decimal(8,2)) AS fare,
        TRY_CAST(NULLIF(tip, '') AS decimal(8,2)) AS tip,
        TRY_CAST(NULLIF(pay_type,'') AS tinyint) AS pay_type -- see gotcha below
    FROM dbo.stg_trip_messy
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type ORDER BY row_id) AS rn
    FROM typed
    WHERE trip_id IS NOT NULL
    AND pickup_ts IS NOT NULL
    AND dropoff_ts IS NOT NULL
    AND dropoff_ts > pickup_ts
    AND pu_zone IS NOT NULL 
    AND do_zone IS NOT NULL
    AND fare IS NOT NULL
    AND fare > 0 --fare of exactly 0 is not valid
    AND tip IS NOT NULL
    AND pay_type IN (1,2)-- every rule a clean row must pass
)
INSERT INTO dbo.clean_trip
    (row_id, trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type, tip_pct)
SELECT row_id, trip_id,pickup_ts,dropoff_ts,pu_zone,do_zone,fare, tip, pay_type, tip/ NULLIF(fare, 0)
FROM ranked
WHERE rn = 1;

--presenting the missed entries along with thier reason for failed insert by joining the messy table onto the clean table
SELECT s.row_id, s.trip_id, s.pickup_ts,s.dropoff_ts,s.pu_zone,s.do_zone,s.fare,s.tip,s.pay_type,
c.tip_pct,
       CASE
    WHEN s.fare = ''                         THEN 'empty fare'
    WHEN c.fare IS NULL                      THEN 'non numeric fare'
    WHEN c.pickup_ts IS NULL
      OR c.dropoff_ts IS NULL                THEN 'invalid timestamp'
    WHEN c.trip_id IS NULL
      OR c.pu_zone IS NULL
      OR c.do_zone IS NULL
      OR c.tip IS NULL
      OR c.pay_type IS NULL                  THEN 'invalid or missing value'
    WHEN c.fare <= 0                         THEN 'non-positive fare'
    WHEN c.dropoff_ts <= c.pickup_ts         THEN 'dropoff not after pickup'
    WHEN c.pay_type NOT IN (1, 2)            THEN 'invalid pay type'
    ELSE 'duplicate row'
END AS reject_reason
FROM dbo.stg_trip_messy s
LEFT JOIN dbo.clean_trip c ON c.row_id = s.row_id
WHERE c.row_id IS NULL;


