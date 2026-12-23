USE WarmupDb;
GO

-- Good rows: proper types, safe to analyze
CREATE TABLE dbo.clean_trip (
row_id int NOT NULL PRIMARY KEY,   -- points back to stg_trip_messy
trip_id int NOT NULL,
pickup_ts datetime2(0) NOT NULL,
dropoff_ts datetime2(0) NOT NULL,
pu_zone int NOT NULL,
do_zone int NOT NULL,
fare decimal(8,2) NOT NULL,
tip decimal(8,2)  NOT NULL,
pay_type tinyint NOT NULL,
tip_pct decimal(9,4) NULL -- tip / NULLIF(fare, 0)
);
GO

-- Bad rows: keep exactly what arrived, plus why it was rejected
CREATE TABLE dbo.reject_trip (
row_id int NOT NULL,            -- points back to stg_trip_messy
trip_id varchar(50) NULL,
pickup_ts varchar(50) NULL,
dropoff_ts varchar(50) NULL,
pu_zone varchar(50) NULL,
do_zone varchar(50) NULL,
fare varchar(50) NULL,
tip varchar(50) NULL,
pay_type varchar(50) NULL,
reject_reason varchar(100) NOT NULL
);
GO

INSERT INTO dbo.reject_trip
    (row_id, trip_id, pickup_ts, dropoff_ts, pu_zone, do_zone, fare, tip, pay_type, reject_reason)
VALUES
(2, '102', '2024-03-01 09:00:00', '2024-03-01 09:20:00', '1', '3', 'abc',    '2.00', '1', 'non numeric fare'),
(3, '103', '2024-03-01 10:00:00', '2024-03-01 10:15:00', '2', '3', '',       '1.00', '1', 'empty fare'),
(4, '104', '2024-03-01 11:00:00', '2024-03-01 11:10:00', '3', '1', '-4.00',  '0.00', '2', 'negative fare'),
(5, '105', '2024-03-02 09:40:00', '2024-03-02 09:15:00', '2', '4', '19.00',  '2.00', '1', 'dropoff before pickup'),
(6, '106', '2024-02-30 10:00:00', '2024-02-30 10:20:00', '1', '2', '12.00',  '2.00', '1', 'impossible date'),
(7, '107', '2024-03-01 08:05:00', '2024-03-01 08:20:00', '1', '2', '14.50',  '3.00', '1', 'duplicated row from trip_id=101'),
(8, '108', '2024-03-02 11:20:00', '2024-03-02 11:00:00', '2', '3', 'twenty', '0.00', '2', 'dropoff before pickup and non-numeric fare');
GO