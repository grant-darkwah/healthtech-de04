
-- HealthTech DE04
-- Baseline business queries
-- Purpose: Measure the original clinical database against the four
-- reporting questions before building the reporting layer.

SET search_path TO clinical_3x, public;


-- ============================================================
-- Q1. MONTHLY SPECIALTY ACTIVITY
-- Business question:
-- How many encounters and distinct patients does each specialty
-- handle monthly, broken down by visit type?
--
-- Baseline execution time: 343.968 ms
-- ============================================================

SELECT
    DATE_TRUNC('month', e.admission_date)::date AS report_month,
    s.specialty_name,
    e.visit_type,
    COUNT(*) AS encounter_count,
    COUNT(DISTINCT e.patient_id) AS distinct_patients
FROM clinical.encounters e
JOIN clinical.specialties s
    ON s.specialty_id = e.specialty_id
GROUP BY
    DATE_TRUNC('month', e.admission_date)::date,
    s.specialty_name,
    e.visit_type
ORDER BY
    report_month,
    s.specialty_name,
    e.visit_type;


-- ============================================================
-- Q2. DIAGNOSIS-PROCEDURE COMBINATIONS
-- Business question:
-- Which diagnosis and procedure combinations occur across
-- the hospital network?
--
-- COUNT(DISTINCT encounter_id) prevents an encounter from
-- being counted more than once within a combination.
--
-- Baseline execution time: 1,466.724 ms
-- ============================================================

SELECT
    d.icd10_code,
    d.icd10_description,
    p.cpt_code,
    p.cpt_description,
    COUNT(DISTINCT e.encounter_id) AS encounter_count
FROM clinical.encounters e
JOIN clinical.diagnoses d
    ON d.encounter_id = e.encounter_id
JOIN clinical.procedures p
    ON p.encounter_id = e.encounter_id
GROUP BY
    d.icd10_code,
    d.icd10_description,
    p.cpt_code,
    p.cpt_description
ORDER BY
    encounter_count DESC;


-- ============================================================
-- Q3. READMISSION RATE BY SPECIALTY
-- Performance observations:
-- The initial EXISTS-based query was very slow. Previous attempts
-- exceeded 11 minutes without completing.
-- Rewriting the calculation using LEFT JOIN and GROUP BY
-- produced a result in 567.856 ms on the original dataset.
-- Cold/warm run status has not yet been established.
-- Further performance testing will be conducted on the 3x dataset.
-- ============================================================

WITH eligible_discharges AS (
    SELECT
        e.encounter_id,
        e.patient_id,
        e.specialty_id,
        e.discharge_date
    FROM clinical.encounters e
    WHERE e.patient_id IS NOT NULL
      AND e.discharge_date IS NOT NULL
      AND e.discharge_date >= e.admission_date
),
readmissions AS (
    SELECT
        d.encounter_id,
        d.specialty_id,
        CASE
            WHEN COUNT(next_e.encounter_id) > 0 THEN 1
            ELSE 0
        END AS readmitted
    FROM eligible_discharges d
    LEFT JOIN clinical.encounters next_e
        ON next_e.patient_id = d.patient_id
       AND next_e.encounter_id <> d.encounter_id
       AND next_e.admission_date > d.discharge_date
       AND next_e.admission_date <=
           d.discharge_date + INTERVAL '30 days'
    GROUP BY
        d.encounter_id,
        d.specialty_id
)
SELECT
    s.specialty_name,
    COUNT(*) AS eligible_discharges,
    SUM(r.readmitted) AS readmissions,
    ROUND(
        100.0 * SUM(r.readmitted) / NULLIF(COUNT(*), 0),
        2
    ) AS readmission_rate_pct
FROM readmissions r
INNER JOIN clinical.specialties s
    ON s.specialty_id = r.specialty_id
GROUP BY s.specialty_name
ORDER BY readmission_rate_pct DESC;


-- ============================================================
-- Q4. MONTHLY REVENUE BY SPECIALTY
-- Business question:
-- How much revenue is billed by each specialty each month?
--
-- charge_amount represents billed charges, not necessarily
-- payments received.
--
-- Baseline execution time: 206.827 ms
-- ============================================================

SELECT
    DATE_TRUNC('month', b.billed_at)::date AS report_month,
    s.specialty_name,
    SUM(b.charge_amount) AS total_revenue
FROM clinical.billing b
JOIN clinical.encounters e
    ON e.encounter_id = b.encounter_id
JOIN clinical.specialties s
    ON s.specialty_id = e.specialty_id
GROUP BY
    DATE_TRUNC('month', b.billed_at)::date,
    s.specialty_name
ORDER BY
    report_month,
    s.specialty_name;
