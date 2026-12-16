"""Export the master SQLite legal database into a compressed offline JSON bundle for Flutter.

Preserves exact canonical English text, Telugu translations, multi-heading
chapter groups, IPC mappings, previous/next links, keywords, and ordering
from ``backend/data/nyaya_mitra.db`` without altering stored content.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import gzip
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess
import sys

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parent
DEFAULT_OUTPUT_PATH = REPO_ROOT / "frontend" / "assets" / "data" / "legal_data.json.gz"

if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.db import database  # noqa: E402
from app.routes import chapter_routes  # noqa: E402
from app.routes import section_routes  # noqa: E402


DATASET_VERSION = "1.0.0"


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _git_head_revision() -> str:
    try:
        result = subprocess.run(
            ["git", "rev-parse", "--short", "HEAD"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            check=True,
            timeout=5,
        )
        return result.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def _export_act_sections(connection: sqlite3.Connection, act_code: str) -> list[dict]:
    rows = connection.execute(
        """
        SELECT s.*, c.heading_en AS chapter_heading_en, c.heading_te AS chapter_heading_te
        FROM sections s
        LEFT JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number
        WHERE s.act_code = ?
        ORDER BY CAST(s.section_number AS INTEGER) ASC, s.section_number ASC
        """,
        (act_code,),
    ).fetchall()

    formatted_nums = [
        int(r["section_number"]) if str(r["section_number"]).isdigit() else str(r["section_number"])
        for r in rows
    ]

    exported = []
    for idx, row in enumerate(rows):
        item = section_routes._normalize_section_payload(dict(row))
        item["previous_section_number"] = formatted_nums[idx - 1] if idx > 0 else None
        item["next_section_number"] = (
            formatted_nums[idx + 1] if idx + 1 < len(formatted_nums) else None
        )
        exported.append(item)
    return exported


def build_dataset_payload(db_path: Path = database.DATABASE_PATH) -> dict:
    """Build the full offline dataset payload directly from the master SQLite database."""
    if not db_path.exists():
        raise FileNotFoundError(f"Master database not found: {db_path}")

    db_sha256 = _sha256_file(db_path)
    acts_payload: dict[str, dict] = {}
    act_counts: dict[str, dict[str, int]] = {}
    total_chapters = 0
    total_sections = 0

    conn = sqlite3.connect(f"file:{db_path.resolve().as_posix()}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA query_only = ON")
    conn.execute("PRAGMA foreign_keys = ON")
    try:
        active_acts = [
            row["act_code"]
            for row in conn.execute(
                "SELECT act_code FROM acts WHERE is_active = 1 ORDER BY rowid ASC"
            ).fetchall()
        ]

        for act_code in active_acts:
            chapters_resp = chapter_routes.list_chapters(act=act_code)
            chapters = chapters_resp["chapters"]
            sections = _export_act_sections(conn, act_code)
            progress = database.get_translation_progress(act=act_code, connection=conn)

            acts_payload[act_code] = {
                "chapters": chapters,
                "sections": sections,
                "translation_progress": progress,
            }
            act_counts[act_code] = {
                "chapters": len(chapters),
                "sections": len(sections),
                "translated_sections": progress["translated_sections"],
            }
            total_chapters += len(chapters)
            total_sections += len(sections)
    finally:
        conn.close()

    canonical_acts_bytes = json.dumps(
        acts_payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    payload_sha256 = hashlib.sha256(canonical_acts_bytes).hexdigest()

    return {
        "metadata": {
            "version": DATASET_VERSION,
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "source_database": db_path.name,
            "source_database_sha256": db_sha256,
            "source_database_revision": _git_head_revision(),
            "chapter_count": total_chapters,
            "section_count": total_sections,
            "act_counts": act_counts,
            "payload_sha256": payload_sha256,
        },
        "acts": acts_payload,
    }


def export_dataset(
    output_path: Path = DEFAULT_OUTPUT_PATH,
    db_path: Path = database.DATABASE_PATH,
) -> tuple[Path, dict]:
    """Write the gzip-compressed offline JSON dataset and return its path and payload."""
    payload = build_dataset_payload(db_path=db_path)
    raw_bytes = json.dumps(
        payload, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("wb") as raw_file:
        with gzip.GzipFile(
            fileobj=raw_file, mode="wb", compresslevel=9, mtime=0
        ) as gz:
            gz.write(raw_bytes)

    return output_path, payload


def validate_exported_bundle(
    bundle_path: Path = DEFAULT_OUTPUT_PATH,
    db_path: Path = database.DATABASE_PATH,
) -> dict:
    """Validate decompressed offline bundle thoroughly against master SQLite DB."""
    if not bundle_path.exists():
        raise FileNotFoundError(f"Offline bundle not found: {bundle_path}")

    gz_bytes = bundle_path.read_bytes()
    if len(gz_bytes) == 0:
        raise ValueError("Exported bundle file is empty")
    gz_sha256 = hashlib.sha256(gz_bytes).hexdigest()

    with gzip.open(bundle_path, "rb") as gz:
        decoded_bytes = gz.read()
    loaded = json.loads(decoded_bytes.decode("utf-8"))

    metadata = loaded.get("metadata") or {}
    acts = loaded.get("acts") or {}

    canonical_acts_bytes = json.dumps(
        acts, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    actual_payload_sha = hashlib.sha256(canonical_acts_bytes).hexdigest()
    if actual_payload_sha != metadata.get("payload_sha256"):
        raise AssertionError(
            f"Payload checksum mismatch: expected {metadata.get('payload_sha256')}, got {actual_payload_sha}"
        )

    db_sha = _sha256_file(db_path)
    if metadata.get("source_database_sha256") != db_sha:
        raise AssertionError(
            f"Source DB SHA-256 mismatch: bundle has {metadata.get('source_database_sha256')}, DB has {db_sha}"
        )

    conn = sqlite3.connect(f"file:{db_path.resolve().as_posix()}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA query_only = ON")
    try:
        db_acts = [
            r["act_code"]
            for r in conn.execute(
                "SELECT act_code FROM acts WHERE is_active = 1 ORDER BY rowid ASC"
            ).fetchall()
        ]
        assert list(acts.keys()) == db_acts, f"Acts mismatch: {list(acts.keys())} vs {db_acts}"

        total_ch = 0
        total_sec = 0
        for act_code in db_acts:
            act_data = acts[act_code]
            exp_chapters = chapter_routes.list_chapters(act=act_code)["chapters"]
            got_chapters = act_data["chapters"]
            assert got_chapters == exp_chapters, f"Chapter payload mismatch for {act_code}"

            ch_ids = [str(c["chapter_number"]) for c in got_chapters]
            assert len(ch_ids) == len(set(ch_ids)), f"Duplicate chapters in {act_code}"

            got_sections = act_data["sections"]
            db_sec_rows = conn.execute(
                """
                SELECT s.*, c.heading_en AS chapter_heading_en, c.heading_te AS chapter_heading_te
                FROM sections s
                LEFT JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number
                WHERE s.act_code = ?
                ORDER BY CAST(s.section_number AS INTEGER) ASC, s.section_number ASC
                """,
                (act_code,),
            ).fetchall()

            assert len(got_sections) == len(db_sec_rows), (
                f"Section count mismatch for {act_code}: {len(got_sections)} vs {len(db_sec_rows)}"
            )

            sec_ids = [str(s["section_number"]) for s in got_sections]
            assert len(sec_ids) == len(set(sec_ids)), f"Duplicate sections in {act_code}"

            ch_set = set(ch_ids)
            for idx, (sec, row) in enumerate(zip(got_sections, db_sec_rows)):
                expected = section_routes.get_section(str(row["section_number"]), act=act_code)
                assert sec == expected, (
                    f"Section mismatch for {act_code} section {row['section_number']}"
                )
                assert str(sec["chapter_number"]) in ch_set, (
                    f"Orphan chapter {sec['chapter_number']} on {act_code} {sec['section_number']}"
                )
                if idx == 0:
                    assert sec["previous_section_number"] is None
                else:
                    assert sec["previous_section_number"] == got_sections[idx - 1]["section_number"]
                if idx + 1 == len(got_sections):
                    assert sec["next_section_number"] is None
                else:
                    assert sec["next_section_number"] == got_sections[idx + 1]["section_number"]

                # Language restrictions check
                if act_code in {"bnss", "bsa"}:
                    assert not (sec["heading_te"] or "").strip(), f"Unexpected Telugu heading on {act_code}"
                    assert not (sec["text_te"] or "").strip(), f"Unexpected Telugu text on {act_code}"
                    assert sec["translation_status"] != "translated"

            # Verify chapter detail parity
            for ch in got_chapters:
                detail = chapter_routes.get_chapter(str(ch["chapter_number"]), act=act_code)
                matching = [
                    s for s in got_sections
                    if str(s["chapter_number"]) == str(ch["chapter_number"])
                ]
                assert len(matching) == len(detail["sections"]), (
                    f"Chapter {act_code} {ch['chapter_number']} section count mismatch"
                )
                assert [s["section_number"] for s in matching] == [
                    s["section_number"] for s in detail["sections"]
                ]

            exp_progress = database.get_translation_progress(act=act_code, connection=conn)
            assert act_data["translation_progress"] == exp_progress

            total_ch += len(got_chapters)
            total_sec += len(got_sections)

        assert metadata["chapter_count"] == total_ch
        assert metadata["section_count"] == total_sec
    finally:
        conn.close()

    return {
        "bundle_path": str(bundle_path),
        "compressed_bytes": len(gz_bytes),
        "uncompressed_bytes": len(decoded_bytes),
        "bundle_sha256": gz_sha256,
        "payload_sha256": actual_payload_sha,
        "metadata": metadata,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT_PATH)
    parser.add_argument("--db", type=Path, default=database.DATABASE_PATH)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()

    if not args.verify_only:
        export_dataset(output_path=args.output, db_path=args.db)

    summary = validate_exported_bundle(bundle_path=args.output, db_path=args.db)
    print(json.dumps(summary, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
