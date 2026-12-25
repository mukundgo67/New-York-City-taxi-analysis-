# Schema drift notes (yellow and green, Jan 2023 to Oct 2026)

Found with `python/compare_schemas.py`, which groups all 92 files by exact schema (column names, types and order). Yellow and green change at exactly the same files.

| version | files | change |
|---|---|---|
| v1 | 2023-01 | baseline; ID columns `int64`; `passenger_count`, `RatecodeID` (and for green `payment_type`, `trip_type`) are `double`; yellow's airport fee column is `airport_fee`; green `ehail_fee` has type null |
| v2 | 2023-02 to 2024-12 (23 files) | ID columns `int32`; those double columns become `int64`; yellow `Airport_fee`; `large_string` replaces `string`; green `ehail_fee` double |
| v3 | 2025-01 to 2026-05 (17 files) | adds `cbd_congestion_fee` (double) |
| v4 | 2026-06 to 2026-10 (5 files) | adds `request_source` (large_string); meaning to be checked in the TLC dictionary |

## What the loader must handle
- Lowercase column names (`airport_fee` and `Airport_fee` are the same column in SQL Server).
- Cast every file to one canonical type per column.
- Add missing columns as NULL (`cbd_congestion_fee` before 2025, `request_source` before June 2026).
- Load by column name, never by position (the new columns are not at the end of the list).
- Check the schema of every new month before loading it; the TLC has said the schema may change again.

## Open decisions
- NULL or 0 for `cbd_congestion_fee` in the pre-2025 rows (Phase 3).
- What `request_source` means, and whether it is useful for analysis.