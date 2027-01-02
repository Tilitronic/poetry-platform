"""Measure a lexicon build; run `pixi run --frozen python scripts/measure_build.py OUTPUT.json`."""

import argparse
import json
import platform
import resource
import shutil
import sqlite3
import time
from contextlib import closing
from datetime import UTC, datetime
from pathlib import Path

import pyarrow
import pydantic

from lexicon_data import build
from lexicon_data.contract import Claim
from lexicon_data.paths import data_dir
from lexicon_data.write import content_checksum

DEFAULT_SOURCES = ("uk-stress-txt", "uk-vesum")
SOURCES_DIR = Path(__file__).resolve().parent.parent / "sources"


def rate(rows: int, seconds: float) -> float | None:
    return rows / seconds if rows and seconds else None


def database_sizes(connection: sqlite3.Connection) -> dict[str, int] | str:
    try:
        rows = connection.execute(
            "SELECT name, SUM(pgsize) FROM dbstat GROUP BY name ORDER BY name"
        )
    except sqlite3.OperationalError:
        return "dbstat not available"
    return {name: size for name, size in rows}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--source", action="append", nargs="+", dest="source_groups")
    arguments = parser.parse_args()
    source_ids = [
        source_id for group in arguments.source_groups or [DEFAULT_SOURCES]
        for source_id in group
    ]
    root = data_dir()
    measure_dir = root / "work" / "measure"
    export_path = measure_dir / "master.sqlite"
    report: dict[str, object] = {
        "sources": {}, "largest_join": "no merge step exists yet"
    }

    shutil.rmtree(measure_dir, ignore_errors=True)
    try:
        source_exports = []
        for source_id in source_ids:
            declaration = build.read_declaration(SOURCES_DIR, source_id)
            manifest = build.read_manifest_row(SOURCES_DIR, declaration)
            raw_path = build.verify_raw_file(root, declaration, manifest)
            source_parser = build.load_parser(SOURCES_DIR, source_id)
            started_ns = time.perf_counter_ns()
            records = claims = dump_ns = validation_ns = 0
            for parsed in source_parser(raw_path):
                records += 1
                for claim in parsed.claims:
                    claims += 1
                    started_dump_ns = time.perf_counter_ns()
                    dumped = claim.model_dump()
                    dump_ns += time.perf_counter_ns() - started_dump_ns
                    started_validation_ns = time.perf_counter_ns()
                    Claim.model_validate(dumped)
                    validation_ns += time.perf_counter_ns() - started_validation_ns
            elapsed_ns = time.perf_counter_ns() - started_ns
            parsing_seconds = (elapsed_ns - dump_ns - validation_ns) / 1e9
            validation_seconds = validation_ns / 1e9
            source_report = {
                "records": records,
                "claims": claims,
                "seconds": parsing_seconds,
                "records_per_second": rate(records, parsing_seconds),
                "validation_seconds": validation_seconds,
                "validation_claims_per_second": rate(claims, validation_seconds),
            }

            started_ns = time.perf_counter_ns()
            source_export = build.parse_source(SOURCES_DIR, root, source_id)
            source_report["build_seconds"] = (time.perf_counter_ns() - started_ns) / 1e9
            source_report["parquet_bytes"] = {
                path.name: path.stat().st_size
                for path in sorted(source_export.work_dir.glob("*.parquet"))
            }
            report["sources"][source_id] = source_report
            source_exports.append(source_export)

        measure_dir.mkdir(parents=True, exist_ok=True)
        metadata_rows = build.build_rows(SOURCES_DIR, source_ids)
        started_ns = time.perf_counter_ns()
        new_checksum = build.write_export(
            export_path, source_exports, metadata_rows, build.Limits()
        )
        report["write_export_seconds"] = (time.perf_counter_ns() - started_ns) / 1e9
        copy_path = measure_dir / "master-copy.sqlite"
        started_ns = time.perf_counter_ns()
        shutil.copyfile(export_path, copy_path)
        report["copy_seconds"] = (time.perf_counter_ns() - started_ns) / 1e9
        copy_path.unlink()

        with closing(sqlite3.connect(export_path)) as connection:
            dbstat = database_sizes(connection)
            row_counts = {
                table: connection.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]
                for table in ("claim", "record")
            }
        if isinstance(dbstat, str):
            bytes_per_claim = bytes_per_raw_record = dbstat
        else:
            bytes_per_claim = (
                dbstat.get("claim", 0) / row_counts["claim"]
                if row_counts["claim"]
                else None
            )
            bytes_per_raw_record = (
                dbstat.get("record", 0) / row_counts["record"]
                if row_counts["record"]
                else None
            )
        report.update({
            "dbstat_bytes": dbstat,
            "bytes_per_claim": bytes_per_claim,
            "bytes_per_raw_record": bytes_per_raw_record,
        })
        existing_path = root / "export" / "master.sqlite"
        existing_checksum = None
        if existing_path.is_file():
            with closing(sqlite3.connect(existing_path)) as connection:
                existing_checksum = content_checksum(connection)
        report["content_checksum"] = {
            "new_export": new_checksum, "existing_export": existing_checksum,
            "equal": new_checksum == existing_checksum
            if existing_checksum is not None else None,
        }
        report["export_size_bytes"] = export_path.stat().st_size
        report["peak_memory_bytes"] = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
        report["versions"] = {
            "python": platform.python_version(),
            "sqlite": sqlite3.sqlite_version,
            "pyarrow": pyarrow.__version__,
            "pydantic": pydantic.__version__,
        }
        report["git_commit"] = metadata_rows[0][1]
        report["utc_datetime"] = datetime.now(UTC).isoformat()
    finally:
        shutil.rmtree(measure_dir, ignore_errors=True)

    output = json.dumps(report, ensure_ascii=False, indent=2)
    arguments.output.parent.mkdir(parents=True, exist_ok=True)
    arguments.output.write_text(output + "\n", encoding="utf-8")
    print(output)


if __name__ == "__main__":
    main()
