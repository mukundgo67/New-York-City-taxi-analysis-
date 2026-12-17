from pathlib import Path
import pyarrow.parquet as pq
import pandas as pd
import os

path = Path(r"C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_clone\New-York-City-taxi-analysis-\Warmup\yellow_tripdata_2024-01.parquet")
print(path, path.exists())      # the second value should print True

#Step 1: footer, no data loaded
pf = pq.ParquetFile(str(path))
print('number of rows: ', pf.metadata.num_rows)
print('number of row groups:', pf.metadata.num_row_groups)
print(pf.schema_arrow)

#Step 2: loading 5 columns and profiling them
cols = ["tpep_pickup_datetime", "tpep_dropoff_datetime",
        "PULocationID", "DOLocationID", "fare_amount"]

df = pd.read_parquet(path, columns=cols)

print(df.dtypes)
print(df.isna().sum())
print('the earliest pickup time: ',df["tpep_pickup_datetime"].min(), 'the latest pickup time: ', df["tpep_pickup_datetime"].max())
print(df["fare_amount"].describe())

pd.set_option("display.float_format", "{:,.2f}".format)   # no more scientific notation

outside_jan = ~((df["tpep_pickup_datetime"] >= "2024-01-01") & (df["tpep_pickup_datetime"] <  "2024-02-01"))
print("pickups outside January:", outside_jan.sum())
print("fares <= 0:", (df["fare_amount"] <= 0).sum())
print("fares > 200:", (df["fare_amount"] > 200).sum())
print("dropoff before pickup:", (df["tpep_dropoff_datetime"] < df["tpep_pickup_datetime"]).sum())

out_dir = Path(r"C:\Users\DELL PRECISION 3520\Desktop\NYC_taxi_clone\New-York-City-taxi-analysis-\Warmup\yellow_tripdata_2024-01.parquet").parent          # the folder the script is in
sample = df.head(100_000)

csv_path = out_dir / "sample_100k.csv"
pq_path  = out_dir / "sample_100k.parquet"

sample.to_csv(csv_path, index=False)
sample.to_parquet(pq_path, index=False)

csv_size = os.path.getsize(csv_path)
pq_size  = os.path.getsize(pq_path)
print("CSV bytes:    ", csv_size)
print("Parquet bytes:", pq_size)
print("CSV is", round(csv_size / pq_size, 1), "times bigger")