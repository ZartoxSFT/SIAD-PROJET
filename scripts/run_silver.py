from __future__ import annotations

import subprocess
import sys
import os
import shutil
import importlib.util
import argparse
from pathlib import Path

import psycopg2


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DB_PROPERTIES = PROJECT_ROOT / "db.properties"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Build and test the dbt silver layer."
    )
    parser.add_argument(
        "--run-only",
        action="store_true",
        help="Run only dbt run, without dbt test.",
    )
    parser.add_argument(
        "--test-only",
        action="store_true",
        help="Run only dbt test, without rebuilding the silver tables.",
    )
    return parser.parse_args()


def read_db_properties() -> dict[str, str]:
    config: dict[str, str] = {}

    if not DB_PROPERTIES.exists():
        return config

    for line in DB_PROPERTIES.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue

        key, separator, value = line.partition("=")
        if separator:
            config[key.strip()] = value.strip().strip("\"'")

    return config


def dbt_environment() -> dict[str, str]:
    config = read_db_properties()
    env = os.environ.copy()

    mapping = {
        "SIAD_DB_HOST": "host",
        "SIAD_DB_USER": "user",
        "SIAD_DB_PASSWORD": "password",
        "SIAD_DB_PORT": "port",
        "SIAD_DB_NAME": "database",
    }

    for env_key, config_key in mapping.items():
        if env_key not in env and config.get(config_key):
            env[env_key] = config[config_key]

    return env


def validate_database_connection(config: dict[str, str]) -> bool:
    required = {"host", "user", "password", "database"}
    missing = sorted(required - set(config))
    if missing:
        print(
            f"Missing database properties: {', '.join(missing)}",
            file=sys.stderr,
        )
        return False

    try:
        connection = psycopg2.connect(
            host=config["host"],
            user=config["user"],
            password=config["password"],
            dbname=config["database"],
            port=config.get("port", "5432"),
        )
        connection.close()
        return True
    except UnicodeDecodeError:
        print(
            "Could not decode PostgreSQL's connection error message. "
            "This usually happens when authentication fails and the local "
            "PostgreSQL error is encoded with Windows accents. Check the "
            "user/password/database values in db.properties.",
            file=sys.stderr,
        )
        return False
    except Exception as exc:
        print(f"Database connection failed: {exc}", file=sys.stderr)
        return False


def resolve_dbt_command() -> list[str] | None:
    dbt_executable = shutil.which("dbt") or shutil.which("dbt.cmd")
    if dbt_executable:
        return [dbt_executable]

    if importlib.util.find_spec("dbt") is not None:
        return [sys.executable, "-m", "dbt"]

    return None


def run_command(command: list[str], env: dict[str, str]) -> int:
    print(f"$ {' '.join(command)}", flush=True)
    try:
        completed = subprocess.run(command, cwd=PROJECT_ROOT, env=env)
    except FileNotFoundError:
        print(f"Command not found: {command[0]}", file=sys.stderr)
        return 127

    return completed.returncode


def main() -> int:
    args = parse_args()
    if args.run_only and args.test_only:
        print("--run-only and --test-only cannot be used together.", file=sys.stderr)
        return 2

    config = read_db_properties()
    if not validate_database_connection(config):
        return 1

    env = dbt_environment()
    dbt = resolve_dbt_command()
    if dbt is None:
        print(
            "dbt is not installed or is not available in PATH. "
            "Install dbt-postgres, then rerun this script.",
            file=sys.stderr,
        )
        print("Example: python -m pip install dbt-postgres", file=sys.stderr)
        return 127

    commands: list[tuple[str, list[str]]] = []
    if not args.test_only:
        commands.append(("Construction de la couche Silver", [*dbt, "run", "--profiles-dir", "."]))
    if not args.run_only:
        commands.append(("Tests de qualite Silver", [*dbt, "test", "--profiles-dir", "."]))

    for label, command in commands:
        print(f"\n=== {label} ===", flush=True)
        status = run_command(command, env)
        if status != 0:
            return status

    print("\nCouche Silver terminee avec succes.", flush=True)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
