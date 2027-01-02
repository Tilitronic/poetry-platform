"""Download a declared source once and record what arrived."""

import urllib.request
from collections.abc import Callable
from pathlib import Path
from typing import BinaryIO


def fetch(
    sources_dir: Path,
    data_dir: Path,
    source_id: str,
    open_url: Callable[[str], BinaryIO] = urllib.request.urlopen,
) -> Path:
    """Put the file of source.yaml at data_dir/downloads/<id>/<version>/<file>, read-only, and add its line to
    sources/<id>/manifest.tsv (columns: file, version, url, date, bytes, sha256).

    The response of `open_url` may announce its size in `headers["Content-Length"]`. When fewer or more bytes
    arrive, raise RawFileError and leave neither a file nor a manifest line.
    """
    raise NotImplementedError
