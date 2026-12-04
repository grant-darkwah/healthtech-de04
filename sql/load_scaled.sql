
-- Load the generated 3x dataset into the clinical_3x schema.
-- Run from the project root after creating the scaled schema.

\set ON_ERROR_STOP on
\timing on
SET search_path TO clinical_3x, public;

\copy specialties (specialty_id, specialty_name) FROM 'data/generated/specialties.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy departments (department_id, department_name, hospital_id, hospital_name) FROM 'data/generated/departments.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy providers (provider_id, full_name, specialty_id, department_id, npi, active, hired_at) FROM 'data/generated/providers.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy patients (patient_id, first_name, last_name, date_of_birth, sex, city, region, registered_at) FROM 'data/generated/patients.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy encounters (encounter_id, patient_id, provider_id, department_id, visit_type, admission_date, discharge_date, admission_source, discharge_disposition, specialty_id) FROM 'data/generated/encounters.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy diagnoses (diagnosis_id, encounter_id, icd10_code, icd10_description, is_primary, diagnosed_at) FROM 'data/generated/diagnoses.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy procedures (procedure_id, encounter_id, cpt_code, cpt_description, performed_at, provider_id) FROM 'data/generated/procedures.csv' WITH (FORMAT csv, HEADER true, NULL '')
\copy billing (billing_id, encounter_id, charge_amount, payer_type, billed_at, paid_amount, payment_status) FROM 'data/generated/billing.csv' WITH (FORMAT csv, HEADER true, NULL '')

ANALYZE;

SELECT 'specialties' AS table_name, count(*) FROM specialties
UNION ALL SELECT 'departments', count(*) FROM departments
UNION ALL SELECT 'providers', count(*) FROM providers
UNION ALL SELECT 'patients', count(*) FROM patients
UNION ALL SELECT 'encounters', count(*) FROM encounters
UNION ALL SELECT 'diagnoses', count(*) FROM diagnoses
UNION ALL SELECT 'procedures', count(*) FROM procedures
UNION ALL SELECT 'billing', count(*) FROM billing
ORDER BY 1;
