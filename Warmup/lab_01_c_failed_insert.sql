INSERT INTO dbo.mini_trip(trip_id,pickup_ts,dropoff_ts,pu_zone,
do_zone,fare,tip,pay_type) 
VALUES
(1,'2024-03-10 22:15:00','2024-03-10 22:45:00', 3, 1, 34.54,6.00, 300)

--this insert fails due to the 300 insert into the tinyint column of pay_type which only accomodate values from 0-255