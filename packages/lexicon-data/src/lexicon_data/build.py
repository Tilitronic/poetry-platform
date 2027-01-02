"""One build: raw files of the named sources in, one SQLite export out. See ../../README.md for the tables."""

import csv
import hashlib
import importlib.util
import platform
import resource
import shutil
import subprocess
from collections.abc import Sequence
from dataclasses import dataclass
from importlib import metadata
from pathlib import Path

import yaml

from lexicon_data.contract import (
    AccountingError,
    HeldOutDataError,
    LimitError,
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
            sources.append(parse_source(sources_dir, data_dir, source_id))
        temporary_path = export_path.with_name(f".{export_path.name}.tmp")
        try:
            checksum = export_sqlite(temporary_path, sources, build_rows())
            check_limits(limits, export_path)
            temporary_path.replace(export_path)
        finally:
            if temporary_path.exists():
                temporary_path.unlink()
        return checksum
    except BaseException:
        for source in sources:
            shutil.rmtree(source.work_dir, ignore_errors=True)
        raise


def check_limits(limits: Limits, export_path: Path) -> None:
    used_memory = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
    if used_memory > limits.memory_bytes:
        raise LimitError(
            f"run uses {used_memory} bytes of memory, above limit {limits.memory_bytes}"
        )
    free_disk = shutil.disk_usage(existing_directory(export_path)).free
    if free_disk < limits.free_disk_bytes:
        raise LimitError(
            f"export drive has {free_disk} bytes free, below limit {limits.free_disk_bytes}"
        )


def existing_directory(path: Path) -> Path:
    directory = path.parent
    while not directory.exists():
        directory = directory.parent
    return directory


def parse_source(sources_dir: Path, data_dir: Path, source_id: str) -> SourceExport:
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
        parser(raw_path),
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
    if not raw_path.is_file():
        raise RawFileError(f"raw file {declaration.file} is missing at {raw_path}")
    actual_sha256 = sha256_of(raw_path)
    if actual_sha256 != manifest["sha256"]:
        raise RawFileError(
            f"raw file {declaration.file} changed: manifest says {manifest['sha256']}, "
            f"file has {actual_sha256}"
        )
    return raw_path


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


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


def build_rows() -> list[tuple[str, str]]:
    """The commit and tool versions that made this export (`build` table)."""
    rows = [("commit", git_commit()), ("python", platform.python_version())]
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


def distribution_version(name: str) -> str:
    try:
        return metadata.version(name)
    except metadata.PackageNotFoundError:
        return "unknown"  # conda packages such as ruff carry no Python metadata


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
