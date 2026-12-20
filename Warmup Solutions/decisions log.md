**Lab 1: data types**

* Money (`fare`, `tip`) is `decimal(8,2)`, not `float`. Float stores binary approximations, so 0.1 \+ 0.2 is not exactly 0.3, and the error is silent.  
* Timestamps are `datetime2(0)`, not `datetime`, and integer columns use the smallest type that is safe. An overflow (300 into `tinyint`) fails loudly, which is better than a silent error.  
* Never test floats for equality. Float is acceptable only for measurements that are already approximate.

**Lab 2: staging and loading**

* Two landing steps: `stg_mini_trip_raw`, shaped like the file, then `stg_mini_trip` with `source_file`, `load_batch_id` and `loaded_at` added. This is because BULK INSERT only fills columns that exist in the file.  
* Staging tables have no primary key and no `NOT NULL`, so they accept whatever arrives.  
* The raw table is truncated after each copy so the next load starts empty.  
* `load_audit` logs every attempt (file, times, rows loaded, status).  
* Idempotency approach: delete-by-file or check-audit-and-skip **(yours)**, and what it does if a load fails halfway **(yours)**.  
* Repo layout: a top-level `warmup/` folder, with the CSV copied to `warmup/data/`.

**Lab 3: cleaning**

* The messy staging table is all `varchar`, with an identity `row_id` to trace rows.  
* `clean_trip` is typed and `NOT NULL`. `reject_trip` keeps the raw text plus a reason, and stores full copies so staging can be emptied without losing the reject history.  
* `reject_trip` has no primary key, which leaves room for one reject row per reason. Decide on one reason or several **(yours)**.  
* Rules for a clean row: every value converts, `dropoff_ts > pickup_ts` (equal times are rejected), `pay_type IN (1,2)` (invented codes; in real data the dictionary decides), and `fare > 0`, which also rejects a fare of exactly 0 **(yours, if you used `> 0`)**.  
* `NULLIF(col, '')` goes before `TRY_CAST`, because an empty string casts to 0 or `1900-01-01` instead of `NULL`.  
* Zone columns are cast to `int`, not `tinyint`, because real zone IDs go above 255\.  
* A duplicate means every field matches except the id, so partition by all of them and keep the earliest `row_id`.  
* Rejects come from an anti-join against `clean_trip`. `ELSE 'duplicate row'` is only valid if the earlier `WHEN`s cover every other failure.  
* When a row breaks two rules, the first `WHEN` wins. Trip 108 gets `non numeric fare` unless you added a combined branch **(yours)**.  
* Reconciliation: clean \+ rejected \= staged (5 \+ 7 \= 12).

**Lab 4: star schema**

* Grain: one row per trip **(your wording)**.  
* `DimZone` uses a surrogate `zone_key` (identity), with the source number kept separately as `zone_number`. The Unknown member is key `-1`, inserted using `SET IDENTITY_INSERT`.  
* `DimDate` uses a `yyyymmdd` integer key. Day names and weekend flags are typed by hand for ten rows, because the built-in functions depend on session settings.  
* A trip belongs to its **pickup** date, so trip 5 (which crosses midnight) lands on March 2\.  
* `FactTrip` holds only keys and measures: `pickup_zone_key` and `dropoff_zone_key` (one role-playing `DimZone`), `date_key`, `trip_id` kept as a degenerate dimension, `pay_type` as a plain column, `fare` and `tip`. Descriptions stay in the dimensions.  
* Zone joins are inner for the real load and `LEFT JOIN` with `COALESCE(…, -1)` for the Unknown test. The date join stays inner because `DimDate` has no Unknown row.  
* Tip percentage: the average of per-trip ratios (13.97) vs `SUM(tip)/SUM(fare)` (14.25). The ratio of sums is the usual one to report, because it weights each trip by its fare. The \$500 test showed the average of ratios swinging to 13.10 while the ratio of sums dropped to 5.96, which is what the money did. Confirm your entry says this.  
* Tests ran on copies (`mini_trip_test`, `FactTrip_test`), which were then dropped, so Labs 5 to 7 still see exactly 15 trips.  
* The fact load isn't idempotent: truncate `FactTrip` before a re-run.


  
**Lab 5: Window functions**

\- Built \`daily\_trips\` from \`FactTrip\` joined to \`DimDate\`, one row per pickup date. The join starts from the fact table, so days with no trips (March 4, 8, 9\) have no row. Lab 7 fills them in with a date spine.

\- Moving average uses \`AVG(1.0 \* trips)\`. \`AVG\` of an integer column returns an integer in T-SQL, so the values must be decimal before they go into \`AVG\`. Multiplying the result by 1.0 afterwards is too late.

\- The frame \`ROWS BETWEEN 2 PRECEDING AND CURRENT ROW\` counts rows, not days. With missing days, the March 10 average covers March 6, 7 and 10, which span five calendar days. The first two rows average fewer than three values.

\- \`LAG\` day-over-day change: Kept the NULL values as it is while also computing the change in number of trips over the days whether positive or negative .

\- Top fare per pickup zone: \`ROW\_NUMBER()\` inside a CTE, filtered outside it, because a window function can't go in a \`WHERE\`. Joined on \`zone\_key\` (the surrogate key), not \`zone\_number\`, and partitioned by the key. Added \`trip\_id\` as a tiebreaker so results repeat exactly.

\- \`CROSS APPLY\` with \`TOP (1)\` returns the same four trips. The subquery runs once per zone and is tied to the current zone with \`WHERE f.pickup\_zone\_key \= z.zone\_key\`, which a normal join can't do with a per-row \`TOP\`. It drops the Unknown zone (-1). \`OUTER APPLY\` would keep it with NULLs.

\- Ties, tested on a temp copy (\`\#f\`) with a second 45.00 Astoria trip: \`ROW\_NUMBER\` gives 1 and 2 (arbitrary between tied rows), \`RANK\` gives 1 and 1 and then skips to 3, \`DENSE\_RANK\`   
gives 1 and 1 and then 2\.

\- Which to use: \`ROW\_NUMBER\` (plus a tiebreaker) for exactly one row per group, \`RANK \<= 3\` for the top 3 with ties included, \`DENSE\_RANK \<= 3\` for the top 3 distinct fare levels.  
\- \`FactTrip\` was never modified. The tie test used a temp table, and \`daily\_trips\` is kept for Lab 7\.

**Lab 6: ROLLUP, GROUPING SETS, and PIVOT** 

\- \`GROUP BY ROLLUP (zone\_name)\` returns one row per zone plus a grand total row where the zone is NULL. Ordering by \`total\_fare\` put the total last only because it is the largest number. The reliable way is \`ORDER BY GROUPING(zone\_name)\`, which also lets me replace the NULL with a 'Grand total' label.

\- \`GROUPING SETS\` is a list of separate GROUP BYs stacked into one result. \`ROLLUP(a, b)\` is shorthand for \`GROUPING SETS ((a, b), (a), ())\`. The empty set \`()\` gives one row for everything. In each row, any column that isn't part of that grouping shows NULL.

\- \`GROUPING(col)\` returns 1 when the column was rolled up in that row (the NULL is a placeholder) and 0 when the row is grouped by it (the value is a real group value, even if the group's value is genuinely NULL). I label rows by combining both columns: zone 0 and pay type 1 is a zone row, zone 1 and pay type 0 is a pay type row, both 1 is the grand total. Testing for NULL can't tell a missing value from a subtotal. \[optional test: add what you saw when cash trips became real NULLs.\]

\- Check on the results: the zone rows, the pay type rows and the grand total each sum to 359.40, and the GROUPING SETS query returns 7 rows (4 zones, 2 pay types, 1 total). Pay type codes (1 card, 2 cash) are invented for this lab.  
\- \`PIVOT\` turns the values of one column into columns. The inner query must contain only the grouping column, the pivot column and the aggregated column, because PIVOT groups by everything else, so an extra column such as \`fare\` would split the rows. The derived table and the PIVOT result both need aliases (\`src\`, \`p\`), and the outer query reads from \`p\`, so it needs no prefixes.

\- Conditional aggregation does the same job with \`COUNT(CASE WHEN pay\_type \= 1 THEN 1 END)\`. A CASE with no ELSE returns NULL when the test fails, and COUNT ignores NULLs. Both versions gave Astoria 3 card and 0 cash trips.

\- COUNT of nothing is 0, but SUM of nothing is NULL, so a pivoted SUM shows NULL for a combination with no trips.

\- When to use which: PIVOT is compact for a single aggregate. Conditional aggregation is easier when I need several measures in one query (for example count and total fare per pay type), and it needs no inner query. Both require the column values to be known in advance, so a new pay type means editing the query.

**Lab 7: Date spines and gaps-and-islands**

\- A date spine is a complete list of dates I generate myself, so days with no data still exist as rows. I built it with a recursive CTE: the anchor part gives the first date, and the recursive part reads from the CTE itself and adds one day, until its WHERE stops it. The stop condition is tested on the previous row's date before the day is added, so \`d \< '2024-03-10'\` ends the spine on March 10\.

\- SQL Server stops recursive CTEs after 100 passes by default. A spine from March 1 to December 31 needs 305 passes, so it fails unless I add \`OPTION (MAXRECURSION 400)\`. The anchor row isn't counted as a pass. \`MAXRECURSION 0\` removes the limit, which is risky if the stop condition is wrong, so I use a number that fits the spine.

\- Joined from the spine with a LEFT JOIN, so the missing days (March 4, 8, 9\) appear. \`COALESCE(trips, 0)\` turns the NULLs into 0\. This matters because \`AVG\` skips NULLs but counts zeros, so without it March 4's average would quietly be over two days instead of three. I only default to 0 where "no row" really means "zero trips". For a column where the value is merely unknown, NULL is the honest answer.

\- Moving average on the spine: the conversion to decimal has to go inside the average, as \`AVG(CAST(trips AS decimal(10,3)))\`. Converting after \`AVG\` is too late, because the average of an integer column has already been rounded down. The values are cut off rather than rounded (1.666666, not 1.666667).

\- March 10 changed from 2.00 (Lab 5, row-based frame) to 0.67 (spine, day-based). The spine version is the honest number for "average daily trips over the last three days", because it counts the empty days. A frame over rows treats whichever rows exist as consecutive. This assumes a day with no trips really means zero trips. If those days were closed days or missing data, I'd treat them differently.

\- Gaps-and-islands: number the active days with \`ROW\_NUMBER()\`, subtract that number in days from each date, and group by the result. Inside an unbroken run, the date and the row number both go up by 1, so the difference stays constant. A skipped day makes the date jump while the row number doesn't, so the value changes and a new group starts  
.  
\- \`island\_id\` is only a label shared by rows in the same run. It isn't a count of days. The number of days comes from \`COUNT(\*)\` after grouping.

\- The final query groups by \`island\_id\` only. Grouping by \`full\_date\` or \`rn\` as well gives one group per row (7 rows instead of 3). Everything else in the SELECT has to be aggregated: \`MIN(full\_date)\` as the start, \`MAX(full\_date)\` as the end, \`COUNT(\*)\` as the length.

\- Result: three islands. March 1 to 3 (3 days), March 5 to 7 (3 days), March 10 to 10 (1 day). The islands are built from \`daily\_trips\` alone, because they only need the days that have trips. If I start from the spine, I filter to \`trips \> 0\` first.

\- Naming: the first CTE is called \`numbered\`, not \`date\`, because \`date\` is also a data type and reads confusingly.

**Lab 8: Percentiles and outliers**

\- The mean is dragged by extreme values, but the median isn't. With three absurd fares added (9999, 5000, 1200), the mean went from 23.96 to 919.91 while the median only moved from 22.00 to 24.80. Per zone, the same pattern shows: zones with an absurd fare have means in the hundreds or thousands next to medians of 15 to 42, while zone 4 (no outlier) has a mean and median that nearly match (29.82 and 29.80).

\- \`PERCENTILE\_CONT\` takes three parts in a fixed order:  
 \`PERCENTILE\_CONT(p) WITHIN GROUP (ORDER BY col) OVER (PARTITION BY ...)\`. The ORDER BY belongs in WITHIN GROUP, and the OVER accepts only PARTITION BY. It's a window function in SQL Server, so it repeats its value on every row, and I collapse the output with \`SELECT DISTINCT\`. I don't add a GROUP BY next to it, because grouping by \`fare\` would merge rows with equal fares before the window runs and shift the percentiles.

\- How it calculates: sort the group ascending, find the position \`1 \+ p × (n − 1)\`, and interpolate between the two neighbouring values when the position isn't a whole number. The whole partition is used, not a sliding frame, and the physical row order doesn't matter. A percentile is therefore often not an actual fare: the median of zone 1 is 15.25, but no trip cost that. \`PERCENTILE\_DISC\` is the version that always returns a real value.

\- Per-zone percentiles on 3 to 6 trips are just interpolations near each zone's maximum. They only mean something with thousands of trips per zone.

\- A cutoff based on a plain percentile fails when outliers are a large share of the data. Three outliers in 18 rows is 17%, so the overall 90th percentile (about 2340\) sits among them and the 1200 trip slips through. Using Q3 alone as the cutoff is wrong too, because by definition a quarter of every dataset lies above it. It flagged trips 8 and 13, which are normal fares.

\- The rule I used is the quartile fence: \`Q3 \+ 1.5 × (Q3 − Q1)\`. Q1 is about 17.79 and Q3 is about 36.59, so the fence is about 64.79, and exactly trips 101, 102 and 103 are flagged. It resists outliers because the quartiles sit well inside the data. The absurd fares are at positions 16 to 18, so they don't change the 13th and 14th values that Q3 is built from. I show the fence value in a column next to each fare so the flag can be checked.

\- On the clean table (15 trips), the fence is about 47.19 and nothing is flagged, but the largest fare (45.00) is close to it. Fences on tiny tables are sensitive, and the rule is far more stable with thousands of rows.

\- Decision for the real project: flag or exclude extreme fares, and why. Flagging keeps the row and records the suspicion, and excluding drops it for good. An extreme fare isn't necessarily an invalid one, so my choice is to keep the extreme fares\].

\- \`NTILE(4)\` deals rows into 4 buckets by position, with the leftover rows going to the first buckets. With 18 rows the sizes are 5, 5, 4 and 4\. \`PERCENTILE\_CONT\` returns a value that usually falls between two rows. Q3 (36.59) lies inside bucket 3, between rows 13 and 14, not on a bucket edge.

\- I use the median instead of the mean when a few extreme values could distort the average, such as fares, tips, trip durations or any field with data errors. The mean is still right when I need totals or when the data has no extremes.

| Question | Tool |
| ----- | ----- |
| What's the total, or the average where nothing is extreme? | mean |
| What's a typical value? | median |
| What value do 90% of cases fall under? | percentile |
| Which rows are suspiciously far from the rest? | quartile fence |
| Which fifth, quarter or tenth is this row in? | `NTILE` |

**Lab 9: Indexes, execution plans, and SARGability**

\- Built \`big\_trip\`: 1,000,000 rows, with a 100-byte \`filler\` column standing in for the many columns real taxi rows have. It started as a heap, a table with no clustered index, so any search had to read every page.

\- Terms: a clustered index is the table stored sorted by a key (one per table). A nonclustered index is a separate sorted structure with a pointer back to the row. A covering index holds every column a query needs (extra columns added with \`INCLUDE\`), so SQL Server never touches the table. Logical reads count 8 KB pages read, and I compare those instead of time, because they don't depend on the cache or my machine. A query is SARGable when its filter lets the optimizer seek.

\- Results (logical reads, with the plan operator):

\| query \| heap \| clustered index on \`pickup\_ts\` \| \+ covering index on \`pu\_zone\` INCLUDE \`fare\` \|  
\|---\|---\|---\|---\|  
\| A: one day's trips \| 15,874 (Table Scan) \| 51 (Clustered Index Seek) \| not re-run \|  
\| B: total fare per zone \| 15,874 (Table Scan) \| 16,589 (Clustered Index Scan) \| 3,079 (Index Scan on the covering index) \|  
\| C: \`YEAR()\` and \`MONTH()\` filter \| not run \| 16,589 (Clustered Index Scan) \| 3,079 (Index Scan on the covering index) \|  
\| D: range on raw \`pickup\_ts\` \| not run \| 1,472 (Clustered Index Seek) \| 1,472 (Clustered Index Seek) \|

\- A got about 300 times cheaper with the clustered index, because the rows are sorted by \`pickup\_ts\` and SQL Server jumps to one day's slice. B didn't improve and got slightly worse (15,874 to 16,589). It doesn't filter on \`pickup\_ts\`, so it still reads everything, and the index adds some extra pages and bytes. An index only helps queries that search on its key, and every index has a cost.

\- The covering index helped B (16,589 to 3,079) because it is a narrow copy holding only \`pu\_zone\` and \`fare\`, so B reads about a fifth as many pages as the wide table.

\- C and D return the same count, but C needs 11 times the reads of D on the clustered index. The index is sorted by the raw \`pickup\_ts\`, not by \`YEAR(pickup\_ts)\`, so wrapping the column in functions stops SQL Server from jumping to a month. It has to compute the functions for every row. D filters the raw column with \`\>=\` and \`\<\` the next month's first day, so it can seek. I use that range pattern instead of \`BETWEEN\` for dates and times.  
\- The covering index also changed C's plan, though I built it for B. C only needs \`pickup\_ts\`, which every nonclustered index quietly carries, so scanning the narrow index is cheaper. That shrank the gap between C and D from 11 times to about 2 times, but C is still a scan. A scan grows with the table and a seek barely changes, so at 100 million rows C would be far worse and D would hardly move. On a small table, an extra index can hide a badly written query.

\- Reading the output: scan count 9 means SQL Server split the scan across parallel workers (8 plus a coordinator), and it dropped to 1 once the scan was cheap. \`read-ahead\` and \`physical reads\` show pages being loaded from disk on the first run. Logical reads stay the same either way.

\- One mistake to remember: at one point my result for C showed 51 reads, which can't be right for a scan. I had read output left over from an earlier query. The Messages tab keeps old results, so I clear it and run one query at a time before recording numbers.

\- Plans saved in \`warmup/plans/\`: \[A before and after, and C vs D\].

**\#\#\# Lab 10: Columnstore and partitioning**

\- A rowstore keeps each row's columns together. A columnstore stores each column separately, compressed, in chunks called row groups (up to about 1 million rows each). A query reads only the columns it needs and can process them in batch mode, about 900 rows at a time instead of one by one.  
\- Built \`big\_trip\_cs\`, a copy of \`big\_trip\` with a clustered columnstore index, and compared the zone-total query (\`SUM(fare)\` grouped by \`pu\_zone\`) on both tables. The totals were identical.

\*\*All statistics from the executed queries\*\* (first runs, from \`SET STATISTICS IO\` and \`TIME\`; \`page server reads\` were 0 everywhere):

\| query \| scan count \| logical reads \| physical reads \| read-ahead reads \| lob logical reads \| CPU time \| elapsed time \|  
\|---\|---\|---\|---\|---\|---\|---\|---\|  
\| zone totals, rowstore \`big\_trip\` (covering index) \| 1 \| 3,079 \| 3 \| 3,075 \| 0 \| 156 ms \| 339 ms \|  
\| zone totals, columnstore \`big\_trip\_cs\` \| 1 \| 0 \| 0 \| 0 \| 256 \| 0 ms \| 15 ms \|  
\| E: March range, plain string constants (\`big\_trip\_part\`) \| 12 \| 1,517 \| 0 \| 0 \| 0 \| not recorded \| not recorded \|  
\| E2: March range, constants cast to \`datetime2(0)\` \| 2 \| 1,477 \| 0 \| 0 \| 0 \| not recorded \| not recorded \|  
\| F: \`MONTH(pickup\_ts) \= 3\` \| 12 \| 16,501 \| 13 \| 14,971 \| 0 \| not recorded \| not recorded \|

Columnstore scan: \`Segment reads 1, segment skipped 0\`. For reference from Lab 9 on the unpartitioned table: D (range seek) 1,472 reads, C (\`YEAR()\`/\`MONTH()\` scan) 16,589 reads.

\*\*Sizes\*\* (\`sp\_spaceused\`, 1,000,000 rows each):

\| \| reserved \| data \| index\_size \| unused \|  
\|---\|---\|---\|---\|---\|  
\| \`big\_trip\` (rowstore) \| 156,240 KB \| 131,152 KB \| 24,960 KB \| 128 KB \|  
\| \`big\_trip\_cs\` (columnstore) \| 12,808 KB \| 12,712 KB \| 0 KB \| 96 KB \|

**Row groups** (\`sys.dm\_db\_column\_store\_row\_group\_physical\_stats\`): one row group, id 0, COMPRESSED, 1,000,000 rows, 12,674,000 bytes. Nothing was left in a delta store.

**Partitions**(\`big\_trip\_part\`): 12 partitions holding 80,000 to 90,000 rows each, adding up to 1,000,000.

\- Columnstore reports its page reads as lob logical reads, so the \`logical reads 0\` doesn't mean it read nothing. Its 256 pages (about 2 MB) are the compressed \`pu\_zone\` and \`fare\` data, and the other three columns were skipped. The rowstore can't skip columns within a row, even with a covering index. That is about 12 times fewer pages (256 against 3,079)  
.  
\- The columnstore copy is about 8% of the size, roughly 12 times smaller (about 13 bytes per row against about 131 for the rowstore's data). The ratio is flattered by the \`filler\` column, which is the same letter padded to 100 bytes in every row and compresses to almost nothing. Real taxi data has many varied columns, so I expect a smaller gap and will measure it in Phase 4  
.  
\- Timings are first runs, so they aren't a fair race: the rowstore run read pages from disk (physical reads 3, read-ahead 3,075), and its elapsed time was twice its CPU time because of the waiting. Page counts don't change between runs, so they're the fair comparison. The CPU gap (156 ms against 0 ms) isn't a caching effect.

\- Plan check: both Actual Execution Mode and Estimated Execution Mode say Batch on the Columnstore Index Scan, a main reason its CPU time was 0 ms.

\- \`Segment reads 1, segment skipped 0\`: one row group was read, and none could be skipped because the query had no filter. A row group stores the min and max of each column, so a filter that can't match its range lets SQL Server skip the whole group (segment elimination). That matters at scale, where a date filter can skip most row groups.

\- Columnstore is built for scanning many rows of few columns. Fetching one whole row means touching every column's segments, so single-row lookups suit a rowstore with an index better. I didn't measure this in this lab.

\- Partitioning: a partition function defines the boundaries, a scheme says where the pieces live, and the table is created on the scheme with a partition key (\`pickup\_ts\`). I used 11 monthly boundaries with \`RANGE RIGHT\` for 12 partitions. \`RANGE RIGHT\` puts each boundary value in the partition on its right, so every partition starts on the first day of its month.

\- I built the partitioned copy as a rowstore with an aligned clustered index. 1,000,000 rows over 12 months is only about 83,000 per partition, too few to fill columnstore row groups. Real monthly data has millions of rows per partition, so using both together will work in the project.

\- Troubleshooting: my first check returned NULL for \`OBJECT\_ID('dbo.big\_trip\_part')\`, meaning the table didn't exist because an earlier statement in the script had failed. A partition function and scheme can't be created twice, so a rerun fails on both and everything after them fails too. I rebuilt it from scratch, dropping the table, then the scheme, then the function, and creating them in that order. The first error in the Messages tab is the one to read.

\- Partition elimination isn't automatic. The only difference between E and E2 was the data type of the constants, and it changed the scan count from 12 to 2 and the reads from 1,517 to 1,477. I verify it in the plan (Actual Partition Count and Actual Partitions Accessed), not by assuming. E2's partition count of 2 is inferred from its scan count and I haven't read it from the plan yet.

\- E2 touching 2 partitions rather than 1 is consistent with SQL Server including the partition that holds the upper boundary value, \`2024-04-01\`, which it opens and finds nothing in for about 5 extra pages. I keep the \`\<\` as it is, because an inclusive end with times is easy to get wrong.

\- E was still cheap with all 12 partitions opened, because the clustered index let each one seek instead of scan. Partitioning and indexing are separate mechanisms that help in different ways.

\- F can't be helped: a function on the partition column forces every partition to be read in full, the same as C against D in Lab 9\.

\- Partitioning gave little for reads here: E2 at 1,477 is about the same as the unpartitioned seek D at 1,472, since the clustered index on \`pickup\_ts\` was already doing the work. Its payoff is loading or dropping a whole month without touching the rest, and skipping partitions on tables not otherwise sorted by that key.  
\- Kept \`big\_trip\` for Lab 12\.


### Lab 11: Stored procedures, transactions, TRY/CATCH, and dynamic SQL

- A stored procedure is a saved, reusable T-SQL program that accepts parameters. `usp_load_mini` is the load procedure from Part 1, and `usp_count_rows` is the row-count procedure from Part 2.
  
- `usp_load_mini(@file_name)` loads one file into `stg_mini_trip` safely. It inserts a `started` audit row, begins a transaction, deletes the existing rows whose `source_file` matches the input file, loads the file into the raw table through dynamic SQL, copies the rows into staging, updates the audit row to `success`, and commits.
  
- The delete comes before the insert so each rerun replaces the rows for that file instead of appending duplicates. This makes the load idempotent for the same `source_file`. It also gives the transaction real work to do: in a failed run, the rollback restores the deleted rows, so staging stays at 15. Without the transaction, the delete would stand and the failed load would leave staging empty.

- The load and the success audit update are in the same transaction, and the update comes before `COMMIT`. The data and the `success` status become permanent together, and nothing is left to fail after the commit and leave the log disagreeing with the data.

- The `started` audit row is inserted outside the transaction, so a record of the attempt exists even when the load fails and rolls back.

- `ROLLBACK` comes first in `CATCH`, before the failure audit update. With `XACT_ABORT ON`, the failed transaction is doomed and can't write, and even if it could, an update made inside the open transaction would be undone by the rollback.
  
- The failed-load audit update runs after the rollback, outside any transaction, so it survives and records the real failure. `ERROR_MESSAGE()` supplies the error text, and `THROW;` with no arguments re-raises the original error, so the caller still sees that the load failed.
  
- Rule of thumb: a write that records success joins the transaction and commits with the data. A write that records failure runs after the rollback, so it outlives it.
  
- `SET XACT_ABORT ON` makes any run-time error doom the open transaction instead of leaving it half-open. Inside a TRY block, control jumps to CATCH with the transaction uncommittable, which is why CATCH must roll back before it writes anything.
  
- `XACT_STATE()` returns 1 when a transaction is open and can still commit, -1 when it is open but doomed (it can only be rolled back), and 0 when there is no transaction. `CATCH` runs `ROLLBACK` when `XACT_STATE() <> 0`, which covers both open cases.
  
- `load_audit` records every attempt and outcome. A load with no audit row is incomplete evidence, and a `success` audit row should not exist while the data is missing.
  
- Lab 2's idempotent load and audit table were completed here. The Lab 2 script had only the staging inserts. I also truncated `stg_mini_trip` before the first run, because the Lab 2 rows had `source_file = 'mini_trip.csv'` and the procedure's delete matches on the full path.
  
- Part 1 tests use a good file, a missing file, and a file containing a bad row. A rerun of the good file stayed at 15 rows. For both failed loads, the table kept its 15 valid rows, the bad load changed nothing, and the audit row ended in `failed` with an error message.
  
- [If you ran the optional experiment with the transaction removed: record what the staging count dropped to.]
  
- Dynamic SQL builds a SQL statement as text. `usp_count_rows` uses it because a table name cannot be supplied directly as a parameter of a normal `FROM` or `SELECT` clause.
  
- The procedure builds the statement using `QUOTENAME(@schema)` for the schema identifier and `QUOTENAME(@table)` for the table identifier, then executes the resulting text with `sys.sp_executesql`.
  
- `QUOTENAME` is essential because dynamic SQL executes text. It wraps object names in square brackets and escapes embedded `]` characters, preventing caller-supplied text from becoming separate executable SQL statements.
  
- Without `QUOTENAME`, passing `mini_trip; DROP TABLE dbo.x` would produce text containing a `SELECT` and a separate `DROP TABLE` statement. With `QUOTENAME`, the entire input becomes a request for one table named `[mini_trip; DROP TABLE dbo.x]`. SQL Server rejects it as an invalid object name without dropping `dbo.x`.
- Normal execution results:
  - `EXEC dbo.usp_count_rows @table = 'mini_trip'` returned 15 rows.
  - `EXEC dbo.usp_count_rows @table = 'DimZone'` returned 5 rows.
  - `EXEC dbo.usp_count_rows @table = 'big_trip'` returned 1,000,000 rows.
  - `EXEC dbo.usp_count_rows @table = 'no_such_table'` returned an invalid object name error.

    
- The injection test created `dbo.x`, then passed `mini_trip; DROP TABLE dbo.x` as `@table`. It failed as an invalid object name. The follow-up check returned `OBJECT_ID('dbo.x') = 1797581442`, proving that the table survived and was not dropped.
  
- A file path is a string literal, so the path in `BULK INSERT` is built by doubling any single quote inside it with `REPLACE(@file_name, '''', '''''')`. `QUOTENAME` is the tool for object names (and is limited to 128 characters), and `BULK INSERT` can't take its path as a bound parameter.
  
- The safest general pattern is to use `QUOTENAME` for schemas and object names, `sp_executesql` parameters for values, and never directly concatenate caller-supplied text into executable SQL.
  
- Saved rule for the real case study: the monthly load procedure uses one parameterized transaction for the delete, the staging insert, the row-count reconciliation and the success audit update. The `started` audit insert and the failure audit update stay outside the transaction, so they survive a rollback. Dynamic SQL is used only where SQL Server requires an identifier or literal that can't be bound as a normal parameter.

- ### Lab 12: Views, indexed views, and summary tables

- A view is a saved query and stores no data, so every use recomputes the result from the base table. An indexed view stores its result physically and SQL Server keeps it current automatically, at a cost on every insert or update to the base table. A summary table does the same job, but I refresh it myself and it is only as fresh as the last refresh.
- All three hold daily trips and total fare per pickup zone, built on `big_trip` (1,000,000 rows). Q1 is the total fare per zone for the whole year, and Q2 is the total fare per zone for March.
- Plain view: Q1 read 3,082 pages (nonclustered index scan on the covering index, scan count 9), and Q2 read 1,567 (clustered index seek on `pickup_ts`). Both aggregate from the raw trips every time.
- The indexed view needs `WITH SCHEMABINDING`, `COUNT_BIG(*)` in place of `COUNT(*)`, and a unique clustered index on the grouping columns (`trip_date`, `pu_zone`). `SUM(fare)` is allowed because `fare` is `NOT NULL`. I query it with `WITH (NOEXPAND)` so the optimizer reads the stored result.

| | plain view | indexed view | summary table |
|---|---|---|---|
| Q1 reads (year) | 3,082 | 485 | 439 |
| Q2 reads (March) | 1,567 | 45 | 41 |
| inserting 1,000 rows into `big_trip` (rolled back) | 21,625 / 19,391 / 18,100 on `big_trip` | about 8,900 on the view per run (8,937 / 8,946 / 8,910) plus 12,486 and 11,941 on `big_trip` for runs 2 and 3; totals 21,432 and 20,851; run 1 `big_trip` reads not recorded | none until refreshed |
| freshness | always current | always current | as of the last refresh |
| who maintains it | nobody | SQL Server | me |

- The indexed view made Q1 about 6 times cheaper and Q2 about 35 times cheaper. The reason is the data size: the plain view aggregates about a million raw rows each time, while the stored result has about 95,000 rows (one per date and zone), and Q2 seeks to March's roughly 8,000. Q2 gains more because its plain-view plan already seeked, so most of its cost was reading and aggregating raw rows.
- The cost is on writes: about 8,900 extra reads for 1,000 inserted rows, roughly 9 per row, to find the right group in the view and update its count and total. The totals for the insert test are approximate, because the baseline and later runs may not have started from the same index state.
- The summary table reads about 10% fewer pages than the indexed view (439 against 485, 41 against 45) for the same rows. Likely cause: `COUNT_BIG(*)` makes the view's `trips` column 8 bytes, while the table's `COUNT(*)` is a 4-byte int, which over about 95,000 rows is about 46 pages. This is an inference from the column sizes.
- Trade-off in one line: the indexed view buys much cheaper reads and always-current results with slower writes, and the summary table gets the same read speed with no write cost but stale data between refreshes.
- Measurement lessons:
  - The table name in the Messages line shows what was actually read. My first Q1 and Q2 runs "against" the indexed view and the summary table named `big_trip`, so they weren't measuring those objects. I checked the name each time after that.
  - Rolled-back inserts undo the rows but not the page splits. They left `big_trip` spread over more half-empty pages, and the same queries rose from 3,113 and 1,566 reads to 5,079 and 1,818 until `ALTER INDEX ALL ON dbo.big_trip REBUILD` brought them back to 3,082 and 1,567. After insert tests, I rebuild before taking read measurements.
  - Every `SQL Server Execution Times` block read 0 ms, so I compared logical reads, which are the reliable measure.
- Not measured: the summary table's refresh cost (a full rebuild with `TRUNCATE` and re-insert, or an incremental delete-then-insert for one month in a transaction, the same pattern as `usp_load_mini`).

- **All statistics from the executed queries** (`page server reads` and `lob logical reads` were 0 everywhere; every `SQL Server Execution Times` block read 0 ms, so compile time is the only time recorded)

Read queries. Q1 is the total fare per zone for the year and Q2 is the total fare per zone for March.

| run | what I ran | table named in Messages | scan count | logical reads | physical reads | read-ahead reads | compile (elapsed) | operator |
|---|---|---|---|---|---|---|---|---|
| 1 | Q1, plain view (first baseline) | `big_trip` | 9 | 3,113 | 0 | 0 | 7 ms | nonclustered index scan |
| 2 | Q2, plain view (first baseline) | `big_trip` | 1 | 1,566 | 3 | 1,563 | 10 ms | clustered index seek |
| 3 | Q1, plain view, after the insert tests | `big_trip` | 9 | 5,079 | 0 | 0 | 11 ms | nonclustered index scan |
| 4 | Q2, plain view, after the insert tests | `big_trip` | 1 | 1,818 | 0 | 0 | 8 ms | clustered index seek |
| 5 | Q1, meant for the summary table, but it read `big_trip` | `big_trip` | 9 | 5,399 | 0 | 0 | 6 ms | nonclustered index scan |
| 6 | Q2, meant for the summary table, but it read `big_trip` | `big_trip` | 1 | 1,894 | 0 | 0 | 7 ms | clustered index seek |
| 7 | Q1, plain view, after `REBUILD` | `big_trip` | 9 | 3,082 | 0 | 0 | 7 ms | nonclustered index scan |
| 8 | Q2, plain view, after `REBUILD` | `big_trip` | 1 | 1,567 | 0 | 0 | 8 ms | clustered index seek |
| 9 | Q1, indexed view (`NOEXPAND`) | `vw_daily_zone_trips_ix` | 1 | 485 | 0 | 0 | 3 ms | not recorded |
| 10 | Q2, indexed view (`NOEXPAND`) | `vw_daily_zone_trips_ix` | 1 | 45 | 0 | 0 | 0 ms | not recorded |
| 11 | Q1, summary table | `summary_daily_zone` | 1 | 439 | 0 | 0 | 102 ms (first run) | not recorded |
| 12 | Q2, summary table | `summary_daily_zone` | 1 | 41 | 0 | 0 | 4 ms | not recorded |

Runs 3 to 6 are inflated by page splits left behind by the rolled-back inserts (runs 5 and 6 also read `big_trip`, not the summary table), and `REBUILD` brought them back down (runs 7 and 8). Runs 9 to 12 are the valid comparison with runs 7 and 8.

Insert tests: 1,000 rows into `big_trip`, rolled back. All runs had scan count 0.

| run | state | `big_trip` reads | `vw_daily_zone_trips_ix` reads | total | physical reads | read-ahead reads | compile (elapsed) |
|---|---|---|---|---|---|---|---|
| baseline 1 | no indexed view | 21,625 | none | 21,625 | 1,685 | 872 | 12 ms |
| baseline 2 | no indexed view | 19,391 | none | 19,391 | 1,400 | 710 | 10 ms |
| baseline 3 | no indexed view | 18,100 | none | 18,100 | 1,161 | 588 | 11 ms |
| view, first run (before rebuild) | with indexed view | not recorded | 8,955 | incomplete | 0 | 0 | 129 ms (first compile) |
| view, attempt 1 (after rebuild) | with indexed view | not recorded | 8,937 | incomplete | 0 | 0 | 18 ms |
| view, attempt 2 | with indexed view | 12,486 | 8,946 | 21,432 | 0 | 0 | 13 ms |
| view, attempt 3 | with indexed view | 11,941 | 8,910 | 20,851 | 0 | 0 | 15 ms |

The view's reads are the stable number, about 8,900 per 1,000 inserted rows. The `big_trip` figures are lower with the view than in the baseline, which I can't fully explain, because the baseline came before the first rebuild. So the totals are approximate.

### Lab 13: Parquet and Python

- Parquet stores data by column, compressed, with the schema and row counts in the file's footer. pyarrow can read the footer without loading any data, and pandas loads data into memory as a DataFrame. For a few million rows, I read only the columns I need with `columns=[...]`.
  
- Read `yellow_tripdata_2024-01.parquet` with `pq.ParquetFile`: 2,964,624 rows in 3 row groups, read instantly from the footer. The footer holds the row count, so no data had to be loaded to get it.
  
- Schema findings that matter for loading into SQL Server:
  - Money columns (`fare_amount`, `tip_amount`, `extra`, `mta_tax`, `tolls_amount`, `improvement_surcharge`, `total_amount`, `congestion_surcharge`, `Airport_fee`) are `double`. I'll cast them to `decimal(8,2)` on load (Lab 1), and check that no value has more than two decimal places.
  - Zone IDs (`PULocationID`, `DOLocationID`) are `int32`, so `int` is the right SQL type (Lab 3), not `tinyint`.
  - Timestamps are `timestamp[us]` (microsecond precision). `datetime2(0)` keeps whole seconds only, so I need to confirm nothing important is lost.
  - `passenger_count`, `RatecodeID` and `payment_type` are `int64`, far wider than their values, so the SQL types can be much smaller.
 
  - Column-name capitalization is inconsistent (`VendorID`, `RatecodeID`, `PULocationID`, `Airport_fee`), so I check each file's schema instead of assuming the same names.
 
  - There is no `cbd_congestion_fee` column in January 2024. It appears from 2025 data onward, so I can't stack all the years into one table without handling the schema change.
    
- Profile of five columns (pickup and dropoff times, both zone IDs, `fare_amount`): no nulls in any of them. That doesn't make them clean:
  - Pickup range: 2002-12-31 22:59:39 to 2024-02-01 00:01:15, in a file that should hold only January 2024. A pickup from 2002 and one in February both sit in this file, so a file's name can't be trusted for a trip's month.
  - `fare_amount`: mean 18.18, median 12.80, Q1 8.60, Q3 20.50, min -899.00, max 5,000.00. The mean is well above the median because large values pull it up, the pattern from Lab 8.
  - A negative fare can't be a real price. I don't know why it's there, and I shouldn't assume it's a refund or adjustment without checking the dictionary.
  - Applying the Lab 8 fence to these quartiles gives about 38.35. At 3 million rows, that would flag a lot of long legitimate trips, such as airport rides, so a fence like that can mark rows but shouldn't delete them automatically.
- Counts of the problems: [pickups outside January: 18 ; fares <= 0: 38341; fares > 200: 1070; dropoff before pickup: 56].
- Rules this gives Phase 2: pickup must fall within the file's month, fare must be positive, dropoff must be after pickup. [Decision: for extreme fares (the 5,000 fare and similar), do I flag or exclude, and why. An extreme fare isn't necessarily invalid, so my choice is flag them.
  ]
- Parquet vs CSV, 100,000 rows of the five loaded columns: [CSV 5331609 bytes, Parquet 1507331 bytes, CSV is 3.5 times bigger]. Parquet is smaller because values are stored as compact typed numbers instead of text (a timestamp is about 19 characters in a CSV), and each column is compressed on its own, so columns with repeated values compress very well. It's the same idea as the columnstore in Lab 10.

- ### Lab 14: Power BI on the mini star schema

- Connected Power BI Desktop to `WarmupDb` in Import mode and loaded `FactTrip`, `DimZone` and `DimDate`. Import copies the data into the model, so it's fast but needs a refresh. DirectQuery would query SQL Server live each time. Import suits 15 rows. [For the real project, decide by data size and refresh needs.]

- 
- Relationships: `FactTrip[date_key]` to `DimDate[date_key]` matched by column name. The zone relationships had to be drawn by hand, because `pickup_zone_key` and `dropoff_zone_key` don't share a name with `DimZone[zone_key]`. [Confirm that the date relationship was detected automatically.] Each runs one-to-many from the dimension to the fact, with the cross-filter direction Single, so a dimension filters the fact and never the other way.

- Power BI allows only one active relationship between two tables. Pickup zone is the active one and dropoff zone is inactive (a dashed line). This is the role-playing dimension from Lab 4: in SQL, I joined `DimZone` twice under two aliases, while here one `DimZone` table has two relationships and a rule for which applies.

- Measures live in `FactTrip`, because they count and add up facts. Where a measure lives only changes where I find it in the Data pane, since each formula names its columns in full.
  - `Trips = COUNTROWS(FactTrip)`
  - `Total Fare = SUM(FactTrip[fare])`
  - `Tip % = DIVIDE(SUM(FactTrip[tip]), SUM(FactTrip[fare]))`, formatted as a percentage. It's the ratio of sums, the version from Lab 4, so the unfiltered result is 14.25%. `DIVIDE` returns blank instead of an error when the denominator is zero.
    
- Filter context is whatever filters apply when a measure is evaluated: the rows and columns of a visual, slicers, and clicks. The same measure gives a different answer in each cell because each cell carries different filters. Clicking a zone in the matrix changed the card for that reason.

- The matrix has zones on the rows and no date column. With dates on the columns and two measures in Values, each date got two columns, which was too wide to read. Days with no trips were also hidden, because a measure with no rows returns blank.

- Results with the pickup relationship active (zone, trips, total fare, tip %): Midtown 5 / 74.45 / 16.39%, Downtown 4 / 87.30 / 12.60%, Astoria 3 / 108.20 / 20.33%, Williamsburg 3 / 89.45 / 6.71%, total 15 / 359.40 / 14.25%.

- The zone figures change with the active relationship, because a zone filter reaches `FactTrip` only through the active relationship's column. With dropoff active, the same zone selects trips that ended there. Midtown goes from 5 trips and 16.39% to 3 trips and 12.29%. The unfiltered total (14.25%) and the grand totals (15 trips, 359.40) don't change, because every trip has both a pickup and a dropoff zone. I checked the dropoff values by hand from the raw trips: 3 / 5 / 5 / 2 trips and 12.29% / 17.86% / 10.24% / 17.08% for zones 1 to 4.

- A zone figure only means something with the word "pickup" or "dropoff" attached. The model has one default, pickup, and the dropoff view is a named measure.

- `Dropoff Trips = CALCULATE([Trips], USERELATIONSHIP(FactTrip[dropoff_zone_key], DimZone[zone_key]))` switches the inactive relationship on for that one calculation. [Result: 3, 5, 5, 2 for zones 1 to 4, totalling 15, next to the pickup trips(Trips) of 5, 4, 3, 3.] A date shown beside it still means the pickup date, because that's the only date relationship.

- 
- Saved as `Warmup/warmup_star_schema.pbix`. It holds only 15 rows, so committing it is fine. In the real project, I'll check a `.pbix` file's size before committing it.

- Optional experiments (timing the footer count against loading a column, and comparing all 19 columns) were skipped.
- The Parquet file stays out of Git: `*.parquet` and the sample files are in `.gitignore`, and the repo holds scripts, not data. The real project will hold a download script and a manifest.
- Mistakes to remember:
  - A `.py` file can only hold Python. Commands such as `pip install` and `python script.py` go in the terminal.
  - A Windows path in a normal Python string breaks on `\U` and similar escapes. Use a raw string, `r"C:\Users\..."`, or forward slashes.
