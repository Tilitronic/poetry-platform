"""Where the raw and built data live. No personal path is written in the repository."""

import os
from pathlib import Path

LOCAL_SETTING = Path.home() / ".config/lexicon-data/data-dir"


def data_dir() -> Path:
    """$LEXICON_DATA_DIR, or the folder named in the local setting file; there is no default."""
    folder = os.environ.get("LEXICON_DATA_DIR")
    if not folder and LOCAL_SETTING.is_file():
        folder = LOCAL_SETTING.read_text(encoding="utf-8").strip()
    if not folder:
        raise RuntimeError(f"set LEXICON_DATA_DIR, or write the data folder into {LOCAL_SETTING}")
    return Path(folder)
