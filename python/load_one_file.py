"""Load one TLC parquet file into its staging table.
Usage: python load_one_file.py D:\\taxi_data\\raw\\yellow_tripdata_2024-01.parquet
"""
import sys
import time
from datetime import datetime
from pathlib import Path

import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
import pyodbc

CONN_STR = (
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=DESKTOP-EFE752A;"            # use the server name you connect to in SSMS
    "DATABASE=NycTaxi;"
    "Trusted_Connection=yes;"
    "TrustServerCertificate=yes"
)
BATCH_SIZE = 100_000

# parquet name (lowercased) -> column name in SQL, only where they differ
RENAME = {
    "vendorid": "vendor_id",
    "ratecodeid": "ratecode_id",
    "pulocationid": "pu_location_id",
    "dolocationid": "do_location_id", #Renames all the columns in the parquet file to match the SQL Server column names. This is necessary because the parquet files may have different naming conventions than the SQL Server tables.  
}
SMALLINTS = {"vendor_id", "passenger_count", "ratecode_id", "pu_location_id",
             "do_location_id", "payment_type", "trip_type"}
DECIMALS = {"trip_distance", "fare_amount", "extra", "mta_tax", "tip_amount",
            "tolls_amount", "ehail_fee", "improvement_surcharge", "total_amount",
            "congestion_surcharge", "airport_fee", "cbd_congestion_fee"}
LOAD_COLUMNS = {"source_file", "load_batch_id", "loaded_at"}


def convert(name, col):
    """Make an Arrow column match its SQL type, then return Python values."""
    if pa.types.is_floating(col.type):
        col = pc.if_else(pc.is_nan(col), pa.scalar(None, col.type), col)  # NaN -> NULL
    if name in SMALLINTS:
        col = col.cast(pa.int16())   # fails loudly on 1.5 or an out-of-range value
    elif name in DECIMALS:
        if pa.types.is_floating(col.type):
            col = pc.round(col, ndigits=2)
        col = col.cast(pa.decimal128(12, 2))
    elif pa.types.is_timestamp(col.type):
        col = col.cast(pa.timestamp("s"), safe=False)   # datetime2(0)
    return col.to_pylist()


def main(path,batch_id):
    file_name = path.name
    if file_name.startswith("yellow"):
        table = "stg_yellow_trip"
    elif file_name.startswith("green"):
        table = "stg_green_trip"
    else:
        sys.exit(f"Not a yellow or green file: {file_name}")

    conn = pyodbc.connect(CONN_STR, autocommit=False)
    cur = conn.cursor()

    # The 'running' row is committed first, so a rollback can't erase it
    cur.execute(
        """INSERT INTO dbo.load_audit
               (load_batch_id, file_name, target_table, load_start_time, load_state)
           OUTPUT INSERTED.audit_id
           VALUES (?, ?, ?, SYSDATETIME(), 'running')""",
        batch_id, file_name, table)
    audit_id = cur.fetchval()
    conn.commit()

    try:
        parquet = pq.ParquetFile(path)
        expected = parquet.metadata.num_rows
        cur.execute("UPDATE dbo.load_audit SET rows_expected = ? WHERE audit_id = ?",
                    expected, audit_id)
        conn.commit()

        # Table column list comes from SQL Server
        cur.execute("""SELECT name FROM sys.columns
                       WHERE object_id = OBJECT_ID(?) ORDER BY column_id""",
                    f"dbo.{table}")
        columns = [r.name for r in cur.fetchall() if r.name not in LOAD_COLUMNS]

        # Map SQL column -> parquet column; never drop a column silently
        source = {RENAME.get(n.lower(), n.lower()): n for n in parquet.schema_arrow.names}
        unknown = set(source) - set(columns)
        if unknown:
            raise ValueError(f"Columns in file but not in {table}: {sorted(unknown)}")

        # Delete and insert share one transaction
        cur.execute(f"DELETE FROM dbo.{table} WHERE source_file = ?", file_name)

        all_columns = columns + ["source_file", "load_batch_id", "loaded_at"]
        insert_sql = (f"INSERT INTO dbo.{table} ({', '.join(all_columns)}) "
                      f"VALUES ({', '.join('?' * len(all_columns))})")
        now = datetime.now()
        loaded_at = now.replace(microsecond=now.microsecond // 1000 * 1000)

        insert_cur = conn.cursor()
        insert_cur.fast_executemany = True
        done = 0
        for batch in parquet.iter_batches(batch_size=BATCH_SIZE):
            n = batch.num_rows
            data = [convert(c, batch.column(source[c])) if c in source else [None] * n
                    for c in columns]
            data += [[file_name] * n, [batch_id] * n, [loaded_at] * n]
            insert_cur.executemany(insert_sql, list(zip(*data)))
            done += n
            print(f"{done:,} / {expected:,}")

        cur.execute(f"SELECT COUNT(*) FROM dbo.{table} WHERE source_file = ?", file_name)
        loaded = cur.fetchval()
        if loaded != expected:
            raise ValueError(f"Row mismatch: expected {expected}, loaded {loaded}")

        cur.execute("""UPDATE dbo.load_audit
                       SET load_state = 'success', rows_loaded = ?,
                           load_end_time = SYSDATETIME()
                       WHERE audit_id = ?""", loaded, audit_id)
        conn.commit()   # data and 'success' become permanent together
        print(f"Success: {loaded:,} rows into {table}")

    except BaseException as error:   # includes Ctrl+C
        conn.rollback()
        cur.execute("""UPDATE dbo.load_audit
                       SET load_state = 'failed', error_message = ?,
                           load_end_time = SYSDATETIME()
                       WHERE audit_id = ?""", repr(error), audit_id)
        conn.commit()
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python load_one_file.py <path to parquet file>")
    started = time.time()
    main(Path(sys.argv[1]), int(started))
    print(f"Took {time.time() - started:.0f} seconds")