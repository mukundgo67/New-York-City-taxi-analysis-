-- 1) Landing table: same shape as the CSV file, nothing extra
CREATE TABLE dbo.stg_mini_trip_raw(
trip_id int NOT NULL,
pickup_ts datetime2(0) NOT NULL,
dropoff_ts datetime2(0) NOT NULL,
pu_zone int NOT NULL,
do_zone int NOT NULL,
fare decimal(8,2) NOT NULL,
tip decimal(8,2) NOT NULL,
pay_type tinyint NOT NULL   -- 1 = card, 2 = cash (invented for this lab)
);

-- 2) Real staging table: same columns plus load metadata
CREATE TABLE dbo.stg_mini_trip (
trip_id int,
pickup_ts datetime2(0),
dropoff_ts datetime2(0),
pu_zone int,
do_zone int,
fare decimal(8,2),
tip decimal(8,2),
pay_type tinyint,
source_file varchar(260),
load_batch_id int,
loaded_at datetime2(3)
);

--bulk insert of raw data into into landing table 
BULK INSERT dbo.stg_mini_trip_raw
FROM 'C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_warmup\mini_trip.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2);

USE WarmupDb;
GO

--Loading of raw data into staging table while truncating data from dbo.stg_mini_trip_raw
INSERT INTO dbo.stg_mini_trip
(trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type,
 source_file, load_batch_id, loaded_at)
SELECT
trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type,
'mini_trip.csv',   -- source_file
1, -- load_batch_id (any number you choose)
SYSDATETIME() -- loaded_at
FROM dbo.stg_mini_trip_raw;
GO

TRUNCATE TABLE dbo.stg_mini_trip_raw; --Truncating the data from the raw table so it can be used again for further inserts
GO
