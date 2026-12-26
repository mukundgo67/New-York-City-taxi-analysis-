# Data quality hypotheses (yellow and green taxi, Jan 2023 to Oct 2026)

Evidence comes from `python/profile_months.py` and `python/profile_overlap.py`, which check each of the 92 files; per-file results are in `docs/profile_by_month.csv` and `docs/profile_overlap.csv`. The total is 168,620,028 rows, which matches `docs/manifest.csv`.

All hypotheses are preliminary. Each one is tested in Phase 2 before a cleaning rule is written. A row is rejected only for a problem in a column that the business questions (Q1 to Q6) rely on.

## Summary of the evidence

| check | rows | share of all rows |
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

## H1: Some pickups fall outside the file's month
- **Evidence:** 2,246 rows (0.0013%), for example a pickup in 2002 and a pickup in February inside January's file.
- **Test (Phase 2):** split into rows near the month boundary and rows far from it.
- **Decision (proposed):** the share is too small to affect the analysis. Rows near the boundary could be reassigned to the right month, and the rest are rejected. Decide after the split.

## H2: Some trips have a dropoff that is not after the pickup
- **Evidence:** two separate groups. Dropoff before pickup: 7,646 rows (0.0045%). Dropoff equal to pickup: 1,045,313 rows (0.62%), which is 99.3% of this problem.
- **Test (Phase 2):** compare the zero-duration trips' fares and distances with normal trips.
- **Decision (proposed):** reject the reversed rows, which are impossible. Decide on the zero-duration rows after comparing them. This affects Q1 and Q3 (timing).

## H3: Negative fares are mostly trips that moved
- **Evidence:** 4,156,032 rows (2.46%). Of these, 3,794,020 (91.3%) have a distance above zero, and 362,012 (8.7%) have zero distance.
- **Test (Phase 2):** count the negative-fare rows by `payment_type`. Check the data dictionary for what each payment code means.
- **Decision (proposed):** a negative fare is not a price, so exclude these rows from the fare and tip analysis (Q2). Whether they count as trips in Q1 depends on what the payment type shows.

## H4: Many trips have zero distance but a positive fare
- **Evidence:** 4,321,417 rows (2.56%) have distance zero or less. Of these, 3,931,891 (91.0%, 2.33% of all rows) have a positive fare, 362,012 have a negative fare, and 27,514 have a zero fare.
- **Test (Phase 2):** for the positive-fare group, look at trip duration, rate code, and whether the pickup and dropoff zones are the same.
- **Decision:** decide in Phase 2, after the test. This is the largest group that needs judgment, and it affects Q2 (distance and fare).

## H5: Passenger count is missing or zero for many trips
- **Evidence:** 27,442,913 null (16.28%) and 1,385,337 zero (0.82%).
- **Test (Phase 2):** confirm that none of Q1 to Q6 uses passenger count.
- **Decision (proposed):** keep the rows, leave the NULLs, and exclude the column from the analysis. A placeholder would invent data, and deleting would lose 16% of all trips for a column the analysis does not use.

## H6: Fare extremes need a threshold that comes from the data
- **Evidence:** 89,193 zero fares (0.053%) and 67,945 fares over 200 (0.040%). Of the zero fares, 27,514 also have zero distance. The value 200 was only used to size the problem.
- **Test (Phase 2):** compute the quartile fence from percentiles, as in Lab 8, over positive fares.
- **Decision (proposed):** a zero fare is not a price, so reject it from the fare analysis. Flag high fares above the fence and decide whether to keep them.

## H7: Monthly row counts rise after congestion pricing began
- **Evidence:** yellow had 3,582,628 trips in March 2024 and 4,145,257 in March 2025 (+15.7%), and 3,723,833 in May 2024 against 4,591,845 in May 2025 (+23.3%).
- **Test (Phase 2):** check how the TLC reports the data and whether the dictionary notes any change, before reading this as demand.
- **Decision:** none yet. This is a caution for Q1, not a cleaning rule.