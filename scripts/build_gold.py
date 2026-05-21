from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

import psycopg2
from psycopg2 import sql


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CONFIG_PATH = PROJECT_ROOT / "db.properties"
DEFAULT_SQL_PATH = PROJECT_ROOT / "sql" / "gold.sql"

REQUIRED_SILVER_TABLES = {
    "silver_adhesion",
    "silver_beneficiaire",
    "silver_classification_cnn",
    "silver_dept_region",
    "silver_meteo",
    "silver_prestations",
}


def read_db_properties(path: Path) -> dict[str, str]:
    if not path.exists():
        raise FileNotFoundError(f"Configuration file not found: {path}")

    config: dict[str, str] = {}
    pattern = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$")

    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue

        match = pattern.match(line)
        if not match:
            raise ValueError(f"Invalid config line in {path}: {line}")

        key, value = match.groups()
        config[key] = value.strip().strip("\"'")

    missing = {"host", "user", "password", "database"} - set(config)
    if missing:
        raise ValueError(f"Missing database config keys: {', '.join(sorted(missing))}")

    return config


def connect(config: dict[str, str]):
    return psycopg2.connect(
        host=config["host"],
        user=config["user"],
        password=config["password"],
        dbname=config["database"],
        port=config.get("port", "5432"),
    )


def fetch_silver_tables(cursor) -> set[str]:
    cursor.execute(
        """
        SELECT table_name
        FROM information_schema.tables
        WHERE table_schema = 'silver'
          AND table_type = 'BASE TABLE'
        ORDER BY table_name;
        """
    )
    return {row[0] for row in cursor.fetchall()}


def recreate_schema(cursor, schema: str) -> None:
    cursor.execute(
        sql.SQL("DROP SCHEMA IF EXISTS {} CASCADE;").format(sql.Identifier(schema))
    )
    cursor.execute(sql.SQL("CREATE SCHEMA {};").format(sql.Identifier(schema)))


def ensure_schema(cursor, schema: str) -> None:
    cursor.execute(sql.SQL("CREATE SCHEMA IF NOT EXISTS {};").format(sql.Identifier(schema)))


def run_gold_sql(cursor, sql_path: Path) -> None:
    if not sql_path.exists():
        raise FileNotFoundError(f"Gold SQL file not found: {sql_path}")

    cursor.execute(sql_path.read_text(encoding="utf-8"))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Build the gold layer from the silver schema."
    )
    parser.add_argument(
        "--config",
        type=Path,
        default=DEFAULT_CONFIG_PATH,
        help="Path to db.properties.",
    )
    parser.add_argument(
        "--sql",
        type=Path,
        default=DEFAULT_SQL_PATH,
        help="Path to the gold SQL script.",
    )
    parser.add_argument(
        "--schema",
        default="gold",
        help="Target schema to create and fill.",
    )
    parser.add_argument(
        "--no-drop",
        action="store_true",
        help="Do not drop the target schema before running the SQL.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    config = read_db_properties(args.config)

    print(f"Connecting to database {config['database']} on {config['host']}...")

    try:
        with connect(config) as connection:
            with connection.cursor() as cursor:
                silver_tables = fetch_silver_tables(cursor)
                missing_tables = REQUIRED_SILVER_TABLES - silver_tables

                print("Silver tables found:")
                for table_name in sorted(silver_tables):
                    print(f"  - silver.{table_name}")

                if missing_tables:
                    missing = ", ".join(f"silver.{name}" for name in sorted(missing_tables))
                    raise RuntimeError(f"Missing required silver tables: {missing}")

                if args.no_drop:
                    print(f"Ensuring schema {args.schema} exists...")
                    ensure_schema(cursor, args.schema)
                else:
                    print(f"Recreating schema {args.schema}...")
                    recreate_schema(cursor, args.schema)

                print(f"Running {args.sql}...")
                run_gold_sql(cursor, args.sql)

        print("Gold layer built successfully.")
        return 0
    except Exception as exc:
        print(f"Gold build failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
