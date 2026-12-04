# HealthTech Analytics

## 1. Project Overview

HealthTech Analytics is a healthcare data modelling and storage project developed as part of the Data Modelling and Storage module.

The project investigates an existing clinical relational database, evaluates its design, and develops an analytical reporting layer using PostgreSQL.

The objective is to demonstrate relational database design, dimensional modelling, transaction management, storage technology evaluation, and query performance optimisation.

## 2. Project Objectives

The project aims to:

- Analyse and evaluate the existing clinical database schema.
- Identify normalisation and data integrity issues.
- Develop source and reporting Entity Relationship Diagrams (ERDs).
- Design and implement a dimensional reporting model.
- Demonstrate reliable database operations and refresh processes.
- Evaluate relational and NoSQL storage approaches.
- Investigate indexing and query performance.
- Implement and evaluate an additional technical improvement.

## 3. Technology Stack

| Technology | Purpose |
|---|---|
| PostgreSQL 16 | Relational database |
| Docker | Database containerisation |
| Docker Compose | Environment configuration |
| Python 3.14 | Data processing and scaling |
| Pandas | Dataset manipulation |
| Git | Version control |
| VS Code | Development environment |
| DBML / dbdiagram.io | Database modelling |

## 4. Repository Structure

```text
healthtech-de04/
│
├── data/
│   ├── billing.csv
│   ├── departments.csv
│   ├── diagnoses.csv
│   ├── encounters.csv
│   ├── patients.csv
│   ├── procedures.csv
│   ├── providers.csv
│   ├── specialties.csv
│   └── generated/
│
├── modelling/
│
├── reporting/
│
├── scripts/
│
├── tests/
│
├── docs/
│   ├── adr/
│   ├── architecture/
│   └── benchmarks/
│
├── .env
├── .env.example
├── .gitignore
├── compose.yaml
├── load.sql
├── schema.sql
└── README.md
```

## 5. Source Dataset

The project uses eight supplied CSV extracts:

| Dataset | Description |
|---|---|
| patients | Patient demographic information |
| providers | Healthcare provider information |
| departments | Hospital department information |
| specialties | Medical specialties |
| encounters | Patient healthcare encounters |
| diagnoses | Clinical diagnoses |
| procedures | Medical procedures |
| billing | Encounter billing information |

The original CSV files are preserved as the baseline dataset.

Generated datasets will be stored separately under `data/generated/`.

Generated data and sensitive environment credentials must not be committed to Git.

## 6. Database Environment

The project uses PostgreSQL 16 running inside Docker.

| Configuration | Value |
|---|---|
| Container | healthtech-db |
| Database | healthtech |
| Database user | healthtech_admin |
| Host | 127.0.0.1 |
| Port | 5434 |
| CPU limit | 1 CPU |
| Memory limit | 1 GiB |
| Shared buffers | 128 MB |

Database credentials are maintained in the local `.env` file.

### Start the database

```bash
docker compose up -d
```

### Check database status

```bash
docker compose ps
```

### Connect to PostgreSQL

```bash
docker exec -it healthtech-db \
  psql -U healthtech_admin -d healthtech
```

## 8. Data Protection and Reproducibility

The following principles apply throughout the project:

1. Original source CSV files must remain unchanged.
2. Generated datasets must remain separate from original extracts.
3. Database credentials must not be committed to Git.
4. Generated datasets must be reproducible.
5. Referential integrity must be validated.
6. Database changes must be documented.
7. Performance comparisons must use documented test conditions.

## 9. Project Status

Current stage: Environment preparation and project documentation.

The next stage is source database analysis, followed by dataset scaling and dimensional modelling.

---

**Project:** HealthTech Analytics  
**Module:** Data Modelling and Storage  
**Database:** PostgreSQL 16
