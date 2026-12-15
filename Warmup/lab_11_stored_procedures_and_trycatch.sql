USE WarmupDb;
GO

--Creating Auditing table
CREATE TABLE dbo.load_audit (
load_id int IDENTITY(1,1) NOT NULL PRIMARY KEY,
source_file varchar(260) NOT NULL,
started_at datetime2(3) NOT NULL,
finished_at datetime2(3) NULL,
rows_loaded int NULL,
status varchar(20) NOT NULL,   -- started / success / failed
error_message nvarchar(4000) NULL
);
GO

--Creating a stored procedure to load data into the table
CREATE OR ALTER PROCEDURE dbo.usp_load_mini
@file_name varchar(260), -- full path, e.g. 'C:\warmup\mini_trip.csv'
@batch_id  int = 1
AS
BEGIN

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @audit_id int, @rows int, @sql nvarchar(max);

-- Written OUTSIDE the transaction so it survives a rollback
INSERT INTO dbo.load_audit (source_file, started_at, status)
VALUES (@file_name, SYSDATETIME(), 'started');
SET @audit_id = SCOPE_IDENTITY();

BEGIN TRY
BEGIN TRAN;

-- 1. remove what an earlier load of this file put in
DELETE FROM dbo.stg_mini_trip WHERE source_file = @file_name;

-- 2. land the file (BULK INSERT needs a literal path, hence dynamic SQL)
TRUNCATE TABLE dbo.stg_mini_trip_raw;
SET @sql = N'BULK INSERT dbo.stg_mini_trip_raw FROM '''
+ REPLACE(@file_name, '''', '''''')
+ N''' WITH (FORMAT = ''CSV'', FIRSTROW = 2);';
EXEC sys.sp_executesql @sql;

-- 3. copy into staging with the load metadata
INSERT INTO dbo.stg_mini_trip
(trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type,
source_file, load_batch_id, loaded_at)

SELECT trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type,
@file_name, @batch_id, SYSDATETIME()
FROM dbo.stg_mini_trip_raw;
SET @rows = @@ROWCOUNT;

UPDATE dbo.load_audit
SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'success'
WHERE load_id = @audit_id;

COMMIT;

END TRY

BEGIN CATCH
IF XACT_STATE() <> 0 
ROLLBACK;

UPDATE dbo.load_audit
SET finished_at = SYSDATETIME(), rows_loaded = 0,
status = 'failed', error_message = ERROR_MESSAGE()
WHERE load_id = @audit_id;

THROW;-- re-raise the original error to the caller

END CATCH
END;

GO

-- 1. Rerun the good file: should still end at 15, not 30
EXEC dbo.usp_load_mini
@file_name = 'C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_warmup\mini_trip.csv';
SELECT COUNT(*) FROM dbo.stg_mini_trip;
	
-- 2. A file that doesn't exist
EXEC dbo.usp_load_mini
@file_name = 'C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_warmup\nope.csv';
SELECT COUNT(*) FROM dbo.stg_mini_trip;

-- 3. A file with a bad row (see below)
EXEC dbo.usp_load_mini
@file_name = 'C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_warmup\mini_trip_bad.csv';
SELECT COUNT(*) FROM dbo.stg_mini_trip;

-- 4. The audit trail
SELECT * FROM dbo.load_audit 
ORDER BY load_id;