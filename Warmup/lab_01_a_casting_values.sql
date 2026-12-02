USE WarmupDb
GO
--Adding numbers of decimal datatype
SELECT CASE
WHEN CAST(0.1 AS DECIMAL(5,3)) + CAST(0.2 AS DECIMAL(5,3)) = CAST(0.3 AS DECIMAL(5,3))
THEN 'equal' ELSE 'not equal'
END AS decimal_result;


--Adding numbers of float datatype
SELECT CASE
WHEN CAST(0.1 AS FLOAT) + CAST(0.2 AS FLOAT) = CAST(0.3 AS FLOAT)
THEN 'equal' ELSE 'not equal'
END AS float_result;

--as the decimal result accurately adds the values we choose to cast them as decimals to preserve the correctness and also be mindful of
--storage implications