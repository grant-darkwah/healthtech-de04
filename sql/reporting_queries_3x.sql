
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

FROM reporting_3x.fact_encounter AS e

INNER JOIN reporting_3x.dim_date AS d
    ON e.admission_date_key = d.date_key

INNER JOIN reporting_3x.dim_specialty AS s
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
