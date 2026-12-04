
# Baseline Query Performance Results

## Dataset setup

Two dataset sizes were tested:

- **1×:** Original clinical dataset in the `clinical` schema.
- **3×:** Generated dataset using `scripts/scale_up.py --factor 3`, loaded into `clinical_3x`.

Both schemas were tested on the same PostgreSQL instance and resource limits.

## Formal benchmark results

All execution times are in milliseconds.

### Original dataset (1×)

| Query | Business question | Restart-first | Warm 1 | Warm 2 | Warm 3 | Median warm |
|---|---|---:|---:|---:|---:|---:|
| Q1 | Monthly specialty activity | 3,584.467 | 2,851.802 | 2,564.281 | 2,559.627 | 2,564.281 |
| Q2 | Diagnosis-procedure combinations | 7,083.154 | 6,485.884 | 5,323.989 | 6,456.755 | 6,456.755 |
| Q3 | Readmission rate by specialty | 3,549.081 | 3,629.003 | 2,554.819 | 2,388.066 | 2,554.819 |
| Q4 | Monthly revenue by specialty | 2,335.504 | 2,352.281 | 1,530.165 | 2,311.570 | 2,311.570 |

### Generated dataset (3×)

| Query | Business question | Restart-first | Warm 1 | Warm 2 | Warm 3 | Median warm |
|---|---|---:|---:|---:|---:|---:|
| Q1 | Monthly specialty activity | 4,591.818 | 5,665.461 | 4,096.016 | 3,120.198 | 4,096.016 |
| Q2 | Diagnosis-procedure combinations | 13,924.466 | 11,412.153 | 12,459.298 | 17,103.049 | 12,459.298 |
| Q3 | Readmission rate by specialty | 2,601.899 | 4,402.761 | 6,531.661 | 3,089.370 | 4,402.761 |
| Q4 | Monthly revenue by specialty | 1,376.328 | 1,210.666 | 1,098.526 | 940.979 | 1,098.526 |

## Comparison of median warm times

| Query | 1× median | 3× median | Observed change |
|---|---:|---:|---:|
| Q1 | 2,564.281 | 4,096.016 | Increased |
| Q2 | 6,456.755 | 12,459.298 | Increased |
| Q3 | 2,554.819 | 4,402.761 | Increased |
| Q4 | 2,311.570 | 1,098.526 | Decreased |

Q2 had the highest median warm execution time at both dataset sizes. Q4 was faster in the 3× test than in the 1× test. This unexpected result should be treated as an observation, not evidence that increasing data volume improves performance.

## Measurement methodology and limitations

- Each query was executed once immediately after restarting PostgreSQL.
- Three additional consecutive executions were recorded as warm runs.
- The median of the three warm runs is used for comparison.
- Restarting PostgreSQL clears its shared buffers, but does not guarantee that the operating system's file cache is cleared. The first run is therefore labelled restart-first, not a guaranteed cold-cache measurement.
- All four queries completed successfully at both dataset sizes.
- The tests used the same PostgreSQL instance and configured resource limits.
- Execution times varied between repeated runs. Results should be interpreted as measurements from this test environment, not universal performance guarantees.
- These are baseline queries against the source-shaped datasets, before implementation of the reporting layer.
