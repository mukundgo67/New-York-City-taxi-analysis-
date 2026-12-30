"""Load every yellow and green parquet file, skipping ones already loaded.

HOW TO RUN
  1. Install the libraries (once):   pip install pyarrow pyodbc
  2. Create the NycTaxi database, the two staging tables and dbo.load_audit.
  3. Set CONN_STR in load_one_file.py (your driver and server name).
  4. Set DATA_DIR in this file to the folder holding the parquet files.
  5. From the folder with both scripts:
         python load_all.py                     load all files
         python load_one_file.py <file path>    load or reload one file
         python load_all.py --help              show these instructions

If a run stops partway, run it again: files marked 'success' are skipped.
Load every yellow and green parquet file, skipping ones already loaded."""
import time
from pathlib import Path

import pyodbc

from load_one_file import main, CONN_STR

DATA_DIR = Path(r"D:\taxi_data\raw")


def loaded_files():
    """Names of files that already have a 'success' row in load_audit."""
    conn = pyodbc.connect(CONN_STR)
    try:
        rows = conn.cursor().execute(
            "SELECT DISTINCT file_name FROM dbo.load_audit WHERE load_state = 'success'"
        ).fetchall()
        return {row.file_name for row in rows}
    finally:
        conn.close()


def load_all():
    files = sorted(p for p in DATA_DIR.glob("*.parquet")
                   if p.name.startswith(("yellow", "green")))
    if not files:
        print(f"No files found in {DATA_DIR}")
        return

    done = loaded_files()
    batch_id = int(time.time())   # one id for the whole run
    loaded, skipped, failed = 0, 0, []
    started = time.time()

    for number, path in enumerate(files, start=1):
        if path.name in done:
            skipped += 1
            continue
        print(f"\n[{number}/{len(files)}] {path.name}")
        try:
            main(path, batch_id)
            loaded += 1
        except Exception as error:   # Ctrl+C still stops the run
            print(f"FAILED: {error}")
            failed.append(path.name)

    print(f"\nLoaded {loaded}, skipped {skipped}, failed {len(failed)} "
          f"in {(time.time() - started) / 60:.0f} minutes")
    for name in failed:
        print(f"  {name}")


if __name__ == "__main__":
    load_all()