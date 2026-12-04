-- Phase 3: Reporting Layer
-- Creates reporting tables without modifying the clinical schema.
-- Run once when initializing an empty reporting schema.
-- Data refreshes will be handled separately by the loading process.

BEGIN;

CREATE SCHEMA IF NOT EXISTS reporting;

-- =====================================================
-- DIMENSION TABLES
-- =====================================================

-- 1. Patient dimension
CREATE TABLE reporting.dim_patient (
    patient_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id INTEGER UNIQUE,
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    date_of_birth DATE,
    sex VARCHAR(20),
    city VARCHAR(100),
    region VARCHAR(100),
    registered_at DATE
);

-- 2. Department dimension
CREATE TABLE reporting.dim_department (
    department_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    department_id INTEGER UNIQUE,
    department_name VARCHAR(150),
    hospital_id INTEGER,
    hospital_name VARCHAR(150)
);

-- 3. Specialty dimension
CREATE TABLE reporting.dim_specialty (
    specialty_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    specialty_id INTEGER UNIQUE,
    specialty_name VARCHAR(150)
);

-- 4. Date dimension
-- Date key 0 is reserved for unknown dates.
CREATE TABLE reporting.dim_date (
    date_key INTEGER PRIMARY KEY,
    full_date DATE UNIQUE NOT NULL,
    day_number INTEGER NOT NULL,
    day_name VARCHAR(15) NOT NULL,
    month_number INTEGER NOT NULL,
    month_name VARCHAR(15) NOT NULL,
    quarter_number INTEGER NOT NULL,
    year_number INTEGER NOT NULL
);

-- 5. Provider dimension with SCD Type 2 department history.
-- valid_from for the initial assignment must be the reporting
-- implementation date, not the provider's hire date.
-- Earlier department assignments cannot be inferred from the source.
CREATE TABLE reporting.dim_provider (
    provider_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider_id INTEGER,
    full_name VARCHAR(150),

    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_specialty(specialty_key),
    department_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_department(department_key),

    npi VARCHAR(20),
    active BOOLEAN,
    hired_at DATE,

    valid_from DATE NOT NULL,
    valid_to DATE NOT NULL DEFAULT DATE '9999-12-31',
    is_current BOOLEAN NOT NULL DEFAULT TRUE,

    CHECK (valid_from <= valid_to)
);

-- Each provider can have only one current version.
CREATE UNIQUE INDEX uq_dim_provider_current
ON reporting.dim_provider (provider_id)
WHERE is_current = TRUE;

-- Supports historical provider-version lookups.
CREATE INDEX idx_dim_provider_history
ON reporting.dim_provider (provider_id, valid_from, valid_to);


-- =====================================================
-- UNKNOWN DIMENSION MEMBERS
-- Surrogate key 0 represents an unresolved source record.
-- =====================================================

INSERT INTO reporting.dim_patient (
    patient_key, patient_id, first_name, last_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown', 'Unknown');

INSERT INTO reporting.dim_department (
    department_key, department_id, department_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown');

INSERT INTO reporting.dim_specialty (
    specialty_key, specialty_id, specialty_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown');

INSERT INTO reporting.dim_provider (
    provider_key,
    provider_id,
    full_name,
    specialty_key,
    department_key,
    active,
    valid_from,
    valid_to,
    is_current
)
OVERRIDING SYSTEM VALUE
VALUES (
    0,
    NULL,
    'Unknown',
    0,
    0,
    FALSE,
    DATE '0001-01-01',
    DATE '9999-12-31',
    FALSE
);

INSERT INTO reporting.dim_date (
    date_key,
    full_date,
    day_number,
    day_name,
    month_number,
    month_name,
    quarter_number,
    year_number
)
VALUES (
    0,
    DATE '0001-01-01',
    0,
    'Unknown',
    0,
    'Unknown',
    0,
    0
);


-- =====================================================
-- FACT TABLES
-- =====================================================

-- 1. Encounter fact: one row per encounter.
-- Source identifiers are retained for traceability.
CREATE TABLE reporting.fact_encounter (
    encounter_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    encounter_id INTEGER NOT NULL UNIQUE,

    source_patient_id INTEGER,
    source_provider_id INTEGER,
    source_specialty_id INTEGER,
    source_department_id INTEGER,

    patient_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_patient(patient_key),
    provider_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_provider(provider_key),
    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_specialty(specialty_key),
    department_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_department(department_key),

    admission_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key),
    discharge_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key),

    admission_date DATE,
    discharge_date DATE,
    visit_type VARCHAR(30),
    admission_source VARCHAR(50),
    discharge_disposition VARCHAR(50)
);

-- 2. Diagnosis fact: one row per diagnosis record.
CREATE TABLE reporting.fact_diagnosis (
    diagnosis_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    diagnosis_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,

    diagnosis_code VARCHAR(20),
    diagnosis_description TEXT,
    is_primary BOOLEAN,

    diagnosed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key)
);

-- 3. Procedure fact: one row per procedure record.
CREATE TABLE reporting.fact_procedure (
    procedure_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    procedure_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,

    source_provider_id INTEGER,

    provider_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_provider(provider_key),

    procedure_code VARCHAR(20),
    procedure_description TEXT,

    performed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key)
);

-- 4. Billing fact: one row per billing record.
CREATE TABLE reporting.fact_billing (
    billing_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    billing_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,

    source_specialty_id INTEGER,

    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_specialty(specialty_key),

    billed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key),

    charge_amount NUMERIC(12,2),
    paid_amount NUMERIC(12,2),
    payer_type VARCHAR(50),
    payment_status VARCHAR(30)
);

-- 5. Readmission fact: one row per discharge evaluated.
CREATE TABLE reporting.fact_readmission (
    readmission_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    source_patient_id INTEGER,
    source_specialty_id INTEGER,

    patient_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_patient(patient_key),
    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting.dim_specialty(specialty_key),

    index_encounter_id INTEGER NOT NULL UNIQUE,
    next_encounter_id INTEGER,

    discharge_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key),
    next_encounter_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting.dim_date(date_key),

    days_to_readmission INTEGER,
    is_eligible BOOLEAN NOT NULL,
    eligibility_status VARCHAR(50) NOT NULL,
    readmitted_within_30_days BOOLEAN,
    definition_version VARCHAR(20) NOT NULL
);


-- =====================================================
-- REPORTING INDEXES
-- =====================================================

-- Encounter reporting
CREATE INDEX idx_fact_encounter_specialty
ON reporting.fact_encounter (specialty_key);

CREATE INDEX idx_fact_encounter_patient
ON reporting.fact_encounter (patient_key);

CREATE INDEX idx_fact_encounter_admission_date
ON reporting.fact_encounter (admission_date_key);

CREATE INDEX idx_fact_encounter_discharge_date
ON reporting.fact_encounter (discharge_date_key);

-- Diagnosis and procedure combinations
CREATE INDEX idx_fact_diagnosis_encounter
ON reporting.fact_diagnosis (encounter_id);

CREATE INDEX idx_fact_procedure_encounter
ON reporting.fact_procedure (encounter_id);

-- Billing reporting
CREATE INDEX idx_fact_billing_encounter
ON reporting.fact_billing (encounter_id);

CREATE INDEX idx_fact_billing_specialty_date
ON reporting.fact_billing (specialty_key, billed_date_key);

-- Readmission reporting
CREATE INDEX idx_fact_readmission_specialty
ON reporting.fact_readmission (specialty_key);

CREATE INDEX idx_fact_readmission_patient
ON reporting.fact_readmission (patient_key);

COMMIT;