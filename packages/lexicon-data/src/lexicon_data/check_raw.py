"""Check a raw file and its manifest row before any step reads the file."""

import hashlib
from pathlib import Path

from lexicon_data.contract import RawFileError, SourceDeclaration

MANIFEST_COLUMNS = ("file", "version", "url", "date", "bytes", "sha256")


def check_manifest_row(row: dict[str, str], declaration: SourceDeclaration) -> None:
    missing = [
        column for column in MANIFEST_COLUMNS if not (row.get(column) or "").strip()
    ]
    if missing:
        raise RawFileError(
            f"manifest row for {declaration.file} is missing {', '.join(missing)}"
        )
    if row["file"] != declaration.file or row["version"] != declaration.version:
        raise RawFileError(
            f"manifest row names {row['file']} {row['version']}, "
            f"declaration names {declaration.file} {declaration.version}"
        )
    if row["url"] != declaration.url:
        raise RawFileError(
            f"manifest url for {declaration.file} is {row['url']}, "
            f"declaration says {declaration.url}"
        )
    try:
        int(row["bytes"])
    except ValueError as error:
        raise RawFileError(
            f"manifest bytes for {declaration.file} is not a number: {row['bytes']!r}"
        ) from error


def verify_raw_file(
    raw_path: Path, declaration: SourceDeclaration, row: dict[str, str]
) -> Path:
    """Return the raw file after its manifest row, size and SHA-256 all agree."""
    check_manifest_row(row, declaration)
    if not raw_path.is_file():
        raise RawFileError(f"raw file {declaration.file} is missing at {raw_path}")
    expected_bytes = int(row["bytes"])
    actual_bytes = raw_path.stat().st_size
    if actual_bytes != expected_bytes:
        raise RawFileError(
            f"raw file {declaration.file} size changed: manifest says "
            f"{expected_bytes} bytes, file has {actual_bytes}"
        )
    actual_sha256 = sha256_of(raw_path)
    if actual_sha256 != row["sha256"]:
        raise RawFileError(
            f"raw file {declaration.file} changed: manifest says {row['sha256']}, "
            f"file has {actual_sha256}"
        )
    return raw_path


def sha256_of(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()
