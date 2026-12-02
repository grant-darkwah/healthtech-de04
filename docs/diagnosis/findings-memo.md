# Data Findings — HealthTech Analytics

## Summary

The clinical database contains useful information for all four reporting questions, but several data-quality, modelling and performance problems could affect the accuracy and reliability of management reports.

The most significant findings are:

- Joining billing records to diagnoses and procedures can significantly inflate reported revenue.
- The initial readmission query was inefficient. Rewriting it using a `LEFT JOIN` and `GROUP BY` produced a successful result in 567.856 ms on the original dataset.
- Some encounters and billing records cannot be reliably linked because their referenced records are missing.
- The specialty recorded on an encounter sometimes differs from the specialty assigned to its provider.
- The source database does not preserve historical provider department assignments.
- Missing discharge dates and invalid encounter date sequences require explicit handling in readmission calculations.

All four baseline reporting queries completed successfully after the readmission query was rewritten.

No changes have been made to the original clinical data during these investigations.

## Reconciliation

The following checks compare source records with the records that can be linked successfully.

These are independent relationship checks, not sequential processing stages.

| Stage | Rows | Delta | Reason |
|---|---:|---:|---|
| Source encounters | 138,688 | — | Original encounter records |
| Encounters linked to valid patients | 138,593 | -95 | Patient records referenced by 95 encounters were missing |
| Encounters linked to valid providers | 138,448 | -240 | Provider records referenced by 240 encounters were missing |
| Source billing records | 136,612 | — | Original billing records |
| Billing records linked to valid encounters | 136,301 | -311 | 311 billing records referenced missing encounters |
| Diagnoses linked to valid encounters | 255,612 | 0 | No orphan diagnosis encounter references found |
| Procedures linked to valid encounters | 126,377 | 0 | No orphan procedure encounter references found |

The source tables contained:

| Table | Source rows |
|---|---:|
| Patients | 40,520 |
| Encounters | 138,688 |
| Diagnoses | 255,612 |
| Procedures | 126,377 |
| Billing | 136,612 |
| Providers | 318 |
| Departments | 33 |
| Specialties | 12 |

## Findings, ranked by risk

### F-01: Revenue inflation from joining multiple records — Severity: Critical

- **What it is:** An encounter can have multiple diagnoses and multiple procedures. Joining these records directly to billing can repeat the same billing amount across several result rows.

- **How I detected it:** Compared total billing charges before and after joining billing, encounters, diagnoses and procedures.

- **Scale:**
  - Original billing records: 136,612.
  - Original billing revenue: 265,274,207.01.
  - Rows after joining: 335,496.
  - Revenue after joining: 654,755,472.88.
  - Difference: 389,481,265.87.
  - Increase: 146.82%.

- **Effect on the client's number:** Revenue reports could significantly overstate the amount billed. Management could make financial decisions using incorrect figures.

- **What I did about it:** Identified the problem and documented the difference. The reporting design must calculate billing totals separately before combining them with diagnosis or procedure information.

- **Residual risk:** Revenue attribution also depends on valid encounter references and a reliable specialty assignment. These issues require attention in the reporting layer.

### F-02: Inefficient readmission query approach — Severity: Medium

- **What it is:** The initial readmission query used a correlated `EXISTS` condition to search for subsequent encounters for each eligible discharge. This approach performed poorly against the original clinical tables.

- **How I detected it:** Executed the initial query and examined its execution plan. Previous attempts exceeded 11 minutes without completing. The execution plan showed repeated sequential scans of the encounters table. I then rewrote the calculation using a `LEFT JOIN` and `GROUP BY`.

- **Scale:**
  - Total encounters: 138,688.
  - Initial correlated `EXISTS` query: previous attempts exceeded 11 minutes without completing.
  - Rewritten `LEFT JOIN` query: completed in 567.856 ms on the original dataset.
  - Formal 1× benchmark median warm time: 2,554.819 ms.
  - Formal 3× benchmark median warm time: 4,402.761 ms.

- **Effect on the client's number:** The original query approach made it difficult to produce readmission reports within a reasonable time. The rewritten query successfully produced readmission rates for all 12 specialties.

- **What I did about it:** Replaced the correlated `EXISTS` approach with a `LEFT JOIN` between eligible discharges and subsequent encounters. `GROUP BY` and `COUNT` were used to determine whether each discharge had at least one subsequent encounter within 30 days.

- **Residual risk:** The improved query demonstrates that the calculation can run on both dataset sizes, but the business definition still needs confirmation. Planned readmissions, transfers, deaths, eligible encounter types and specialty attribution must be agreed upon. The final reporting design should also be benchmarked after implementation.

### F-03: Missing patient, provider and encounter references — Severity: High

- **What it is:** Some records refer to patients, providers or encounters that do not exist in their respective source tables.

- **How I detected it:** Compared foreign-key values against their expected parent records using SQL joins.

- **Scale:**
  - 95 encounters reference missing patients.
  - 240 encounters reference missing providers.
  - 311 billing records reference missing encounters.
  - Diagnosis and procedure encounter references had no orphan records.
  - The checked foreign-key columns contained no NULL values.

- **Effect on the client's number:**
  - Missing patient references affect patient-level reporting and readmission calculations.
  - Missing provider references affect provider and specialty reporting.
  - Missing encounter references prevent some billing records from being attributed to an encounter and its specialty.

- **What I did about it:** Identified and counted the affected records. No source records were deleted or changed.

- **Residual risk:** These records cannot be reliably attributed until their missing references are investigated and resolved or explicitly handled in reporting.

### F-04: Conflicting specialty assignments — Severity: High

- **What it is:** The specialty recorded on an encounter sometimes differs from the specialty assigned to the provider who handled it.

- **How I detected it:** Compared `encounters.specialty_id` with `providers.specialty_id` for encounters with valid provider references.

- **Scale:**
  - Compared encounters: 138,448.
  - Specialty mismatches: 1,397.
  - Mismatch percentage: 1.01%.

- **Effect on the client's number:** Monthly specialty activity, readmission rates and revenue by specialty may be attributed to the wrong specialty, depending on which field is used.

- **What I did about it:** Identified the mismatches. No assumption was made that either specialty field is automatically correct.

- **Residual risk:** The business must establish which specialty should be used for each report. Historical and encounter-time specialty attribution may require additional rules.

### F-05: No historical provider department assignments — Severity: Medium

- **What it is:** The providers table stores a provider's current department but does not preserve previous department assignments.

- **How I detected it:** Reviewed the source database structure, particularly the `providers.department_id` field.

- **Scale:** The source contains 318 providers and 33 departments, but no historical provider-to-department assignment records.

- **Effect on the client's number:** Historical reports cannot reliably establish which department a provider belonged to when an older encounter occurred.

- **What I did about it:** Identified the missing history requirement and documented it for the reporting design.

- **Residual risk:** Historical department assignments cannot be reconstructed reliably from the current source structure alone. Future changes should be recorded using a history-tracking design. The reporting layer will need a provider department history structure, using SCD Type 2 for changes captured from implementation onward.

### F-06: Missing discharge dates and invalid encounter chronology — Severity: High

- **What it is:** Some encounters have no discharge date, while others have discharge dates earlier than their admission dates.

- **How I detected it:** Checked the admission and discharge date fields in the encounters table.

- **Scale:**
  - 565 encounters have missing discharge dates.
  - 180 encounters have invalid date sequences:
    - Outpatient: 102.
    - Inpatient: 41.
    - Emergency: 37.

- **Effect on the client's number:** These records can affect readmission eligibility and the calculation of time between discharge and subsequent admission.

- **What I did about it:** Counted the affected records and separated invalid date sequences from valid discharge records in the investigation.

- **Residual risk:** Missing discharge dates may represent encounters that have not yet been closed, but this has not been confirmed. The records need clarification before final readmission rules are applied.

## Baseline performance measurements

The four business queries were tested against both the original dataset and the generated 3× dataset.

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

All times are in milliseconds.

### Performance observations

- Q2 had the highest median warm execution time at both dataset sizes.
- Q1, Q2 and Q3 took longer in the 3× test than in the 1× test.
- Q4 was faster in the 3× test than in the 1× test. This unexpected result should be treated as an observation rather than evidence that larger datasets improve performance.
- Execution times varied between repeated runs, demonstrating the importance of reporting multiple measurements rather than relying on a single run.

### Measurement methodology and limitations

- Each query was executed once immediately after restarting PostgreSQL.
- Three additional consecutive executions were recorded as warm runs.
- The median of the three warm runs is used for comparison.
- Restarting PostgreSQL clears its shared buffers, but does not guarantee that the operating system's file cache is cleared. The first run is therefore labelled restart-first, not a guaranteed cold-cache measurement.
- Both dataset sizes were tested on the same PostgreSQL instance and configured resource limits.
- These measurements are source-query baselines, before implementation of the reporting layer.
- They are measurements from this test environment, not universal performance guarantees.

## Looked wrong, is not wrong

| Apparent problem | Why it looks wrong | Why it is actually fine |
|---|---|---|
| Multiple diagnoses for one encounter | An encounter appears more than once when diagnoses are joined. | An encounter can legitimately have several diagnoses. |
| Multiple procedures for one encounter | An encounter appears more than once when procedures are joined. | An encounter can legitimately involve several procedures. |
| Different numbers of records across tables | Diagnosis, procedure, billing and encounter counts do not match. | These tables represent different types of records and naturally have different row counts. |
| Missing discharge dates | A missing value may appear to indicate incomplete data. | Some encounters may not yet have been discharged. This requires confirmation rather than automatic correction. |
| Multiple billing records per encounter | An encounter may appear in several billing records. | Multiple billing records can be legitimate. Their amounts must be aggregated at the correct level. |

## Could not verify

The following matters require further evidence or business clarification:

1. Whether planned readmissions should count towards the 30-day readmission rate.
2. Whether transfers between departments or hospitals should count as readmissions.
3. Which encounter types qualify for readmission reporting.
4. Whether readmission rates should be attributed to the specialty of the discharged encounter or the subsequent encounter.
5. Whether the encounter specialty or provider specialty should be the authoritative source for specialty reporting.
6. Whether missing discharge dates represent open encounters or incomplete records.
7. Whether historical provider department assignments can be recovered from another reliable source.
8. Whether all orphan records can be corrected using authoritative source information.
9. Whether the business has an approved definition for handling invalid discharge dates and other readmission exclusions.

The findings above are based on the supplied clinical database extract and its schema. They do not establish whether the same issues exist in every hospital or in the live clinical system.