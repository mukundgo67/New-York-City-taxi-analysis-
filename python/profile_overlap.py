from pathlib import Path

import pandas as pd

DATA_DIR = Path(r"D:\taxi_data\raw")
OUT = Path(__file__).parent.parent / "docs" / "profile_overlap.csv"

rows_out = []
for taxi, prefix in (("yellow", "tpep"), ("green", "lpep")):
    for p in sorted(DATA_DIR.glob(f"{taxi}_tripdata_*.parquet")):
        cols = [f"{prefix}_pickup_datetime", f"{prefix}_dropoff_datetime",
                "fare_amount", "trip_distance"]
        df = pd.read_parquet(p, columns=cols)
        pu, do = df[cols[0]], df[cols[1]]
        fare, dist = df["fare_amount"], df["trip_distance"]

        rows_out.append({
            "file": p.name,
            "dropoff_before_pickup": int((do < pu).sum()),
            "dropoff_equals_pickup": int((do == pu).sum()),
            "neg_fare_and_dist_le0": int(((fare < 0) & (dist <= 0)).sum()),
            "neg_fare_and_dist_gt0": int(((fare < 0) & (dist > 0)).sum()),
            "pos_fare_and_dist_le0": int(((fare > 0) & (dist <= 0)).sum()),
            "zero_fare_and_dist_le0": int(((fare == 0) & (dist <= 0)).sum()),
        })
        print(p.name)

result = pd.DataFrame(rows_out)
result.to_csv(OUT, index=False)
print()
print(result.drop(columns="file").sum())