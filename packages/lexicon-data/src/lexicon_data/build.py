"""One build: raw files of the named sources in, one SQLite export out. See ../../README.md for the tables."""

from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path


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
    raise NotImplementedError
