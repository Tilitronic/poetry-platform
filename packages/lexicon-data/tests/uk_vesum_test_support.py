"""Test-only setup for the VESUM slice before its parser exists."""

from pathlib import Path

import conftest as test_conftest


def install_uk_vesum_parser_stub(monkeypatch) -> None:
    """Make export_of reach a parser stub in its temporary source copy."""
    declared_sources = test_conftest.declared_sources

    def declared_sources_with_stub(
        tmp_path: Path, source_id: str, raw_text: bytes
    ) -> tuple[Path, Path]:
        sources, data = declared_sources(tmp_path, source_id, raw_text)
        parser = sources / source_id / "parse.py"
        parser.write_text(
            "def parse(raw_file):\n"
            "    raise NotImplementedError('uk-vesum parser is not implemented')\n",
            encoding="utf-8",
        )
        return sources, data

    monkeypatch.setattr(test_conftest, "declared_sources", declared_sources_with_stub)
