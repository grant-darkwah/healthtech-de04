
-- ============================================================
-- PHASE 4: REPORTING ANALYTICS
-- Q1: Monthly Specialty Activity
--
-- Business requirement:
-- Report monthly encounter volume and distinct patient counts
-- by medical specialty and visit type.
--
-- Reporting grain:
-- One row per year, month, specialty, and visit type.
-- ============================================================

EXPLAIN (ANALYZE, BUFFERS)

SELECT
    d.year_number,
    d.month_number,
    d.month_name,
    s.specialty_name,
    e.visit_type,

    COUNT(DISTINCT e.encounter_id) AS encounter_volume,

    COUNT(DISTINCT e.patient_key)
        FILTER (WHERE e.patient_key <> 0) AS distinct_patients

FROM reporting.fact_encounter AS e

INNER JOIN reporting.dim_date AS d
    ON e.admission_date_key = d.date_key

INNER JOIN reporting.dim_specialty AS s
    ON e.specialty_key = s.specialty_key

GROUP BY
    d.year_number,
    d.month_number,
    d.month_name,
    s.specialty_name,
    e.visit_type

ORDER BY
    d.year_number,
    d.month_number,
    s.specialty_name,
    e.visit_type;


-- ============================================================
-- Q2: Diagnosis-Procedure Combinations
--
-- Business requirement:
-- Identify diagnosis-procedure combinations across the
-- hospital network.
--
-- Reporting grain:
-- One row per diagnosis-procedure combination.
--
-- Measure:
-- Number of distinct encounters containing that combination.
-- ============================================================

EXPLAIN (ANALYZE, BUFFERS)

SELECT
    d.diagnosis_code,
    d.diagnosis_description,
    p.procedure_code,
    p.procedure_description,

    COUNT(DISTINCT d.encounter_id) AS encounter_count

FROM reporting.fact_diagnosis AS d

INNER JOIN reporting.fact_procedure AS p
    ON d.encounter_id = p.encounter_id

GROUP BY
    d.diagnosis_code,
    d.diagnosis_description,
    p.procedure_code,
    p.procedure_description

ORDER BY
    encounter_count DESC,
    d.diagnosis_code,
    p.procedure_code;



-- ============================================================
-- Q3: Readmission Rates by Specialty
--
-- Business requirement:
-- Calculate the percentage of eligible encounters followed
-- by a new encounter within 30 days after discharge.
--
-- Reporting grain:
-- One row per specialty.
--
-- Definition:
-- Readmitted encounters / eligible encounters * 100.
-- ============================================================

SELECT
    s.specialty_name,

    COUNT(*) AS eligible_encounters,

    COUNT(*) FILTER (
        WHERE r.readmitted_within_30_days = TRUE
    ) AS readmitted_encounters,

    COUNT(*) FILTER (
        WHERE r.readmitted_within_30_days = FALSE
    ) AS non_readmitted_encounters,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE r.readmitted_within_30_days = TRUE
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS readmission_rate_percent

FROM reporting.fact_readmission AS r

INNER JOIN reporting.dim_specialty AS s
    ON r.specialty_key = s.specialty_key

WHERE r.is_eligible = TRUE

GROUP BY
    s.specialty_name

ORDER BY
    readmission_rate_percent DESC;


-- ============================================================
-- Q4: Monthly Revenue by Specialty
--
-- Business requirement:
-- Report monthly charges and payments received by specialty.
--
-- Reporting grain:
-- One row per year, month, and specialty.
--
-- Measures:
-- Total charges and total payments received.
-- ============================================================

SELECT
    d.year_number,
    d.month_number,
    d.month_name,
    s.specialty_name,

    COUNT(DISTINCT b.billing_id) AS billing_records,

    SUM(b.charge_amount) AS total_charges,

    SUM(b.paid_amount) AS total_paid

FROM reporting.fact_billing AS b

INNER JOIN reporting.dim_date AS d
    ON b.billed_date_key = d.date_key

INNER JOIN reporting.dim_specialty AS s
    ON b.specialty_key = s.specialty_key

GROUP BY
    d.year_number,
    d.month_number,
    d.month_name,
    s.specialty_name

ORDER BY
    d.year_number,
    d.month_number,
    s.specialty_name;