import csv
from datetime import datetime
from pathlib import Path

import pyarrow.parquet as pq
import requests

# ---------------- SETTINGS: the only part you might edit ----------------
BASE_URL = "https://d37ci6vzurychx.cloudfront.net/trip-data"
DATA_DIR = Path(r"D:\taxi_data\raw")
TAXI_TYPES = ["yellow", "green"]
FIRST = (2023, 1)    # first month to download (year, month)
LAST = (2026, 10)     # keep (2023, 2) for the test run, then change it to (2026, 10)
HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Referer": "https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page",
}
# -------------------------------------------------------------------------

MANIFEST = Path(__file__).parent.parent / "docs" / "manifest.csv"


def months():
    """Gives every (year, month) from FIRST to LAST, one at a time."""
    y, m = FIRST
    while (y, m) <= LAST:
        yield y, m
        m += 1
        if m == 13:
            y, m = y + 1, 1


def is_parquet(path):
    """A real Parquet file starts and ends with the four characters PAR1."""
    try:
        with open(path, "rb") as f:
            head = f.read(4)
            f.seek(-4, 2)
            tail = f.read(4)
        return head == b"PAR1" and tail == b"PAR1"
    except OSError:
        return False


DATA_DIR.mkdir(parents=True, exist_ok=True)
out = []   # one line per file, written to the manifest at the end

for taxi in TAXI_TYPES:
    for y, m in months():
        name = f"{taxi}_tripdata_{y}-{m:02d}.parquet"
        dest = DATA_DIR / name
        status = "exists"

        # a file that is on disk but is not real Parquet (for example a saved web page) is deleted
        if dest.exists() and not is_parquet(dest):
            dest.unlink()

        if not dest.exists():
            r = requests.get(f"{BASE_URL}/{name}", headers=HEADERS, stream=True, timeout=60)
            if r.status_code != 200:
                out.append([name, "", "", "", f"HTTP {r.status_code}"])
                print(name, "HTTP", r.status_code)
                r.close()
                continue
            part = dest.with_suffix(".part")
            with open(part, "wb") as f:
                for chunk in r.iter_content(chunk_size=1024 * 1024):
                    f.write(chunk)
            part.replace(dest)   # only a complete file gets its real name

            if not is_parquet(dest):
                print(name, "is not a valid parquet file; size", dest.stat().st_size)
                dest.unlink()
                out.append([name, "", "", "", "not a parquet file"])
                continue
            status = "downloaded"

        # row count from the Parquet footer, as in Lab 13 (no data is loaded)
        try:
            rows = pq.ParquetFile(str(dest)).metadata.num_rows
        except Exception as e:
            rows = ""
            status = f"unreadable: {e}"

        out.append([name, dest.stat().st_size, rows,
                    datetime.now().isoformat(timespec="seconds"), status])
        print(name, status, rows)

with open(MANIFEST, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["file", "bytes", "rows", "checked_at", "status"])
    w.writerows(out)