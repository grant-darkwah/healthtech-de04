#!/usr/bin/env python3
"""
HealthTech DE04 - Dataset Scaling Script

Scales the eight source CSV files while preserving:
- Primary-key uniqueness
- Relationships between copied records
- Existing orphan foreign-key references
- NULL foreign-key values

Original CSV files remain unchanged.
Generated files are written to data/generated/.
"""

import argparse
import csv
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"
OUTPUT_DIR = DATA_DIR / "generated"


# Primary key for each source table.
PRIMARY_KEYS = {
    "patients": "patient_id",
    "providers": "provider_id",
    "departments": "department_id",
    "specialties": "specialty_id",
    "encounters": "encounter_id",
    "diagnoses": "diagnosis_id",
    "procedures": "procedure_id",
    "billing": "billing_id",
}


# Foreign-key relationships in the source data.
FOREIGN_KEYS = {
    "encounters": {
        "patient_id": "patients",
        "provider_id": "providers",
        "department_id": "departments",
        "specialty_id": "specialties",
    },
    "diagnoses": {
        "encounter_id": "encounters",
    },
    "procedures": {
        "encounter_id": "encounters",
        "provider_id": "providers",
    },
    "billing": {
        "encounter_id": "encounters",
    },
}


def read_source_ids():
    """Read source primary keys and determine their maximum values."""

    source_ids = {}
    maxima = {}

    for table, primary_key in PRIMARY_KEYS.items():
        path = DATA_DIR / f"{table}.csv"

        if not path.exists():
            raise FileNotFoundError(f"Source file not found: {path}")

        ids = set()

        with path.open("r", newline="", encoding="utf-8-sig") as file:
            reader = csv.DictReader(file)

            if primary_key not in (reader.fieldnames or []):
                raise ValueError(f"Missing column {primary_key} in {path}")

            for row_number, row in enumerate(reader, start=2):
                value = row[primary_key].strip()

                if not value:
                    raise ValueError(f"Missing primary key in {path}, row {row_number}")

                record_id = int(value)

                if record_id in ids:
                    raise ValueError(f"Duplicate primary key {record_id} in {path}")

                ids.add(record_id)

        if not ids:
            raise ValueError(f"No records found in {path}")

        source_ids[table] = ids
        maxima[table] = max(ids)

    return source_ids, maxima


def find_orphan_ids(source_ids):
    """
    Identify foreign-key values without matching parent records.

    This allows generated copies to preserve existing orphan
    references rather than accidentally correcting them.
    """

    orphan_ids = {table: set() for table in PRIMARY_KEYS}

    for child_table, relationships in FOREIGN_KEYS.items():
        path = DATA_DIR / f"{child_table}.csv"

        with path.open("r", newline="", encoding="utf-8-sig") as file:
            reader = csv.DictReader(file)

            for row in reader:
                for column, parent_table in relationships.items():
                    value = row[column].strip()

                    if not value:
                        continue

                    foreign_id = int(value)

                    if foreign_id not in source_ids[parent_table]:
                        orphan_ids[parent_table].add(foreign_id)

    return orphan_ids


def create_orphan_maps(factor, maxima, orphan_ids):
    """Assign consistent replacement IDs to orphan references."""

    orphan_maps = {}

    for table in PRIMARY_KEYS:
        first_id = factor * (maxima[table] + 1)

        orphan_maps[table] = {
            old_id: first_id + index
            for index, old_id in enumerate(sorted(orphan_ids[table]))
        }

    return orphan_maps


def scale_table(
    table,
    factor,
    source_ids,
    maxima,
    orphan_maps,
):
    """
    Write the original rows and their scaled copies.

    Original rows retain their IDs. Each additional copy receives
    new primary keys and corresponding foreign-key references.
    """

    source = DATA_DIR / f"{table}.csv"
    destination = OUTPUT_DIR / f"{table}.csv"

    primary_key = PRIMARY_KEYS[table]
    relationships = FOREIGN_KEYS.get(table, {})

    with source.open("r", newline="", encoding="utf-8-sig") as input_file:
        reader = csv.DictReader(input_file)

        with destination.open("w", newline="", encoding="utf-8") as output_file:
            writer = csv.DictWriter(
                output_file,
                fieldnames=reader.fieldnames,
            )

            writer.writeheader()

            for row in reader:
                original_id = int(row[primary_key])

                for copy_number in range(factor):
                    new_row = row.copy()

                    if copy_number > 0:
                        # Generate a unique primary key.
                        new_row[primary_key] = str(
                            original_id + copy_number * (maxima[table] + 1)
                        )

                        # Remap foreign keys to the matching
                        # copy of each parent record.
                        for column, parent_table in relationships.items():
                            value = row[column].strip()

                            # Preserve NULL references.
                            if not value:
                                continue

                            old_id = int(value)

                            if old_id in source_ids[parent_table]:
                                new_row[column] = str(
                                    old_id + copy_number * (maxima[parent_table] + 1)
                                )

                            else:
                                # Preserve orphan status using
                                # a replacement ID with no parent.
                                new_row[column] = str(orphan_maps[parent_table][old_id])

                    writer.writerow(new_row)

    print(f"Generated: {destination}")


def validate_output(factor, source_ids):
    """Validate generated row counts and primary-key uniqueness."""

    print("\nVALIDATION RESULTS")
    print("-" * 55)

    for table, primary_key in PRIMARY_KEYS.items():
        path = OUTPUT_DIR / f"{table}.csv"

        generated_ids = set()
        row_count = 0

        with path.open("r", newline="", encoding="utf-8-sig") as file:
            reader = csv.DictReader(file)

            for row in reader:
                row_count += 1
                record_id = int(row[primary_key])

                if record_id in generated_ids:
                    raise ValueError(f"Duplicate generated key in {table}: {record_id}")

                generated_ids.add(record_id)

        expected_count = len(source_ids[table]) * factor

        if row_count != expected_count:
            raise ValueError(
                f"{table}: expected {expected_count} rows, found {row_count}"
            )

        print(f"{table:<15} {row_count:>10,} rows | Primary keys unique: YES")

    print("-" * 55)
    print("All row-count and primary-key checks passed.")


def main():
    parser = argparse.ArgumentParser(
        description=("Scale HealthTech CSV datasets for database performance testing.")
    )

    parser.add_argument(
        "--factor",
        type=int,
        default=1,
        help=(
            "Dataset multiplier. Default is 1x; use --factor 3 for the lab's 3x test."
        ),
    )

    args = parser.parse_args()

    if args.factor < 1:
        parser.error("Scale factor must be at least 1.")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    print(f"Starting dataset scaling: {args.factor}x")

    source_ids, maxima = read_source_ids()

    orphan_ids = find_orphan_ids(source_ids)

    orphan_maps = create_orphan_maps(
        args.factor,
        maxima,
        orphan_ids,
    )

    for table in PRIMARY_KEYS:
        scale_table(
            table,
            args.factor,
            source_ids,
            maxima,
            orphan_maps,
        )

    validate_output(args.factor, source_ids)

    print(f"\nDataset scaling completed successfully.")
    print(f"Scale factor: {args.factor}x")
    print(f"Output directory: {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
