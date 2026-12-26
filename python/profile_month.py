from pathlib import Path

import pandas as pd

DATA_DIR = Path(r"D:\taxi_data\raw")
OUT = Path(__file__).parent.parent / "docs" / "profile_by_month.csv"

rows_out = []
for taxi, prefix in (("yellow", "tpep"), ("green", "lpep")):
    for p in sorted(DATA_DIR.glob(f"{taxi}_tripdata_*.parquet")):
        year, month = int(p.stem[-7:-3]), int(p.stem[-2:])
        cols = [f"{prefix}_pickup_datetime", f"{prefix}_dropoff_datetime",
                "fare_amount", "trip_distance", "passenger_count"]
        df = pd.read_parquet(p, columns=cols)
        pu, do = df[cols[0]], df[cols[1]]

        start = pd.Timestamp(year, month, 1)
        end = start + pd.offsets.MonthBegin(1)      # first day of the next month

        rows_out.append({
            "file": p.name,
            "rows": len(df),
            "pickup_outside_month": int(((pu < start) | (pu >= end)).sum()),
            "dropoff_not_after_pickup": int((do <= pu).sum()),
            "fare_negative": int((df["fare_amount"] < 0).sum()),
            "fare_zero": int((df["fare_amount"] == 0).sum()),
            "fare_over_200": int((df["fare_amount"] > 200).sum()),
            "distance_zero_or_less": int((df["trip_distance"] <= 0).sum()),
            "passenger_null": int(df["passenger_count"].isna().sum()),
            "passenger_zero": int((df["passenger_count"] == 0).sum()),
        })
        print(p.name, rows_out[-1]["rows"])

result = pd.DataFrame(rows_out)
result.to_csv(OUT, index=False)
print()
print(result.drop(columns="file").sum())