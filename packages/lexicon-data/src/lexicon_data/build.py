"""One build: raw files of the named sources in, one SQLite export out. See ../../README.md for the tables."""

import csv
import hashlib
import importlib.util
import json
import platform
import resource
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterator, Sequence
from dataclasses import dataclass
from importlib import metadata
from pathlib import Path

import yaml

from lexicon_data.check_raw import verify_raw_file as check_raw_file
from lexicon_data.contract import (
    CONTRACT_VERSION,
    AccountingError,
    HeldOutDataError,
    LimitError,
    ParsedRecord,
    Parser,
    RawFileError,
    SourceDeclaration,
)
from lexicon_data.write import SourceExport, export_sqlite, write_source_tables


@dataclass(frozen=True)
class Limits:
    memory_bytes: int = 2_000_000_000  # design.md, decision 9; arbitrary
    free_disk_bytes: int = 5_000_000_000  # arbitrary: room left on the export's drive


def build(
    sources_dir: Path,
    data_dir: Path,
    source_ids: Sequence[str],
    export_path: Path,
    limits: Limits = Limits(),
) -> str:
    """Write the export and return the checksum of its content, taken over sorted rows without the `build` table.

    Raises RawFileError, AccountingError, HeldOutDataError or LimitError (contract.py), and then writes no export.
    """
    check_limits(limits, export_path)
    sources: list[SourceExport] = []
    try:
        for source_id in source_ids:
            sources.append(parse_source(sources_dir, data_dir, source_id, limits))
        return write_export(export_path, sources, build_rows(sources_dir, source_ids), limits)
    except BaseException:
        for source in sources:
            shutil.rmtree(source.work_dir, ignore_errors=True)
        raise


def write_export(
    export_path: Path, sources: Sequence[SourceExport], rows: Sequence[tuple[str, str]], limits: Limits
) -> str:
    """Build the database on the Linux disk, then put it at export_path in one step.

    design.md, decision 9: indexing and lookups are many times slower on the mounted data drive.
    """
    temporary_path = export_path.with_name(f".{export_path.name}.tmp")
    with tempfile.TemporaryDirectory(prefix="lexicon-build-") as linux_disk:
        built = Path(linux_disk) / export_path.name
        checksum = export_sqlite(built, sources, rows)
        check_limits(limits, export_path)
        try:
            shutil.copyfile(built, temporary_path)
            temporary_path.replace(export_path)
        finally:
            temporary_path.unlink(missing_ok=True)
    return checksum


def check_limits(limits: Limits, export_path: Path) -> None:
    check_memory_limit(limits)
    free_disk = shutil.disk_usage(existing_directory(export_path)).free
    if free_disk < limits.free_disk_bytes:
        raise LimitError(
            f"export drive has {free_disk} bytes free, below limit {limits.free_disk_bytes}"
        )


def check_memory_limit(limits: Limits) -> None:
    used_memory = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
    if used_memory > limits.memory_bytes:
        raise LimitError(
            f"run uses {used_memory} bytes of memory, above limit {limits.memory_bytes}"
        )


def records_with_memory_check(
    records: Iterator[ParsedRecord], limits: Limits
) -> Iterator[ParsedRecord]:
    for record in records:
        # ponytail: one huge allocation between checks is not stopped;
        # a cgroup limit around the run would stop it.
        check_memory_limit(limits)
        yield record


def existing_directory(path: Path) -> Path:
    directory = path.parent
    while not directory.exists():
        directory = directory.parent
    return directory


def parse_source(
    sources_dir: Path, data_dir: Path, source_id: str, limits: Limits = Limits()
) -> SourceExport:
    """Check the raw file of one source against its manifest, then write its claim tables."""
    declaration = read_declaration(sources_dir, source_id)
    if declaration.role == "test":
        raise HeldOutDataError(f"source {source_id} is held out for testing")
    manifest = read_manifest_row(sources_dir, declaration)
    raw_path = verify_raw_file(data_dir, declaration, manifest)
    parser = load_parser(sources_dir, source_id)
    counter = load_counter(sources_dir, source_id)
    work_dir = data_dir / "work" / source_id
    if work_dir.exists():
        shutil.rmtree(work_dir)
    counts = write_source_tables(
        work_dir,
        records_with_memory_check(parser(raw_path), limits),
        declaration.rejection_limit,
    )
    try:
        expected_records, expected_items = counter(raw_path)
        actual_records = counts["record"]["read"]
        actual_items = counts["item"]["read"]
        if actual_records != expected_records or actual_items != expected_items:
            raise AccountingError(
                f"source {source_id} counter read {expected_records} records and "
                f"{expected_items} items; parser read {actual_records} records and "
                f"{actual_items} items"
            )
    except BaseException:
        shutil.rmtree(work_dir, ignore_errors=True)
        raise
    values = {**declaration.model_dump(), "sha256": manifest["sha256"]}
    return SourceExport(source_id=source_id, work_dir=work_dir, values=values)


def read_declaration(sources_dir: Path, source_id: str) -> SourceDeclaration:
    path = sources_dir / source_id / "source.yaml"
    if not path.is_file():
        raise RawFileError(f"source declaration {path} is missing")
    return SourceDeclaration(**yaml.safe_load(path.read_text(encoding="utf-8")))


def read_manifest_row(
    sources_dir: Path, declaration: SourceDeclaration
) -> dict[str, str]:
    path = sources_dir / declaration.id / "manifest.tsv"
    if not path.is_file():
        raise RawFileError(f"{declaration.file} is not recorded in manifest {path}")
    with path.open(encoding="utf-8", newline="") as file:
        for row in csv.DictReader(file, delimiter="\t"):
            if (
                row.get("file") == declaration.file
                and row.get("version") == declaration.version
            ):
                return row
    raise RawFileError(f"{declaration.file} is not recorded in manifest {path}")


def verify_raw_file(
    data_dir: Path,
    declaration: SourceDeclaration,
    manifest: dict[str, str],
) -> Path:
    raw_path = (
        data_dir / "downloads" / declaration.id / declaration.version / declaration.file
    )
    return check_raw_file(raw_path, declaration, manifest)


def load_parser(sources_dir: Path, source_id: str) -> Parser:
    """Load sources/<id>/parse.py from the given sources folder, not from the package."""
    path = sources_dir / source_id / "parse.py"
    module_name = f"lexicon_source_{source_id.replace('-', '_')}"
    return load_function(path, module_name, "parse")


def load_counter(sources_dir: Path, source_id: str):
    """Load the independent counter sources/<id>/count.py from the given sources folder."""
    path = sources_dir / source_id / "count.py"
    module_name = f"lexicon_counter_{source_id.replace('-', '_')}"
    return load_function(path, module_name, "count")


def load_function(path: Path, module_name: str, function_name: str):
    spec = importlib.util.spec_from_file_location(module_name, path)
    if spec is None or spec.loader is None:
        raise RawFileError(f"module {path} cannot be loaded")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return getattr(module, function_name)


def build_rows(sources_dir: Path, source_ids: Sequence[str]) -> list[tuple[str, str]]:
    """The commit, configuration and tool versions that made this export (`build` table)."""
    rows = [("commit", git_commit()), ("python", platform.python_version())]
    rows.append(("config_sha256", configuration_sha256(sources_dir, source_ids)))
    rows.append(("contract_version", CONTRACT_VERSION))
    for distribution in (
        "pydantic",
        "pyarrow",
        "duckdb",
        "pyyaml",
        "ijson",
        "marisa-trie",
        "snakemake",
        "pytest",
        "ruff",
    ):
        rows.append((distribution, distribution_version(distribution)))
    return rows


def configuration_sha256(sources_dir: Path, source_ids: Sequence[str]) -> str:
    paths = [sources_dir / "references.tsv"]
    for source_id in source_ids:
        source_dir = sources_dir / source_id
        paths.append(source_dir / "source.yaml")
        tag_map = source_dir / "tag_map.tsv"
        if tag_map.is_file():
            paths.append(tag_map)
    digest = hashlib.sha256()
    for path in paths:
        content = path.read_bytes()
        relative_path = path.relative_to(sources_dir).as_posix()
        digest.update(relative_path.encode("utf-8"))
        digest.update(b"\0")
        digest.update(str(len(content)).encode("ascii"))
        digest.update(b"\0")
        digest.update(content)
    return digest.hexdigest()


def distribution_version(name: str) -> str:
    """The installed version of a tool; a conda package such as ruff carries no Python metadata."""
    try:
        return metadata.version(name)
    except metadata.PackageNotFoundError:
        for path in (Path(sys.prefix) / "conda-meta").glob("*.json"):
            record = json.loads(path.read_text(encoding="utf-8"))
            if record["name"] == name:
                return record["version"]
        raise


def git_commit() -> str:
    package = Path(__file__).resolve().parents[2]
    result = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=package,
        capture_output=True,
        text=True,
        check=True,
    )
    return result.stdout.strip()
