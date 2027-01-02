"""Write one source's claim tables to Parquet and export them to SQLite. See ../../README.md for the tables."""

import hashlib
import json
import shutil
import sqlite3
from collections.abc import Iterator, Sequence
from dataclasses import dataclass
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq

from lexicon_data.contract import (
    AccountingError,
    Claim,
    ParsedRecord,
    Rejected,
    SourceDeclaration,
)

# design.md, decision 9: rows are written to Parquet in batches of 50,000 (arbitrary).
BATCH_SIZE = 50_000

RECORD_SCHEMA = pa.schema(
    [
        pa.field("record_ref", pa.string()),
        pa.field("raw_text", pa.string()),
    ]
)

CLAIM_FIELDS = tuple(name for name in Claim.model_fields if name != "stress_options")

CLAIM_SCHEMA = pa.schema(
    [
        pa.field("record_ref", pa.string()),
        pa.field("item_ref", pa.string()),
        pa.field("claim_kind", pa.string()),
        pa.field("fragment", pa.string()),
        pa.field("written", pa.string()),
        pa.field("form", pa.string()),
        pa.field("capitalised", pa.bool_()),
        pa.field("lemma", pa.string()),
        pa.field("source_lexeme_ref", pa.string()),
        pa.field("source_homonym", pa.string()),
        pa.field("gloss", pa.string()),
        pa.field("upos", pa.string()),
        pa.field("features", pa.string()),
        pa.field("source_tags", pa.string()),
        pa.field("syllable_count", pa.int32()),
        pa.field("marked_syllables", pa.list_(pa.int32())),
        pa.field("usage_label", pa.string()),
        pa.field("ipa", pa.string()),
        pa.field("reading_method", pa.string()),
        pa.field("confirmed_by", pa.string()),
        pa.field("page", pa.int32()),
        pa.field("box", pa.string()),
        pa.field("derivation_rule", pa.string()),
    ]
)

STRESS_OPTION_SCHEMA = pa.schema(
    [
        pa.field("record_ref", pa.string()),
        pa.field("item_ref", pa.string()),
        pa.field("option_number", pa.int32()),
        pa.field("rank", pa.string()),
        pa.field("primary_syllables", pa.list_(pa.int32())),
        pa.field("secondary_syllables", pa.list_(pa.int32())),
    ]
)

REJECTED_SCHEMA = pa.schema(
    [
        pa.field("record_ref", pa.string()),
        pa.field("item_ref", pa.string()),
        pa.field("outcome", pa.string()),
        pa.field("reason", pa.string()),
    ]
)

UNMAPPED_TAG_SCHEMA = pa.schema(
    [
        pa.field("tag", pa.string()),
        pa.field("claims", pa.int64()),
    ]
)

ACCOUNT_SCHEMA = pa.schema(
    [
        pa.field("unit", pa.string()),
        pa.field("read", pa.int64()),
        pa.field("accepted", pa.int64()),
        pa.field("rejected", pa.int64()),
        pa.field("skipped", pa.int64()),
    ]
)

SOURCE_TABLES = (
    ("record", RECORD_SCHEMA),
    ("claim", CLAIM_SCHEMA),
    ("stress_option", STRESS_OPTION_SCHEMA),
    ("rejected", REJECTED_SCHEMA),
    ("unmapped_tag", UNMAPPED_TAG_SCHEMA),
    ("account", ACCOUNT_SCHEMA),
)

SOURCE_COLUMNS = (*SourceDeclaration.model_fields, "sha256")
SOURCE_COLUMN_TYPES = {"release_allowed": "INTEGER", "rejection_limit": "REAL"}


@dataclass(frozen=True)
class SourceExport:
    """One parsed source: its Parquet tables and its row for the `source` table."""

    source_id: str
    work_dir: Path
    values: dict[str, object]


class ParquetTableWriter:
    """Collect rows and write them to one Parquet file with an explicit Arrow schema."""

    def __init__(self, path: Path, schema: pa.Schema, batch_size: int = BATCH_SIZE):
        self._schema = schema
        self._batch_size = batch_size
        self._buffer: list[dict[str, object]] = []
        self._writer = pq.ParquetWriter(path, schema)

    def write(self, row: dict[str, object]) -> None:
        self._buffer.append(row)
        if len(self._buffer) >= self._batch_size:
            self._flush()

    def _flush(self) -> None:
        if not self._buffer:
            return
        batch = pa.RecordBatch.from_pylist(self._buffer, schema=self._schema)
        self._writer.write_batch(batch)
        self._buffer.clear()

    def close(self) -> None:
        try:
            self._flush()
        finally:
            self._writer.close()


def write_source_tables(
    work_dir: Path,
    parsed_records: Iterator[ParsedRecord],
    rejection_limit: float,
) -> dict[str, dict[str, int]]:
    """Write one source's tables as Parquet, including its unmapped tags.

    Tables are built in a temporary folder and renamed into place only after validation passes;
    a failed run leaves no Parquet output behind.
    """
    temporary_dir = work_dir.with_name(f".{work_dir.name}.tmp")
    if temporary_dir.exists():
        shutil.rmtree(temporary_dir)
    temporary_dir.mkdir(parents=True)
    writers = {
        table: ParquetTableWriter(temporary_dir / f"{table}.parquet", schema)
        for table, schema in SOURCE_TABLES
    }
    counts = {
        "record": {"read": 0, "accepted": 0, "rejected": 0, "skipped": 0},
        "item": {"read": 0, "accepted": 0, "rejected": 0, "skipped": 0},
    }
    rejections_by_reason: dict[str, int] = {}
    unmapped_tag_claims: dict[str, int] = {}
    succeeded = False
    try:
        for parsed in parsed_records:
            record = parsed.record
            writers["record"].write(
                {"record_ref": record.record_ref, "raw_text": record.raw_text}
            )
            counts["record"]["read"] += 1
            if parsed.claims:
                counts["record"]["accepted"] += 1
            elif any(rejected.outcome == "rejected" for rejected in parsed.rejected):
                counts["record"]["rejected"] += 1
            else:
                counts["record"]["skipped"] += 1

            for tag in parsed.unmapped_tags:
                unmapped_tag_claims[tag] = unmapped_tag_claims.get(tag, 0) + 1
            for claim in parsed.claims:
                writers["claim"].write(claim_row(claim))
                counts["item"]["read"] += 1
                counts["item"]["accepted"] += 1
                for option in claim.stress_options:
                    writers["stress_option"].write(
                        {
                            "record_ref": claim.record_ref,
                            "item_ref": claim.item_ref,
                            "option_number": option.option_number,
                            "rank": option.rank,
                            "primary_syllables": list(option.primary_syllables),
                            "secondary_syllables": list(option.secondary_syllables),
                        }
                    )

            for rejected in parsed.rejected:
                writers["rejected"].write(
                    {name: getattr(rejected, name) for name in Rejected.model_fields}
                )
                counts["item"]["read"] += 1
                counts["item"][rejected.outcome] += 1
                if rejected.outcome == "rejected":
                    rejections_by_reason[rejected.reason] = (
                        rejections_by_reason.get(rejected.reason, 0) + 1
                    )

        for tag, claims in sorted(unmapped_tag_claims.items()):
            writers["unmapped_tag"].write({"tag": tag, "claims": claims})

        check_rejection_limit(
            rejections_by_reason, counts["item"]["read"], rejection_limit
        )
        for unit in ("record", "item"):
            writers["account"].write({"unit": unit, **counts[unit]})
        succeeded = True
    finally:
        for writer in writers.values():
            writer.close()
        if succeeded:
            if work_dir.exists():
                shutil.rmtree(work_dir)
            temporary_dir.replace(work_dir)
        else:
            shutil.rmtree(temporary_dir, ignore_errors=True)
    return counts


def check_rejection_limit(
    rejections_by_reason: dict[str, int],
    items_read: int,
    rejection_limit: float,
) -> None:
    if items_read == 0:
        return
    for reason, count in rejections_by_reason.items():
        if count / items_read > rejection_limit:
            raise AccountingError(
                f"{count} of {items_read} items rejected for {reason}, "
                f"above limit {rejection_limit}"
            )


def claim_row(claim: Claim) -> dict[str, object]:
    return {
        name: list(getattr(claim, name))
        if name == "marked_syllables"
        else getattr(claim, name)
        for name in CLAIM_FIELDS
    }


def export_sqlite(
    export_path: Path,
    sources: Sequence[SourceExport],
    build_rows: Sequence[tuple[str, str]],
) -> str:
    """Write the export database and return the checksum of its content without the `build` table."""
    connection = sqlite3.connect(export_path)
    try:
        create_source_table(connection)
        for source in sources:
            insert_source_row(connection, source.values)
        connection.execute('CREATE TABLE "build" ("key" TEXT, "value" TEXT)')
        connection.executemany(
            'INSERT INTO "build" ("key", "value") VALUES (?, ?)',
            build_rows,
        )
        for table, schema in SOURCE_TABLES:
            create_contract_table(connection, table, schema)
        for source in sources:
            for table, schema in SOURCE_TABLES:
                copy_parquet_to_sqlite(
                    connection,
                    table,
                    source.work_dir / f"{table}.parquet",
                    schema,
                    source.source_id,
                )
        connection.execute('CREATE INDEX "claim_form" ON "claim" ("form")')  # every lookup goes by form
        checksum = content_checksum(connection)
        connection.commit()
        return checksum
    finally:
        connection.close()


def create_source_table(connection: sqlite3.Connection) -> None:
    columns = [(name, SOURCE_COLUMN_TYPES.get(name, "TEXT")) for name in SOURCE_COLUMNS]
    create_table(connection, "source", columns)


def create_contract_table(
    connection: sqlite3.Connection, table: str, schema: pa.Schema
) -> None:
    columns = [("source_id", "TEXT")]
    columns.extend((field.name, sqlite_type(field.type)) for field in schema)
    create_table(connection, table, columns)


def create_table(
    connection: sqlite3.Connection,
    table: str,
    columns: Sequence[tuple[str, str]],
) -> None:
    definition = ", ".join(f'"{name}" {kind}' for name, kind in columns)
    connection.execute(f'CREATE TABLE "{table}" ({definition})')


def sqlite_type(arrow_type: pa.DataType) -> str:
    if pa.types.is_string(arrow_type):
        return "TEXT"
    if pa.types.is_boolean(arrow_type) or pa.types.is_integer(arrow_type):
        return "INTEGER"
    if pa.types.is_floating(arrow_type):
        return "REAL"
    if pa.types.is_list(arrow_type):
        return "TEXT"  # lists of syllables are stored as JSON text (README.md)
    raise ValueError(f"no SQLite type for Arrow type {arrow_type}")


def insert_source_row(
    connection: sqlite3.Connection, values: dict[str, object]
) -> None:
    columns = ", ".join(f'"{name}"' for name in SOURCE_COLUMNS)
    placeholders = ", ".join("?" for _ in SOURCE_COLUMNS)
    connection.execute(
        f'INSERT INTO "source" ({columns}) VALUES ({placeholders})',
        [sqlite_value(values[name]) for name in SOURCE_COLUMNS],
    )


def copy_parquet_to_sqlite(
    connection: sqlite3.Connection,
    table: str,
    parquet_path: Path,
    schema: pa.Schema,
    source_id: str,
) -> None:
    columns = ["source_id", *(field.name for field in schema)]
    column_list = ", ".join(f'"{name}"' for name in columns)
    placeholders = ", ".join("?" for _ in columns)
    insert = f'INSERT INTO "{table}" ({column_list}) VALUES ({placeholders})'
    for batch in pq.ParquetFile(parquet_path).iter_batches():
        connection.executemany(
            insert,
            (
                [source_id, *(sqlite_value(row[field.name]) for field in schema)]
                for row in batch.to_pylist()
            ),
        )


def sqlite_value(value: object) -> object:
    if isinstance(value, bool):
        return int(value)
    if isinstance(value, (list, tuple)):
        return json.dumps(list(value))
    return value


def content_checksum(connection: sqlite3.Connection) -> str:
    """Checksum over every table except `build`, each read in the order of its columns."""
    digest = hashlib.sha256()
    tables = [
        row[0]
        for row in connection.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name != 'build' ORDER BY name"
        )
    ]
    for table in tables:
        digest.update(f"{table}\n".encode())
        columns = connection.execute(f'PRAGMA table_info("{table}")').fetchall()
        order = ", ".join(str(number) for number in range(1, len(columns) + 1))
        # SQLite sorts in temporary files, so millions of rows are never held in memory.
        for row in connection.execute(f'SELECT * FROM "{table}" ORDER BY {order}'):
            digest.update(json.dumps(list(row), ensure_ascii=False).encode("utf-8"))
            digest.update(b"\n")
    return digest.hexdigest()
