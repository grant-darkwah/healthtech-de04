
-- Phase 3: Reporting Data Load
-- Loads clinical data into the reporting schema.
-- Safe to rerun: updates changed records and removes stale facts.

BEGIN;

-- =====================================================
-- SECTION 1: DATE DIMENSION
-- =====================================================

INSERT INTO reporting_3x.dim_date (
    date_key,
    full_date,
    day_number,
    day_name,
    month_number,
    month_name,
    quarter_number,
    year_number
)
SELECT
    TO_CHAR(calendar_date, 'YYYYMMDD')::INTEGER,
    calendar_date,
    EXTRACT(DAY FROM calendar_date)::INTEGER,
    TRIM(TO_CHAR(calendar_date, 'Day')),
    EXTRACT(MONTH FROM calendar_date)::INTEGER,
    TRIM(TO_CHAR(calendar_date, 'Month')),
    EXTRACT(QUARTER FROM calendar_date)::INTEGER,
    EXTRACT(YEAR FROM calendar_date)::INTEGER
FROM (
    SELECT DISTINCT source_date AS calendar_date
    FROM (
        SELECT admission_date AS source_date
        FROM clinical_3x.encounters

        UNION

        SELECT discharge_date
        FROM clinical_3x.encounters

        UNION

        SELECT diagnosed_at::DATE
        FROM clinical_3x.diagnoses

        UNION

        SELECT performed_at::DATE
        FROM clinical_3x.procedures

        UNION

        SELECT billed_at::DATE
        FROM clinical_3x.billing
    ) source_dates
    WHERE source_date IS NOT NULL
) dates
ON CONFLICT (date_key) DO NOTHING;


-- =====================================================
-- SECTION 2: PATIENT DIMENSION
-- =====================================================

INSERT INTO reporting_3x.dim_patient (
    patient_id,
    first_name,
    last_name,
    date_of_birth,
    sex,
    city,
    region,
    registered_at
)
SELECT
    patient_id,
    first_name,
    last_name,
    date_of_birth,
    sex,
    city,
    region,
    registered_at
FROM clinical_3x.patients
ON CONFLICT (patient_id)
DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    date_of_birth = EXCLUDED.date_of_birth,
    sex = EXCLUDED.sex,
    city = EXCLUDED.city,
    region = EXCLUDED.region,
    registered_at = EXCLUDED.registered_at;


-- =====================================================
-- SECTION 3: DEPARTMENT DIMENSION
-- =====================================================

INSERT INTO reporting_3x.dim_department (
    department_id,
    department_name,
    hospital_id,
    hospital_name
)
SELECT
    department_id,
    department_name,
    hospital_id,
    hospital_name
FROM clinical_3x.departments
ON CONFLICT (department_id)
DO UPDATE SET
    department_name = EXCLUDED.department_name,
    hospital_id = EXCLUDED.hospital_id,
    hospital_name = EXCLUDED.hospital_name;


-- =====================================================
-- SECTION 4: SPECIALTY DIMENSION
-- =====================================================

INSERT INTO reporting_3x.dim_specialty (
    specialty_id,
    specialty_name
)
SELECT
    specialty_id,
    specialty_name
FROM clinical_3x.specialties
ON CONFLICT (specialty_id)
DO UPDATE SET
    specialty_name = EXCLUDED.specialty_name;



-- =====================================================
-- SECTION 5: PROVIDER DIMENSION (SCD TYPE 2)
-- Tracks department assignment changes from implementation.
-- =====================================================

-- Update provider attributes that are not historically tracked.
UPDATE reporting_3x.dim_provider dp
SET
    full_name = p.full_name,
    specialty_key = COALESCE(s.specialty_key, 0),
    npi = p.npi,
    active = p.active,
    hired_at = p.hired_at
FROM clinical_3x.providers p
LEFT JOIN reporting_3x.dim_specialty s
    ON s.specialty_id = p.specialty_id
WHERE dp.provider_id = p.provider_id
    AND dp.is_current = TRUE
    AND dp.provider_key <> 0;

-- Close the previous version when the department changes.
-- Only close versions that started before today.
UPDATE reporting_3x.dim_provider dp
SET
    valid_to = CURRENT_DATE - 1,
    is_current = FALSE
FROM clinical_3x.providers p
LEFT JOIN reporting_3x.dim_department d
    ON d.department_id = p.department_id
WHERE dp.provider_id = p.provider_id
    AND dp.is_current = TRUE
    AND dp.provider_key <> 0
    AND dp.department_key <> COALESCE(d.department_key, 0)
    AND dp.valid_from < CURRENT_DATE;

-- If the department changes again on the same day,
-- update today's version instead of creating overlapping dates.
UPDATE reporting_3x.dim_provider dp
SET
    department_key = COALESCE(d.department_key, 0)
FROM clinical_3x.providers p
LEFT JOIN reporting_3x.dim_department d
    ON d.department_id = p.department_id
WHERE dp.provider_id = p.provider_id
    AND dp.is_current = TRUE
    AND dp.provider_key <> 0
    AND dp.department_key <> COALESCE(d.department_key, 0)
    AND dp.valid_from = CURRENT_DATE;

-- Insert initial versions for new providers and new
-- department versions for providers whose old versions closed.
INSERT INTO reporting_3x.dim_provider (
    provider_id,
    full_name,
    specialty_key,
    department_key,
    npi,
    active,
    hired_at,
    valid_from,
    valid_to,
    is_current
)
SELECT
    p.provider_id,
    p.full_name,
    COALESCE(s.specialty_key, 0),
    COALESCE(d.department_key, 0),
    p.npi,
    p.active,
    p.hired_at,
    CURRENT_DATE,
    DATE '9999-12-31',
    TRUE
FROM clinical_3x.providers p
LEFT JOIN reporting_3x.dim_specialty s
    ON s.specialty_id = p.specialty_id
LEFT JOIN reporting_3x.dim_department d
    ON d.department_id = p.department_id
WHERE NOT EXISTS (
    SELECT 1
    FROM reporting_3x.dim_provider existing
    WHERE existing.provider_id = p.provider_id
        AND existing.is_current = TRUE
);



-- =====================================================
-- SECTION 6: ENCOUNTER FACT
-- One row per source encounter.
-- Provider version is selected using admission date.
-- =====================================================

INSERT INTO reporting_3x.fact_encounter (
    encounter_id,
    source_patient_id,
    source_provider_id,
    source_specialty_id,
    source_department_id,
    patient_key,
    provider_key,
    specialty_key,
    department_key,
    admission_date_key,
    discharge_date_key,
    admission_date,
    discharge_date,
    visit_type,
    admission_source,
    discharge_disposition
)
SELECT
    e.encounter_id,
    e.patient_id,
    e.provider_id,
    e.specialty_id,
    e.department_id,

    COALESCE(p.patient_key, 0),
    COALESCE(pr.provider_key, 0),
    COALESCE(s.specialty_key, 0),
    COALESCE(d.department_key, 0),

    COALESCE(ad.date_key, 0),
    COALESCE(dd.date_key, 0),

    e.admission_date,
    e.discharge_date,
    e.visit_type,
    e.admission_source,
    e.discharge_disposition

FROM clinical_3x.encounters e

LEFT JOIN reporting_3x.dim_patient p
    ON p.patient_id = e.patient_id

LEFT JOIN LATERAL (
    SELECT dp.provider_key
    FROM reporting_3x.dim_provider dp
    WHERE dp.provider_id = e.provider_id
        AND e.admission_date BETWEEN dp.valid_from AND dp.valid_to
    ORDER BY dp.valid_from DESC
    LIMIT 1
) pr ON TRUE

LEFT JOIN reporting_3x.dim_specialty s
    ON s.specialty_id = e.specialty_id

LEFT JOIN reporting_3x.dim_department d
    ON d.department_id = e.department_id

LEFT JOIN reporting_3x.dim_date ad
    ON ad.full_date = e.admission_date

LEFT JOIN reporting_3x.dim_date dd
    ON dd.full_date = e.discharge_date

ON CONFLICT (encounter_id)
DO UPDATE SET
    source_patient_id = EXCLUDED.source_patient_id,
    source_provider_id = EXCLUDED.source_provider_id,
    source_specialty_id = EXCLUDED.source_specialty_id,
    source_department_id = EXCLUDED.source_department_id,
    patient_key = EXCLUDED.patient_key,
    provider_key = EXCLUDED.provider_key,
    specialty_key = EXCLUDED.specialty_key,
    department_key = EXCLUDED.department_key,
    admission_date_key = EXCLUDED.admission_date_key,
    discharge_date_key = EXCLUDED.discharge_date_key,
    admission_date = EXCLUDED.admission_date,
    discharge_date = EXCLUDED.discharge_date,
    visit_type = EXCLUDED.visit_type,
    admission_source = EXCLUDED.admission_source,
    discharge_disposition = EXCLUDED.discharge_disposition;


-- =====================================================
-- SECTION 7: DIAGNOSIS FACT
-- One row per source diagnosis record.
-- =====================================================

INSERT INTO reporting_3x.fact_diagnosis (
    diagnosis_id,
    encounter_id,
    diagnosis_code,
    diagnosis_description,
    is_primary,
    diagnosed_date_key
)
SELECT
    d.diagnosis_id,
    d.encounter_id,
    d.icd10_code,
    d.icd10_description,
    d.is_primary,
    COALESCE(dt.date_key, 0)
FROM clinical_3x.diagnoses d
LEFT JOIN reporting_3x.dim_date dt
    ON dt.full_date = d.diagnosed_at::DATE

ON CONFLICT (diagnosis_id)
DO UPDATE SET
    encounter_id = EXCLUDED.encounter_id,
    diagnosis_code = EXCLUDED.diagnosis_code,
    diagnosis_description = EXCLUDED.diagnosis_description,
    is_primary = EXCLUDED.is_primary,
    diagnosed_date_key = EXCLUDED.diagnosed_date_key;


-- =====================================================
-- SECTION 8: PROCEDURE FACT
-- Provider version is selected using procedure date.
-- =====================================================

INSERT INTO reporting_3x.fact_procedure (
    procedure_id,
    encounter_id,
    source_provider_id,
    provider_key,
    procedure_code,
    procedure_description,
    performed_date_key
)
SELECT
    p.procedure_id,
    p.encounter_id,
    p.provider_id,
    COALESCE(pr.provider_key, 0),
    p.cpt_code,
    p.cpt_description,
    COALESCE(dt.date_key, 0)
FROM clinical_3x.procedures p

LEFT JOIN LATERAL (
    SELECT dp.provider_key
    FROM reporting_3x.dim_provider dp
    WHERE dp.provider_id = p.provider_id
        AND p.performed_at::DATE BETWEEN dp.valid_from AND dp.valid_to
    ORDER BY dp.valid_from DESC
    LIMIT 1
) pr ON TRUE

LEFT JOIN reporting_3x.dim_date dt
    ON dt.full_date = p.performed_at::DATE

ON CONFLICT (procedure_id)
DO UPDATE SET
    encounter_id = EXCLUDED.encounter_id,
    source_provider_id = EXCLUDED.source_provider_id,
    provider_key = EXCLUDED.provider_key,
    procedure_code = EXCLUDED.procedure_code,
    procedure_description = EXCLUDED.procedure_description,
    performed_date_key = EXCLUDED.performed_date_key;


-- =====================================================
-- SECTION 9: BILLING FACT
-- Specialty is attributed through the linked encounter.
-- Orphan billing records receive Unknown specialty.
-- =====================================================

INSERT INTO reporting_3x.fact_billing (
    billing_id,
    encounter_id,
    source_specialty_id,
    specialty_key,
    billed_date_key,
    charge_amount,
    paid_amount,
    payer_type,
    payment_status
)
SELECT
    b.billing_id,
    b.encounter_id,
    e.specialty_id,
    COALESCE(s.specialty_key, 0),
    COALESCE(dt.date_key, 0),
    b.charge_amount,
    b.paid_amount,
    b.payer_type,
    b.payment_status
FROM clinical_3x.billing b

LEFT JOIN clinical_3x.encounters e
    ON e.encounter_id = b.encounter_id

LEFT JOIN reporting_3x.dim_specialty s
    ON s.specialty_id = e.specialty_id

LEFT JOIN reporting_3x.dim_date dt
    ON dt.full_date = b.billed_at::DATE

ON CONFLICT (billing_id)
DO UPDATE SET
    encounter_id = EXCLUDED.encounter_id,
    source_specialty_id = EXCLUDED.source_specialty_id,
    specialty_key = EXCLUDED.specialty_key,
    billed_date_key = EXCLUDED.billed_date_key,
    charge_amount = EXCLUDED.charge_amount,
    paid_amount = EXCLUDED.paid_amount,
    payer_type = EXCLUDED.payer_type,
    payment_status = EXCLUDED.payment_status;


-- =====================================================
-- SECTION 10: READMISSION FACT
-- One row per source encounter.
-- Uses indexed temporary staging for subsequent encounters.
-- =====================================================

-- Stage encounters once for efficient readmission lookups.
CREATE TEMP TABLE encounter_stage
ON COMMIT DROP
AS
SELECT
    encounter_id,
    patient_id,
    admission_date,
    discharge_date,
    specialty_id
FROM clinical_3x.encounters;

-- Support patient and admission-date lookups.
CREATE INDEX encounter_stage_patient_admission_idx
ON encounter_stage (
    patient_id,
    admission_date,
    encounter_id
);

ANALYZE encounter_stage;

-- Find the earliest encounter within 30 days after discharge.
INSERT INTO reporting_3x.fact_readmission (
    source_patient_id,
    source_specialty_id,
    patient_key,
    specialty_key,
    index_encounter_id,
    next_encounter_id,
    discharge_date_key,
    next_encounter_date_key,
    days_to_readmission,
    is_eligible,
    eligibility_status,
    readmitted_within_30_days,
    definition_version
)
SELECT
    e.patient_id,
    e.specialty_id,
    COALESCE(p.patient_key, 0),
    COALESCE(s.specialty_key, 0),
    e.encounter_id,
    next_e.encounter_id,
    COALESCE(discharge_dt.date_key, 0),
    COALESCE(next_dt.date_key, 0),

    CASE
        WHEN next_e.encounter_id IS NOT NULL
        THEN next_e.admission_date - e.discharge_date
        ELSE NULL
    END,

    (
        p.patient_key IS NOT NULL
        AND e.admission_date IS NOT NULL
        AND e.discharge_date IS NOT NULL
        AND e.discharge_date >= e.admission_date
    ),

    CASE
        WHEN p.patient_key IS NULL
            THEN 'patient_unresolved'
        WHEN e.admission_date IS NULL
            THEN 'missing_admission_date'
        WHEN e.discharge_date IS NULL
            THEN 'missing_discharge_date'
        WHEN e.discharge_date < e.admission_date
            THEN 'invalid_date_range'
        ELSE 'eligible'
    END,

    CASE
        WHEN p.patient_key IS NULL
            OR e.admission_date IS NULL
            OR e.discharge_date IS NULL
            OR e.discharge_date < e.admission_date
            THEN NULL
        WHEN next_e.encounter_id IS NOT NULL
            THEN TRUE
        ELSE FALSE
    END,

    'v1_provisional'

FROM encounter_stage e

LEFT JOIN reporting_3x.dim_patient p
    ON p.patient_id = e.patient_id

LEFT JOIN reporting_3x.dim_specialty s
    ON s.specialty_id = e.specialty_id

LEFT JOIN reporting_3x.dim_date discharge_dt
    ON discharge_dt.full_date = e.discharge_date

LEFT JOIN LATERAL (
    SELECT
        subsequent.encounter_id,
        subsequent.admission_date
    FROM encounter_stage subsequent
    WHERE subsequent.patient_id = e.patient_id
        AND e.patient_id IS NOT NULL
        AND e.admission_date IS NOT NULL
        AND e.discharge_date IS NOT NULL
        AND e.discharge_date >= e.admission_date
        AND subsequent.admission_date > e.discharge_date
        AND subsequent.admission_date <= e.discharge_date + 30
    ORDER BY
        subsequent.admission_date,
        subsequent.encounter_id
    LIMIT 1
) next_e ON TRUE

LEFT JOIN reporting_3x.dim_date next_dt
    ON next_dt.full_date = next_e.admission_date

ON CONFLICT (index_encounter_id)
DO UPDATE SET
    source_patient_id = EXCLUDED.source_patient_id,
    source_specialty_id = EXCLUDED.source_specialty_id,
    patient_key = EXCLUDED.patient_key,
    specialty_key = EXCLUDED.specialty_key,
    next_encounter_id = EXCLUDED.next_encounter_id,
    discharge_date_key = EXCLUDED.discharge_date_key,
    next_encounter_date_key = EXCLUDED.next_encounter_date_key,
    days_to_readmission = EXCLUDED.days_to_readmission,
    is_eligible = EXCLUDED.is_eligible,
    eligibility_status = EXCLUDED.eligibility_status,
    readmitted_within_30_days = EXCLUDED.readmitted_within_30_days,
    definition_version = EXCLUDED.definition_version;



-- =====================================================
-- SECTION 11: REMOVE STALE FACT RECORDS
-- Remove reporting records no longer present in source.
-- =====================================================

DELETE FROM reporting_3x.fact_encounter f
WHERE NOT EXISTS (
    SELECT 1
    FROM clinical_3x.encounters e
    WHERE e.encounter_id = f.encounter_id
);

DELETE FROM reporting_3x.fact_diagnosis f
WHERE NOT EXISTS (
    SELECT 1
    FROM clinical_3x.diagnoses d
    WHERE d.diagnosis_id = f.diagnosis_id
);

DELETE FROM reporting_3x.fact_procedure f
WHERE NOT EXISTS (
    SELECT 1
    FROM clinical_3x.procedures p
    WHERE p.procedure_id = f.procedure_id
);

DELETE FROM reporting_3x.fact_billing f
WHERE NOT EXISTS (
    SELECT 1
    FROM clinical_3x.billing b
    WHERE b.billing_id = f.billing_id
);

DELETE FROM reporting_3x.fact_readmission f
WHERE NOT EXISTS (
    SELECT 1
    FROM clinical_3x.encounters e
    WHERE e.encounter_id = f.index_encounter_id
);


-- =====================================================
-- SECTION 12: UPDATE REPORTING STATISTICS
-- =====================================================

ANALYZE reporting_3x.dim_patient;
ANALYZE reporting_3x.dim_department;
ANALYZE reporting_3x.dim_specialty;
ANALYZE reporting_3x.dim_date;
ANALYZE reporting_3x.dim_provider;

ANALYZE reporting_3x.fact_encounter;
ANALYZE reporting_3x.fact_diagnosis;
ANALYZE reporting_3x.fact_procedure;
ANALYZE reporting_3x.fact_billing;
ANALYZE reporting_3x.fact_readmission;

COMMIT;
