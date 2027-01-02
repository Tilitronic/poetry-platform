"""Download a declared source and record what arrived; a file recorded before must arrive unchanged."""

import csv
import datetime
import hashlib
import os
import shutil
import urllib.request
from collections.abc import Callable
from pathlib import Path
from typing import BinaryIO

import yaml

from lexicon_data.check_raw import MANIFEST_COLUMNS, check_manifest_row, verify_raw_file
from lexicon_data.contract import LimitError, RawFileError, SourceDeclaration

MANIFEST_HEADER = "\t".join(MANIFEST_COLUMNS) + "\n"
# design.md, decision 9: a download over 2 GB stops before it starts (arbitrary).
MAX_DOWNLOAD_BYTES = 2_000_000_000
READ_CHUNK_BYTES = 1 << 20


def fetch(
    sources_dir: Path,
    data_dir: Path,
    source_id: str,
    open_url: Callable[[str], BinaryIO] = urllib.request.urlopen,
    *,
    permitted_bytes: int | None = None,
) -> Path:
    """Put the file of source.yaml at data_dir/downloads/<id>/<version>/<file>, read-only, and add its line to
    sources/<id>/manifest.tsv (columns: file, version, url, date, bytes, sha256).

    The response of `open_url` may announce its size in `headers["Content-Length"]`. When fewer or more bytes
    arrive, raise RawFileError and leave neither a file nor a manifest line.
    """
    if permitted_bytes is None:
        permitted_bytes = MAX_DOWNLOAD_BYTES
    declaration = read_declaration(sources_dir, source_id)
    manifest_path = sources_dir / source_id / "manifest.tsv"
    recorded = find_manifest_row(read_manifest(manifest_path), declaration)
    raw_path = data_dir / "downloads" / source_id / declaration.version / declaration.file
    if raw_path.exists():
        if recorded is None:
            raise RawFileError(
                f"raw file {declaration.file} exists at {raw_path} but is not recorded in {manifest_path}"
            )
        return verify_raw_file(raw_path, declaration, recorded)
    if recorded is not None:
        check_manifest_row(recorded, declaration)

    response = open_url(declaration.url)
    announced_bytes = announced_content_length(response)
    if announced_bytes is not None and announced_bytes > permitted_bytes:
        raise LimitError(
            f"download of {declaration.file} is {announced_bytes} bytes, "
            f"above limit {permitted_bytes}"
        )
    free_bytes = free_disk_bytes(raw_path)
    if announced_bytes is not None and announced_bytes > free_bytes:
        raise LimitError(
            f"download of {declaration.file} needs {announced_bytes} bytes, "
            f"only {free_bytes} free"
        )

    write_limit_bytes = min(permitted_bytes, free_bytes)

    raw_path.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = raw_path.with_name(f".{raw_path.name}.tmp")
    try:
        size_bytes, sha256 = write_download(
            response, temporary_path, announced_bytes, declaration.file, write_limit_bytes
        )
        if recorded is not None:
            verify_raw_file(temporary_path, declaration, recorded)
        os.chmod(temporary_path, 0o444)
        temporary_path.replace(raw_path)
    finally:
        if temporary_path.exists():
            temporary_path.unlink()
    if recorded is not None:
        return raw_path

    row = {
        "file": declaration.file,
        "version": declaration.version,
        "url": declaration.url,
        "date": datetime.date.today().isoformat(),
        "bytes": str(size_bytes),
        "sha256": sha256,
    }
    try:
        append_manifest_row(manifest_path, row)
    except BaseException:
        raw_path.unlink(missing_ok=True)
        raise
    return raw_path


def read_declaration(sources_dir: Path, source_id: str) -> SourceDeclaration:
    path = sources_dir / source_id / "source.yaml"
    if not path.is_file():
        raise RawFileError(f"source declaration {path} is missing")
    return SourceDeclaration(**yaml.safe_load(path.read_text(encoding="utf-8")))


def read_manifest(path: Path) -> list[dict[str, str]]:
    if not path.is_file() or path.stat().st_size == 0:
        return []
    with path.open(encoding="utf-8", newline="") as file:
        reader = csv.DictReader(file, delimiter="\t")
        if tuple(reader.fieldnames or ()) != MANIFEST_COLUMNS:
            raise RawFileError(f"manifest {path} has the header {reader.fieldnames}, not {MANIFEST_COLUMNS}")
        return list(reader)


def find_manifest_row(
    rows: list[dict[str, str]], declaration: SourceDeclaration
) -> dict[str, str] | None:
    for row in rows:
        if (
            row.get("file") == declaration.file
            and row.get("version") == declaration.version
        ):
            return row
    return None


def free_disk_bytes(path: Path) -> int:
    """Free bytes on the drive that will hold `path`; a download does not start when they cannot be measured."""
    directory = path.parent
    while not directory.exists():
        directory = directory.parent
    try:
        return shutil.disk_usage(directory).free
    except OSError as error:
        raise LimitError(f"cannot establish free disk space for {path.name}: {error}") from error


def announced_content_length(response: BinaryIO) -> int | None:
    headers = getattr(response, "headers", None)
    if headers is None:
        return None
    value = headers.get("Content-Length")
    if value is None:
        return None
    try:
        return int(value)
    except (TypeError, ValueError) as error:
        raise RawFileError(f"download announced an invalid Content-Length: {value!r}") from error


def write_download(
    response: BinaryIO,
    temporary_path: Path,
    announced_bytes: int | None,
    file_name: str,
    write_limit_bytes: int,
) -> tuple[int, str]:
    """Write the response body to the temporary file and return its size and SHA-256."""
    digest = hashlib.sha256()
    written_bytes = 0
    with temporary_path.open("wb") as file:
        while chunk := response.read(READ_CHUNK_BYTES):
            if written_bytes + len(chunk) > write_limit_bytes:
                raise LimitError(
                    f"download of {file_name} is above limit {write_limit_bytes} bytes"
                )
            written_bytes += len(chunk)
            if announced_bytes is not None and written_bytes > announced_bytes:
                raise RawFileError(
                    f"download of {file_name} is longer than announced: "
                    f"{written_bytes} bytes arrived, {announced_bytes} announced"
                )
            digest.update(chunk)
            file.write(chunk)
    if announced_bytes is not None and written_bytes < announced_bytes:
        raise RawFileError(
            f"download of {file_name} stopped early: "
            f"{written_bytes} of {announced_bytes} bytes arrived"
        )
    return written_bytes, digest.hexdigest()


def append_manifest_row(path: Path, row: dict[str, str]) -> None:
    if path.is_file():
        existing = path.read_text(encoding="utf-8")
    else:
        existing = ""
    if not existing:
        existing = MANIFEST_HEADER
    elif not existing.endswith("\n"):
        existing += "\n"
    line = "\t".join(row[column] for column in MANIFEST_COLUMNS) + "\n"
    path.write_text(existing + line, encoding="utf-8")
