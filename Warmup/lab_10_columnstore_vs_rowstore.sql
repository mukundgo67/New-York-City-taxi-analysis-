
-- LAB 10: Columnstore vs rowstore, and table partitioning
-- Tables : dbo.big_trip (source), dbo.big_trip_cs (columnstore copy),
--            dbo.big_trip_part (monthly partitioned copy)
-- Format: every step below uses the same header: STEP / Purpose / Notes


-- STEP 1: Build the columnstore copy of big_trip
-- Purpose: Create dbo.big_trip_cs as an exact copy of dbo.big_trip, then
--           convert it to a clustered columnstore index (CCI).
-- Notes : DROP IF EXISTS makes the script re-runnable. SELECT ... INTO
--           creates the copy as a heap, and the CCI then reorganises the whole
--           table into compressed column-wise storage.

USE WarmupDb;
GO

-- Remove any copy left over from a previous run
DROP TABLE IF EXISTS dbo.big_trip_cs;
GO

-- Copy all rows and columns from the rowstore table into a new table
SELECT * INTO dbo.big_trip_cs FROM dbo.big_trip;
GO

-- Convert the copy to clustered columnstore storage
CREATE CLUSTERED COLUMNSTORE INDEX ccix_big_trip_cs ON dbo.big_trip_cs;
GO


-- STEP 2: Compare query performance and storage (rowstore vs columnstore)
-- Purpose : Run the same aggregation on both tables and compare the cost and
--           the space used.
-- Notes : STATISTICS IO reports logical reads; STATISTICS TIME reports CPU
--           and elapsed time (see the Messages tab). Both stay ON for the rest
--           of the session. Columnstore should read fewer pages because it
--           only touches the pu_zone and fare columns and stores them
--           compressed.

-- Turn on I/O and timing output so the two queries can be compared
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

-- Total fare per pickup zone on the rowstore table (baseline)
SELECT pu_zone, SUM(fare) AS total_fare FROM dbo.big_trip    GROUP BY pu_zone;

-- Same query on the columnstore table (compare logical reads and time)
SELECT pu_zone, SUM(fare) AS total_fare FROM dbo.big_trip_cs GROUP BY pu_zone;

-- Space used by the rowstore table (rows, reserved, data, index_size, unused)
EXEC sp_spaceused 'dbo.big_trip';

-- Space used by the columnstore table (compare against the line above)
EXEC sp_spaceused 'dbo.big_trip_cs';



-- STEP 3: Inspect the columnstore row groups
-- Purpose: See how the columnstore index divides the table into row groups.
-- Notes : A row group holds up to about 1 million rows. state_desc shows
--           whether each group is COMPRESSED, or still OPEN/CLOSED in the
--           delta store. total_rows and size_in_bytes show how full and how
--           large each group is.

SELECT row_group_id, state_desc, total_rows, size_in_bytes
FROM sys.dm_db_column_store_row_group_physical_stats
WHERE object_id = OBJECT_ID('dbo.big_trip_cs')
ORDER BY row_group_id;


-- STEP 4: Check partition row counts (initial check)
-- Purpose : Look at how many rows sit in each partition of dbo.big_trip_part.
-- Notes: At this point in the script the partitioned table has not been
--           built yet (it is created in STEPS 5-10), so this returns no rows,
--           or stale results if the table exists from an earlier run. The same
--           query is repeated in STEP 11 after the data is loaded.
--           index_id = 1 is the clustered index, which holds the table data.

SELECT partition_number, rows
FROM sys.partitions
WHERE object_id = OBJECT_ID('dbo.big_trip_part') AND index_id = 1
ORDER BY partition_number;


-- STEP 5: Reset the partitioning objects
-- Purpose: Drop the old table, partition scheme and partition function so the
--           rest of the script can recreate them from scratch.
-- Notes: Drop order matters: table first, then scheme, then function,
--           because each one depends on the next. USE WarmupDb is repeated in
--           case this section is run on its own.

USE WarmupDb;
GO

-- Drop the partitioned table (it depends on the scheme)
DROP TABLE IF EXISTS dbo.big_trip_part;
GO

-- Drop the partition scheme if present (it depends on the function)
IF EXISTS (SELECT 1 FROM sys.partition_schemes   WHERE name = 'ps_trip_month') DROP PARTITION SCHEME   ps_trip_month;

-- Drop the partition function if present
IF EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = 'pf_trip_month') DROP PARTITION FUNCTION pf_trip_month;
GO


-- STEP 6: Create the partition function
-- Purpose: Define the monthly boundaries used to split rows by pickup_ts.
-- Notes : RANGE RIGHT means each boundary value belongs to the partition on
--           its right, so a month starts exactly on its boundary date. 11
--           boundaries create 12 partitions: partition 1 holds everything
--           before 2024-02-01 (January), and partition 12 holds 2024-12-01
--           onward. The parameter type datetime2(0) must match the column.
CREATE PARTITION FUNCTION pf_trip_month (datetime2(0))
AS RANGE RIGHT FOR VALUES
('2024-02-01','2024-03-01','2024-04-01','2024-05-01','2024-06-01','2024-07-01',
 '2024-08-01','2024-09-01','2024-10-01','2024-11-01','2024-12-01');
GO


-- STEP 7: Create the partition scheme
-- Purpose: Map every partition of pf_trip_month to a filegroup.
-- Notes: ALL TO ([PRIMARY]) puts all 12 partitions on the same filegroup.
--           That is fine for a lab; in production, partitions are often
--           spread across filegroups.
CREATE PARTITION SCHEME ps_trip_month
AS PARTITION pf_trip_month ALL TO ([PRIMARY]);
GO


-- STEP 8: Create the partitioned table
-- Purpose : Create dbo.big_trip_part with the same columns as dbo.big_trip,
--           stored on the monthly partition scheme.
-- Notes   : ON ps_trip_month (pickup_ts) makes pickup_ts the partitioning
--           column. Its type (datetime2(0)) matches the partition function.
CREATE TABLE dbo.big_trip_part (
    trip_id   int          NOT NULL,
    pickup_ts datetime2(0) NOT NULL,
    pu_zone   int          NOT NULL,
    fare      decimal(8,2) NOT NULL,
    filler    char(100)    NOT NULL
) ON ps_trip_month (pickup_ts);
GO


-- STEP 9: Create the clustered index on the partition scheme
-- Purpose : Cluster the table on pickup_ts so the data is physically ordered
--           and split into monthly partitions.
-- Notes   : Putting the index ON the same scheme and column keeps it
--           partition-aligned with the table.
CREATE CLUSTERED INDEX cix_big_trip_part ON dbo.big_trip_part (pickup_ts)
ON ps_trip_month (pickup_ts);
GO


-- STEP 10: Load the partitioned table
-- Purpose: Copy all rows from dbo.big_trip into dbo.big_trip_part.
-- Notes : SQL Server routes each row to its monthly partition based on
--           pickup_ts. An explicit column list is used instead of SELECT *.
INSERT INTO dbo.big_trip_part (trip_id, pickup_ts, pu_zone, fare, filler)
SELECT trip_id, pickup_ts, pu_zone, fare, filler FROM dbo.big_trip;
GO

-- STEP 11: Verify rows per partition
-- Purpose : Confirm the data landed in the expected monthly partitions.
-- Notes   : Same query as STEP 4, now run after the load. Expect up to 12
--           partitions; partition 3 should hold March 2024.
SELECT partition_number,rows
FROM sys.partitions
WHERE object_id = OBJECT_ID('dbo.big_trip_part') AND index_id = 1
ORDER BY partition_number;


-- STEP 12: Test E - range filter on the raw partitioning column
-- Purpose : Count March 2024 trips using a plain range on pickup_ts.
-- Notes   : A range on the bare column is sargable, so SQL Server can skip
--           the other partitions (partition elimination). In the actual
--           execution plan, check "Actual Partition Count"; expect 1
--           (partition 3).
SELECT COUNT(*) FROM dbo.big_trip_part
WHERE pickup_ts >= '2024-03-01' AND pickup_ts < '2024-04-01';


-- STEP 13: Test F - function wrapped around the partitioning column
-- Purpose : Count March trips using MONTH(pickup_ts) = 3 for comparison.
-- Notes   : Wrapping the column in a function makes the predicate
--           non-sargable, so SQL Server cannot eliminate partitions and
--           scans all of them. Expect "Actual Partition Count" = 12. It
--           would also match March of any year, not just 2024.
SELECT COUNT(*) FROM dbo.big_trip_part
WHERE MONTH(pickup_ts) = 3;


-- STEP 14: Test E2 - range filter with constants cast to the exact type
-- Purpose: Repeat Test E with the date constants explicitly cast to
--           datetime2(0), the same type as the partition function.
-- Notes: Matching types removes any implicit conversion, so partition
--           elimination does not depend on how the optimizer converts the
--           literals. Compare its plan against STEPS 12 and 13.
SELECT COUNT(*) FROM dbo.big_trip_part
WHERE pickup_ts >= CAST('2024-03-01' AS datetime2(0))
  AND pickup_ts <  CAST('2024-04-01' AS datetime2(0));