USE WarmupDb
GO

SELECT
    DATALENGTH(CAST('2024-03-01 08:05:00' AS datetime))     AS datetime_bytes,
    DATALENGTH(CAST('2024-03-01 08:05:00' AS datetime2(0))) AS datetime2_0_bytes,
    DATALENGTH(CAST(1 AS tinyint))  AS tinyint_bytes,
    DATALENGTH(CAST(1 AS smallint)) AS smallint_bytes,
    DATALENGTH(CAST(1 AS int))      AS int_bytes,
    DATALENGTH(CAST(1 AS bigint))   AS bigint_bytes;