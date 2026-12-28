USE NycTaxi;
GO

--Creating staging table for yellow taxi data 
CREATE TABLE dbo.stg_yellow_trip ( 
vendor_id smallint,
tpep_pickup_datetime datetime2(0),
tpep_dropoff_datetime datetime2(0),
passenger_count smallint,
trip_distance decimal(12,2),
ratecode_id smallint,
store_and_fwd_flag varchar(1),
pu_location_id smallint,
do_location_id smallint,
payment_type smallint,
fare_amount decimal(12,2),
extra decimal(12,2),
mta_tax decimal(12,2),
tip_amount decimal(12,2),
tolls_amount decimal(12,2),
improvement_surcharge decimal(12,2),
total_amount decimal(12,2),
congestion_surcharge decimal(12,2),
airport_fee decimal(12,2),
cbd_congestion_fee decimal(12,2),
request_source varchar(50),
source_file varchar(260),
load_batch_id int,
loaded_at datetime2(3),
INDEX cci_stg_yellow CLUSTERED COLUMNSTORE
);

--Creating staging tables for green taxi data 
CREATE TABLE dbo.stg_green_trip (
vendor_id smallint,
lpep_pickup_datetime datetime2(0),
lpep_dropoff_datetime datetime2(0),
ratecode_id smallint,
pu_location_id smallint,
do_location_id smallint,
passenger_count smallint,
trip_distance decimal(12,2),
fare_amount decimal(12,2),
extra decimal(12,2),
mta_tax decimal(12,2),
tip_amount decimal(12,2),
tolls_amount decimal(12,2),
ehail_fee decimal(12,2),
improvement_surcharge decimal(12,2),
total_amount decimal(12,2),
payment_type smallint,
trip_type smallint,
congestion_surcharge decimal(12,2),
store_and_fwd_flag varchar(1),
cbd_congestion_fee decimal(12,2),
request_source varchar(50),
source_file varchar(260),
load_batch_id  int,
loaded_at datetime2(3),
INDEX cci_stg_green CLUSTERED COLUMNSTORE
)