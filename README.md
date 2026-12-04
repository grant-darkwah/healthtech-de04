# HealthTech Analytics

## 1. Project Overview

HealthTech Analytics is a healthcare data modeling and storage project developed for the **Data Modelling and Storage** module.

The project is based on a hospital network operating a PostgreSQL clinical database. The existing database supports operational activities but presents challenges for analytical reporting, including data quality issues, query performance limitations, inconsistent relationships, and incomplete historical information.

The objective is to investigate the existing clinical database and design a separate analytical reporting layer that supports management reporting without directing analytical queries to the operational clinical schema.

The project follows a practical data engineering workflow covering source database analysis, relational and dimensional modeling, ETL implementation, analytical query development, performance benchmarking, and architecture evaluation.

## 2. Project Objectives

The project aims to:

- Analyse and evaluate the existing clinical database.
- Identify data quality, referential integrity, and performance issues.
- Develop source and reporting Entity Relationship Diagrams (ERDs).
- Design and implement a dimensional reporting model.
- Implement repeatable data loading and refresh processes.
- Track provider department assignments using Slowly Changing Dimension Type 2 (SCD Type 2).
- Develop analytical queries for hospital management reporting.
- Benchmark query performance against original and scaled datasets.
- Evaluate relational and NoSQL storage approaches.
- Document architectural decisions and technical trade-offs.
- Implement an additional technical improvement supported by evidence.

## 3. Technology Stack

| Technology | Purpose |
|---|---|
| PostgreSQL 16 | Relational database and reporting storage |
| Docker | Database containerisation |
| Docker Compose | Database environment configuration |
| Python 3.14 | Dataset generation and scaling |
| Python standard library | CSV processing and data generation |
| Git | Version control |
| VS Code | Development environment |
| WSL2 Ubuntu | Linux development environment |
| DBML / dbdiagram.io | Database modelling and ERD design |

Pandas is not currently required by the dataset scaling script, which uses Python's standard library.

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
├── docs/
│   ├── adr/
│   ├── architecture/
│   ├── benchmarks/
│   ├── diagnosis/
│   └── phase-4/
│
├── modelling/
│   ├── source_erd.dbml
│   ├── source_erd.dbdiagram
│   ├── reporting_erd.dbml
│   └── reporting_erd.dbdiagram
│
├── reporting/
│
├── scripts/
│   └── scale_up.py
│
├── sql/
│   ├── schema.sql
│   ├── load.sql
│   ├── source_diagnosis.sql
│   ├── baseline_queries.sql
│   ├── scaled_schema.sql
│   ├── load_scaled.sql
│   ├── scaled_queries.sql
│   ├── reporting_schema.sql
│   ├── load_reporting.sql
│   ├── reporting_queries.sql
│   ├── reporting_schema_3x.sql
│   ├── load_reporting_3x.sql
│   └── reporting_queries_3x.sql
│
├── tests/
│
├── .env
├── .env.example
├── .gitignore
├── compose.yaml
└── README.md