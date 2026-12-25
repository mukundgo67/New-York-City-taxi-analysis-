from collections import defaultdict
from pathlib import Path

import pyarrow.parquet as pq

DATA_DIR = Path(r"D:\taxi_data\raw")

for taxi in ("yellow", "green"):
    # group every file by its exact schema
    groups = defaultdict(list)
    for p in sorted(DATA_DIR.glob(f"{taxi}_tripdata_*.parquet")):
        sig = tuple((f.name, str(f.type)) for f in pq.ParquetFile(p).schema_arrow)
        groups[sig].append(p.name)

    versions = list(groups.items())
    print(f"\n=== {taxi}: distinct schemas across all files ===")
    for i, (sig, files) in enumerate(versions, 1):
        print(f"v{i}: {len(files)} files, {files[0]} to {files[-1]}")

    # side-by-side table, one column per version
    as_dicts = [dict(sig) for sig, _ in versions]
    all_cols = sorted(set().union(*[d.keys() for d in as_dicts]))
    print()
    print(f"{'column':28}", *[f"{'v' + str(i):>14}" for i in range(1, len(versions) + 1)])
    for c in all_cols:
        print(f"{c:28}", *[f"{d.get(c, '-'):>14}" for d in as_dicts])

    # did the column list or the column order change between versions?
    names = [[n for n, _ in sig] for sig, _ in versions]
    print()
    for i in range(1, len(names)):
        print(f"v{i} -> v{i + 1}: same columns: {set(names[i]) == set(names[i - 1])}, "
              f"same order: {names[i] == names[i - 1]}")