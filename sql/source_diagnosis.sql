
-- HealthTech DE04
-- Source database diagnosis
-- Purpose: Identify data-quality and relational issues affecting reporting.

SET search_path TO clinical, public;


-- ============================================================
-- 1. ORPHAN RECORDS
-- Check whether foreign-key values reference existing parent records.
-- The source schema has no declared foreign-key constraints.
-- ============================================================

SELECT
    'encounters.patient_id' AS relationship,
    COUNT(*) AS orphan_count
FROM clinical.encounters e
LEFT JOIN clinical.patients p
    ON p.patient_id = e.patient_id
WHERE e.patient_id IS NOT NULL
  AND p.patient_id IS NULL

UNION ALL

SELECT
    'encounters.provider_id',
    COUNT(*)
FROM clinical.encounters e
LEFT JOIN clinical.providers p
    ON p.provider_id = e.provider_id
WHERE e.provider_id IS NOT NULL
  AND p.provider_id IS NULL

UNION ALL

SELECT
    'diagnoses.encounter_id',
    COUNT(*)
FROM clinical.diagnoses d
LEFT JOIN clinical.encounters e
    ON e.encounter_id = d.encounter_id
WHERE d.encounter_id IS NOT NULL
  AND e.encounter_id IS NULL

UNION ALL

SELECT
    'procedures.encounter_id',
    COUNT(*)
FROM clinical.procedures p
LEFT JOIN clinical.encounters e
    ON e.encounter_id = p.encounter_id
WHERE p.encounter_id IS NOT NULL
  AND e.encounter_id IS NULL

UNION ALL

SELECT
    'billing.encounter_id',
    COUNT(*)
FROM clinical.billing b
LEFT JOIN clinical.encounters e
    ON e.encounter_id = b.encounter_id
WHERE b.encounter_id IS NOT NULL
  AND e.encounter_id IS NULL;


-- ============================================================
-- 2. SPECIALTY CONSISTENCY
-- Compare the specialty recorded on an encounter with the
-- specialty assigned to its provider.
-- ============================================================

SELECT
    COUNT(*) AS compared_encounters,
    COUNT(*) FILTER (
        WHERE e.specialty_id IS DISTINCT FROM p.specialty_id
    ) AS specialty_mismatches,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE e.specialty_id IS DISTINCT FROM p.specialty_id
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS mismatch_percentage
FROM clinical.encounters e
JOIN clinical.providers p
    ON p.provider_id = e.provider_id;


-- ============================================================
-- 3. MANY-TO-MANY JOIN FAN-OUT
-- Identify encounters with multiple diagnoses and procedures.
-- Joining both child tables can multiply encounter rows.
-- ============================================================

WITH diagnosis_counts AS (
    SELECT
        encounter_id,
        COUNT(*) AS diagnosis_count
    FROM clinical.diagnoses
    GROUP BY encounter_id
),
procedure_counts AS (
    SELECT
        encounter_id,
        COUNT(*) AS procedure_count
    FROM clinical.procedures
    GROUP BY encounter_id
)
SELECT
    COUNT(*) AS total_encounters,
    COUNT(*) FILTER (
        WHERE COALESCE(d.diagnosis_count, 0) > 1
    ) AS multiple_diagnoses,
    COUNT(*) FILTER (
        WHERE COALESCE(p.procedure_count, 0) > 1
    ) AS multiple_procedures,
    COUNT(*) FILTER (
        WHERE COALESCE(d.diagnosis_count, 0) > 1
          AND COALESCE(p.procedure_count, 0) > 1
    ) AS multiple_diagnoses_and_procedures
FROM clinical.encounters e
LEFT JOIN diagnosis_counts d
    ON d.encounter_id = e.encounter_id
LEFT JOIN procedure_counts p
    ON p.encounter_id = e.encounter_id;


-- ============================================================
-- 4. REVENUE JOIN FAN-OUT
-- Compare billing revenue before and after joining diagnoses
-- and procedures. The second total may be inflated by fan-out.
-- ============================================================

SELECT
    (SELECT COUNT(*)
     FROM clinical.billing) AS billing_rows,

    (SELECT SUM(charge_amount)
     FROM clinical.billing) AS original_revenue,

    COUNT(*) AS joined_rows,

    SUM(b.charge_amount) AS joined_revenue,

    SUM(b.charge_amount)
      - (SELECT SUM(charge_amount)
         FROM clinical.billing) AS revenue_inflation,

    ROUND(
        100.0 * (
            SUM(b.charge_amount)
            - (SELECT SUM(charge_amount)
               FROM clinical.billing)
        ) / NULLIF(
            (SELECT SUM(charge_amount)
             FROM clinical.billing), 0
        ),
        2
    ) AS inflation_percentage

FROM clinical.billing b
JOIN clinical.encounters e
    ON e.encounter_id = b.encounter_id
JOIN clinical.diagnoses d
    ON d.encounter_id = e.encounter_id
JOIN clinical.procedures p
    ON p.encounter_id = e.encounter_id;


-- ============================================================
-- 5. READMISSION DATA QUALITY
-- Check missing discharge dates and invalid admission/discharge
-- date sequences before calculating readmission rates.
-- ============================================================

SELECT
    COUNT(*) AS total_encounters,

    COUNT(*) FILTER (
        WHERE admission_date IS NULL
    ) AS missing_admission_dates,

    COUNT(*) FILTER (
        WHERE discharge_date IS NULL
    ) AS missing_discharge_dates,

    COUNT(*) FILTER (
        WHERE discharge_date < admission_date
    ) AS invalid_date_sequences,

    COUNT(*) FILTER (
        WHERE discharge_date IS NOT NULL
          AND discharge_date >= admission_date
    ) AS valid_discharge_sequences

FROM clinical.encounters;


-- Examine invalid date sequences by visit type.
SELECT
    visit_type,
    COUNT(*) AS invalid_encounters
FROM clinical.encounters
WHERE discharge_date < admission_date
GROUP BY visit_type
ORDER BY invalid_encounters DESC;


-- Examine discharge dispositions relevant to readmission rules.
SELECT
    discharge_disposition,
    COUNT(*) AS encounter_count
FROM clinical.encounters
GROUP BY discharge_disposition
ORDER BY encounter_count DESC;
