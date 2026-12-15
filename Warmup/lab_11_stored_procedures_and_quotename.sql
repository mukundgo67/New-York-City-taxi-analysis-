USE WarmupDb;
GO

--Creating procedure to count number of rows in a table
CREATE OR ALTER PROCEDURE dbo.usp_count_rows
@table  sysname,
@schema sysname = N'dbo'
AS
BEGIN
SET NOCOUNT ON;
DECLARE @sql nvarchar(max) = N'SELECT COUNT(*) AS row_count FROM ' + QUOTENAME(@schema) + N'.' + QUOTENAME(@table) + N';';
EXEC sys.sp_executesql @sql;
END;
GO

--Execution of the procedure with different tables
EXEC dbo.usp_count_rows @table = 'mini_trip';    -- 15
EXEC dbo.usp_count_rows @table = 'DimZone';      -- 5 (your four zones plus Unknown)
EXEC dbo.usp_count_rows @table = 'big_trip';     -- 1000000
EXEC dbo.usp_count_rows @table = 'no_such_table'; -- error: invalid object name


CREATE TABLE dbo.x (a int);

EXEC dbo.usp_count_rows 
@table = 'mini_trip; DROP TABLE dbo.x';   -- should fail

SELECT OBJECT_ID('dbo.x') AS x_still_exists; -- x_still_exists = 1797581442