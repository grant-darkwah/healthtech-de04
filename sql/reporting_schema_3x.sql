
BEGIN;

CREATE SCHEMA IF NOT EXISTS reporting_3x;

-- =====================================================
-- DIMENSION TABLES
-- =====================================================

CREATE TABLE reporting_3x.dim_patient (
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

CREATE TABLE reporting_3x.dim_department (
    department_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    department_id INTEGER UNIQUE,
    department_name VARCHAR(150),
    hospital_id INTEGER,
    hospital_name VARCHAR(150)
);

CREATE TABLE reporting_3x.dim_specialty (
    specialty_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    specialty_id INTEGER UNIQUE,
    specialty_name VARCHAR(150)
);

CREATE TABLE reporting_3x.dim_date (
    date_key INTEGER PRIMARY KEY,
    full_date DATE UNIQUE NOT NULL,
    day_number INTEGER NOT NULL,
    day_name VARCHAR(15) NOT NULL,
    month_number INTEGER NOT NULL,
    month_name VARCHAR(15) NOT NULL,
    quarter_number INTEGER NOT NULL,
    year_number INTEGER NOT NULL
);

CREATE TABLE reporting_3x.dim_provider (
    provider_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider_id INTEGER,
    full_name VARCHAR(150),

    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_specialty(specialty_key),
    department_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_department(department_key),

    npi VARCHAR(20),
    active BOOLEAN,
    hired_at DATE,

    valid_from DATE NOT NULL,
    valid_to DATE NOT NULL DEFAULT DATE '9999-12-31',
    is_current BOOLEAN NOT NULL DEFAULT TRUE,

    CHECK (valid_from <= valid_to)
);

CREATE UNIQUE INDEX uq_dim_provider_current_3x
ON reporting_3x.dim_provider (provider_id)
WHERE is_current = TRUE;

CREATE INDEX idx_dim_provider_history_3x
ON reporting_3x.dim_provider (provider_id, valid_from, valid_to);


-- =====================================================
-- UNKNOWN DIMENSION MEMBERS
-- =====================================================

INSERT INTO reporting_3x.dim_patient (
    patient_key, patient_id, first_name, last_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown', 'Unknown');

INSERT INTO reporting_3x.dim_department (
    department_key, department_id, department_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown');

INSERT INTO reporting_3x.dim_specialty (
    specialty_key, specialty_id, specialty_name
)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Unknown');

INSERT INTO reporting_3x.dim_provider (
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
    0, NULL, 'Unknown', 0, 0, FALSE,
    DATE '0001-01-01', DATE '9999-12-31', FALSE
);

INSERT INTO reporting_3x.dim_date (
    date_key, full_date, day_number, day_name,
    month_number, month_name, quarter_number, year_number
)
VALUES (
    0, DATE '0001-01-01', 0, 'Unknown',
    0, 'Unknown', 0, 0
);


-- =====================================================
-- FACT TABLES
-- =====================================================

CREATE TABLE reporting_3x.fact_encounter (
    encounter_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    encounter_id INTEGER NOT NULL UNIQUE,

    source_patient_id INTEGER,
    source_provider_id INTEGER,
    source_specialty_id INTEGER,
    source_department_id INTEGER,

    patient_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_patient(patient_key),
    provider_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_provider(provider_key),
    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_specialty(specialty_key),
    department_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_department(department_key),

    admission_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key),
    discharge_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key),

    admission_date DATE,
    discharge_date DATE,
    visit_type VARCHAR(30),
    admission_source VARCHAR(50),
    discharge_disposition VARCHAR(50)
);

CREATE TABLE reporting_3x.fact_diagnosis (
    diagnosis_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    diagnosis_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,
    diagnosis_code VARCHAR(20),
    diagnosis_description TEXT,
    is_primary BOOLEAN,
    diagnosed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key)
);

CREATE TABLE reporting_3x.fact_procedure (
    procedure_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    procedure_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,
    source_provider_id INTEGER,
    provider_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_provider(provider_key),
    procedure_code VARCHAR(20),
    procedure_description TEXT,
    performed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key)
);

CREATE TABLE reporting_3x.fact_billing (
    billing_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    billing_id INTEGER NOT NULL UNIQUE,
    encounter_id INTEGER NOT NULL,
    source_specialty_id INTEGER,
    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_specialty(specialty_key),
    billed_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key),
    charge_amount NUMERIC(12,2),
    paid_amount NUMERIC(12,2),
    payer_type VARCHAR(50),
    payment_status VARCHAR(30)
);

CREATE TABLE reporting_3x.fact_readmission (
    readmission_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_patient_id INTEGER,
    source_specialty_id INTEGER,
    patient_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_patient(patient_key),
    specialty_key BIGINT NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_specialty(specialty_key),
    index_encounter_id INTEGER NOT NULL UNIQUE,
    next_encounter_id INTEGER,
    discharge_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key),
    next_encounter_date_key INTEGER NOT NULL DEFAULT 0
        REFERENCES reporting_3x.dim_date(date_key),
    days_to_readmission INTEGER,
    is_eligible BOOLEAN NOT NULL,
    eligibility_status VARCHAR(50) NOT NULL,
    readmitted_within_30_days BOOLEAN,
    definition_version VARCHAR(20) NOT NULL
);


-- =====================================================
-- REPORTING INDEXES
-- =====================================================

CREATE INDEX idx_fact_encounter_specialty_3x
ON reporting_3x.fact_encounter (specialty_key);

CREATE INDEX idx_fact_encounter_patient_3x
ON reporting_3x.fact_encounter (patient_key);

CREATE INDEX idx_fact_encounter_admission_date_3x
ON reporting_3x.fact_encounter (admission_date_key);

CREATE INDEX idx_fact_encounter_discharge_date_3x
ON reporting_3x.fact_encounter (discharge_date_key);

CREATE INDEX idx_fact_diagnosis_encounter_3x
ON reporting_3x.fact_diagnosis (encounter_id);

CREATE INDEX idx_fact_procedure_encounter_3x
ON reporting_3x.fact_procedure (encounter_id);

CREATE INDEX idx_fact_billing_encounter_3x
ON reporting_3x.fact_billing (encounter_id);

CREATE INDEX idx_fact_billing_specialty_date_3x
ON reporting_3x.fact_billing (specialty_key, billed_date_key);

CREATE INDEX idx_fact_readmission_specialty_3x
ON reporting_3x.fact_readmission (specialty_key);

CREATE INDEX idx_fact_readmission_patient_3x
ON reporting_3x.fact_readmission (patient_key);

COMMIT;
