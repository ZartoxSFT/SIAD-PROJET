from __future__ import annotations

import subprocess
import sys
import os
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DB_PROPERTIES = PROJECT_ROOT / "db.properties"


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


def run_command(command: list[str], env: dict[str, str]) -> int:
    print(f"$ {' '.join(command)}")
    completed = subprocess.run(command, cwd=PROJECT_ROOT, env=env)
    return completed.returncode


def main() -> int:
    env = dbt_environment()
    commands = [
        ["dbt", "run", "--profiles-dir", "."],
        ["dbt", "test", "--profiles-dir", "."],
    ]

    for command in commands:
        status = run_command(command, env)
        if status != 0:
            return status

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
