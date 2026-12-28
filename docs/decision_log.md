## Phase 0: Recon

### 0.1 Documentation
- Data dictionary notes for yellow and green are in `docs/yellow_taxi_data_dictionary.md` and `docs/green_taxi_data_dictionary.md`. [Confirm they cover every column and the code tables for `VendorID`, `RatecodeID`, `payment_type` and `store_and_fwd_flag`.]
- `request_source`, a column that first appears in June 2026 files, [is / is not] described in the TLC dictionary. [Add what you found.]

### 0.2 Repo and environment
- Repo layout: `Warmup/`, `Warmup Solutions/`, `sql/`, `python/`, `docs/` and `powerbi/` in the repo root, with placeholder files so Git tracks the empty folders.
- `.gitignore` in the repo root excludes `*.parquet`, `sample_*` and `.vscode/`. The repo holds scripts and small summaries, never the data. A `.gitignore` only applies to its own folder and below, so it has to sit in the root. I checked that it works with `git check-ignore -v`.
- SQL Server edition: Standard Developer (64-bit), which has no 10 GB database cap. Standard doesn't match indexed views automatically (hence `NOEXPAND` in Lab 12), and limits batch-mode parallelism, so Phase 4 timings may differ from Enterprise.
- Free disk space: C: 29.1 GB of 194, D: 145 GB of 146, E: 50.7 GB of 135. Decision: the raw files and the database files go on D:, and nothing large goes on C:, because a big load could fill it and stop the machine.
- Git setup: set `user.name` and `user.email` once. A push was rejected because GitHub had 33 commits I didn't have. I moved my untracked copies of the same files into a backup folder, pulled and merged, resolved one add/add conflict in `lab_13_parquet_profile.py`, and pushed. Lesson: run `git pull` before starting work, and never use `git clean` or `git reset --hard` to get past a rejection.

### 0.3 Download script and manifest
- Scope: yellow and green taxi, January 2023 to October 2026. FHV and high-volume FHV are out of scope. Files are downloaded to `D:\taxi_data\raw\`, outside the repo.
- `python/download_trips.py` builds each file's address from `https://d37ci6vzurychx.cloudfront.net/trip-data/` plus the file name, skips files that already exist, downloads into a `.part` file first, and renames it only when complete. Rerunning is safe and picks up where it stopped, the same idempotency as `usp_load_mini`.
- Download problems: the plain script got HTTP 403, and then with only a `User-Agent` header it saved the TLC web page under a `.parquet` name (four files of identical size, 146,160 bytes, starting with `<!DOCTYPE html>`). The server returned the real file only when the request carried browser-style headers including a `Referer` pointing at the TLC page. A real Parquet file starts and ends with `PAR1`, so the script now checks this and deletes anything else. Lesson: check what was actually downloaded, not just the status code.
- `docs/manifest.csv` lists every file with its size, row count (read from the Parquet footer), time and status. All 92 files arrived, none missing: 46 yellow and 46 green.

| | files | rows | size |
|---|---|---|---|
| yellow | 46 | 166,148,041 | 2.81 GB |
| green | 46 | 2,471,987 | 0.06 GB |
| total | 92 | 168,620,028 | 2.87 GB |

- Yellow is 98.5% of the rows. My early estimate of about 135 million yellow rows was about a quarter too low, which is why I measure instead of guessing. Storage estimates will be rechecked in Phase 1 by loading one month and scaling with `sp_spaceused`.

### 0.4 Schema drift
- `python/compare_schemas.py` groups every file by its exact schema (column names, types and order). Yellow and green change at exactly the same files, giving four versions:

| version | files | change |
|---|---|---|
| v1 | 2023-01 | baseline: `int64` IDs; `passenger_count` and `RatecodeID` are `double` (and for green `payment_type` and `trip_type`); yellow's airport fee column is `airport_fee`; green `ehail_fee` has type null |
| v2 | 2023-02 to 2024-12 (23 files) | `int32` IDs; those columns become `int64`; yellow `Airport_fee`; `large_string`; green `ehail_fee` is `double` |
| v3 | 2025-01 to 2026-05 (17 files) | adds `cbd_congestion_fee` (double) |
| v4 | 2026-06 to 2026-10 (5 files) | adds `request_source` (large_string) |

- The comparison of the January files alone missed v4, so grouping all the files is the reliable method. The TLC has said the Parquet schema may change again, so every new month needs a schema check before loading.
- What the loader must do: lowercase column names (`airport_fee` and `Airport_fee` are the same column in SQL Server), cast every file to one canonical type per column, add missing columns as NULL, and load by name, never by position, because the new columns are not appended at the end.
- Notes are in `docs/schema_drift_notes.md`. Open decision: NULL or 0 for `cbd_congestion_fee` in pre-2025 rows (Phase 3).

### 0.4 Data-quality profile
- `python/profile_months.py` and `python/profile_overlap.py` count problems in every file (results in `docs/profile_by_month.csv` and `docs/profile_overlap.csv`). The totals add up to the manifest's 168,620,028 rows.

| check | rows | share |
|---|---|---|
| pickup outside the file's month | 2,246 | 0.0013% |
| dropoff before pickup | 7,646 | 0.0045% |
| dropoff equals pickup | 1,045,313 | 0.62% |
| negative fare | 4,156,032 | 2.46% |
| zero fare | 89,193 | 0.053% |
| fare over 200 | 67,945 | 0.040% |
| distance zero or less | 4,321,417 | 2.56% |
| passenger count null | 27,442,913 | 16.28% |
| passenger count zero | 1,385,337 | 0.82% |

- The overlap check corrected my guess. I thought negative fares and zero distances might be the same trips, but only 362,012 (8.7%) of the negative fares have zero distance, and 3,794,020 (91.3%) have a positive distance. Of the zero-distance trips, 3,931,891 (91%) have a positive fare. They're two separate problems.
- Of the dropoff problems, 99.3% are trips where the two timestamps are identical, and only 7,646 are reversed. These are different problems with different decisions.
- Passenger count: keep the rows, leave the NULLs, and exclude the column from the analysis. A placeholder invents data, and deleting would lose 16% of the trips for a column none of Q1 to Q6 uses. Rule: a row is rejected only for a problem in a column the analysis relies on.
- Monthly row counts for yellow rise after congestion pricing began (3,582,628 in March 2024 against 4,145,257 in March 2025). This may reflect how the data is reported and not demand, so it needs checking before Q1 draws any conclusion.
- The seven hypotheses, with evidence, tests and proposed decisions, are in `docs/data_quality_hypotheses.md`. Each is tested in Phase 2 before a cleaning rule is written.
- [Add whether any problem is concentrated in particular months or in one taxi type, from `profile_by_month.csv`.]

### Checkpoint
- Why profile before designing tables: a table designed from guessed types fails the load or silently loses data. The January 2023 files alone have different types and names from every later file, and the fare and distance problems affect millions of rows, so cleaning rules have to come from measured counts.
- The data lives on D:, outside the repo, because it's 2.87 GB and public; the repo holds the script and manifest that rebuild it.
- Scope is yellow and green for January 2023 to October 2026, which covers about two years before congestion pricing and nearly two years after.
