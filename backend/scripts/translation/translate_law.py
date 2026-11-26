"""
LexIndia-AI Legal Translation Engine.

Translates statutory provisions (BNS, BNSS, BSA) from English to Telugu
using the Groq LLM API with chunking, retry backoff, Telugu character validation,
and dual synchronization (canonical JSON and SQLite runtime database).

Features:
- Multi-act support (--act bns|bnss|bsa)
- Idempotent and resumable (skips already-translated sections unless --force)
- Section-targeted execution (--section <num>, --limit <N>, --start-from <num>)
- Dual persistence: canonical JSON and SQLite sections table
- Full protection of English legal text and existing BNS translations
- Dry-run mode (--dry-run)
"""

import argparse
import json
import os
import re
import shutil
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from dotenv import load_dotenv

# Path resolution: backend/scripts/translation/ -> backend/
SCRIPT_DIR = Path(__file__).resolve().parent
BACKEND_DIR = SCRIPT_DIR.parent.parent
DATA_DIR = BACKEND_DIR / "data"
LAWS_DIR = DATA_DIR / "laws"
DB_PATH = DATA_DIR / "lexindia.db"

# Ensure backend directory is on sys.path
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

SUPPORTED_ACTS = {
    "bns": {
        "name": "Bharatiya Nyaya Sanhita, 2023",
        "dir": LAWS_DIR / "bns",
        "sections_json": LAWS_DIR / "bns" / "sections.json",
        "legacy_json": LAWS_DIR / "bns" / "sections_legacy_translations.json",
        "expected_count": 358,
    },
    "bnss": {
        "name": "Bharatiya Nagarik Suraksha Sanhita, 2023",
        "dir": LAWS_DIR / "bnss",
        "sections_json": LAWS_DIR / "bnss" / "sections.json",
        "expected_count": 531,
    },
    "bsa": {
        "name": "Bharatiya Sakshya Adhiniyam, 2023",
        "dir": LAWS_DIR / "bsa",
        "sections_json": LAWS_DIR / "bsa" / "sections.json",
        "expected_count": 170,
    },
}

TELUGU_PATTERN = re.compile(r"[\u0C00-\u0C7F]")


def has_telugu(text: Optional[str]) -> bool:
    """Check whether text contains Telugu Unicode characters."""
    if not text:
        return False
    return bool(TELUGU_PATTERN.search(str(text)))


def get_groq_client():
    """Lazily initialize and return the Groq client from environment."""
    load_dotenv(BACKEND_DIR / ".env")
    api_key = os.getenv("GROQ_API_KEY")
    if not api_key or api_key.startswith("gsk_your_groq_api_key"):
        raise ValueError(
            "Valid GROQ_API_KEY not found in backend/.env. "
            "Please configure a valid Groq API key before running translation."
        )
    try:
        from groq import Groq
        return Groq(api_key=api_key)
    except ImportError:
        raise ImportError(
            "The 'groq' package is not installed. Install with: pip install groq"
        )


def translate_text_chunk(client, model: str, text: str, task: str, act_name: str) -> str:
    """Translate one chunk of legal text into Telugu with exponential retry backoff."""
    prompt = f"""
You are a professional English-to-Telugu legal translator.

Translate the supplied {act_name} legal text into accurate, formal Telugu.

Rules:
1. Preserve the complete legal meaning.
2. Do not summarize or omit anything.
3. Preserve section numbers, clause numbers, references, explanations, exceptions, and illustrations.
4. Do not add commentary, notes, or explanations.
5. Return only the Telugu translation, without JSON or markdown formatting.

Task: {task}

TEXT TO TRANSLATE:
{text}
"""
    delays = [45, 90, 120]
    total_attempts = 4

    for attempt in range(total_attempts):
        try:
            response = client.chat.completions.create(
                model=model,
                messages=[{"role": "user", "content": prompt}],
                temperature=0.1,
                max_completion_tokens=4000,
            )
            content = response.choices[0].message.content
            if not content or not content.strip():
                raise ValueError("The API returned an empty response.")
            content = content.strip()
            if not has_telugu(content):
                raise ValueError("Response contains no Telugu characters.")
            return content
        except Exception as error:
            print(f"  API attempt {attempt + 1}/{total_attempts} failed: {error}")
            if attempt < total_attempts - 1:
                wait_seconds = delays[attempt]
                print(f"  Waiting {wait_seconds} seconds before retry...")
                time.sleep(wait_seconds)
            else:
                raise RuntimeError(f"Translation chunk failed after {total_attempts} attempts: {error}")


def translate_section(client, model: str, section: Dict[str, Any], act_name: str) -> Tuple[str, str]:
    """Translate one statutory section into Telugu using paragraph-aware chunking."""
    heading_en = section.get("heading_en", "").strip()
    text_en = section.get("text_en", "").strip()

    if not text_en:
        raise ValueError("Section has no English text to translate.")

    # Translate heading
    heading_te = translate_text_chunk(
        client,
        model,
        heading_en,
        "Translate only the legal section heading.",
        act_name
    )

    # Chunk paragraphs to respect token limits
    paragraphs = text_en.splitlines()
    chunks = []
    current_chunk = ""

    for paragraph in paragraphs:
        paragraph = paragraph.strip()
        if not paragraph:
            continue

        if len(current_chunk) + len(paragraph) + 1 <= 2500:
            current_chunk += ("\n" if current_chunk else "") + paragraph
        else:
            if current_chunk:
                chunks.append(current_chunk)
            while len(paragraph) > 2500:
                chunks.append(paragraph[:2500])
                paragraph = paragraph[2500:]
            current_chunk = paragraph

    if current_chunk:
        chunks.append(current_chunk)

    translated_chunks = []
    sec_num = section.get("section_number", "Unknown")

    for index, chunk in enumerate(chunks, start=1):
        if len(chunks) > 1:
            print(f"  Translating chunk {index}/{len(chunks)} for section {sec_num}...")
        translated_chunk = translate_text_chunk(
            client,
            model,
            chunk,
            "Translate this part of a legal provision completely. Preserve all numbers and clauses.",
            act_name
        )
        translated_chunks.append(translated_chunk)

    text_te = "\n".join(translated_chunks)

    # Verification: must not be suspiciously truncated
    if len(text_te) < len(text_en) * 0.25:
        raise ValueError(
            f"Combined Telugu translation is suspiciously short "
            f"({len(text_te)} chars vs {len(text_en)} English chars)."
        )

    return heading_te, text_te


def is_already_translated(section: Dict[str, Any]) -> bool:
    """Check whether a section has already been translated to Telugu."""
    return (
        section.get("translation_status") == "translated"
        and has_telugu(section.get("heading_te", ""))
        and has_telugu(section.get("text_te", ""))
        and bool(str(section.get("heading_te", "")).strip())
        and bool(str(section.get("text_te", "")).strip())
    )


def save_sections_json(path: Path, sections: List[Dict[str, Any]]) -> None:
    """Atomically save sections list to JSON file."""
    temp_path = path.with_suffix(".tmp")
    temp_path.write_text(
        json.dumps(sections, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )
    shutil.move(str(temp_path), str(path))


def update_database_section(
    act_code: str,
    section_number: str,
    heading_te: str,
    text_te: str,
    status: str = "translated"
) -> bool:
    """Update section translation directly in SQLite database."""
    if not DB_PATH.exists():
        print(f"Warning: Database {DB_PATH} not found; skipping DB sync.")
        return False

    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        cursor = conn.cursor()
        cursor.execute("""
            UPDATE sections
            SET heading_te = ?,
                text_te = ?,
                translation_status = ?,
                updated_at = CURRENT_TIMESTAMP
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
        """, (heading_te, text_te, status, act_code, str(section_number), str(section_number)))

        if cursor.rowcount == 0:
            print(f"Warning: Section {section_number} ({act_code}) not matched in database.")

        # If BNS and numeric, also update legacy table if present
        if act_code == "bns" and str(section_number).isdigit():
            legacy_exists = cursor.execute(
                "SELECT name FROM sqlite_master WHERE type='table' AND name='bns_sections'"
            ).fetchone() is not None
            if legacy_exists:
                cursor.execute("""
                    UPDATE bns_sections
                    SET heading_te = ?,
                        text_te = ?,
                        translation_status = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE section_number = ?
                """, (heading_te, text_te, status, int(section_number)))

        conn.commit()
        return True
    finally:
        conn.close()


def run_translation(
    act: str,
    limit: Optional[int] = None,
    section_target: Optional[str] = None,
    start_from: Optional[str] = None,
    force: bool = False,
    dry_run: bool = False,
    sync_db: bool = True
) -> None:
    act_code = act.lower().strip()
    if act_code not in SUPPORTED_ACTS:
        raise ValueError(f"Unsupported act: '{act_code}'. Choose from: {list(SUPPORTED_ACTS.keys())}")

    config = SUPPORTED_ACTS[act_code]
    act_name = config["name"]
    sections_path = config["sections_json"]

    if not sections_path.exists():
        raise FileNotFoundError(f"Canonical sections JSON not found at: {sections_path}")

    # Create safety backup of the JSON file prior to translation runs
    backup_path = sections_path.parent / f"{act_code}_sections_translation_backup.json"
    if not backup_path.exists():
        shutil.copy2(sections_path, backup_path)
        print(f"Safety JSON backup created at: {backup_path}")

    with sections_path.open("r", encoding="utf-8") as f:
        sections = json.load(f)

    # Cross-reference existing SQLite translations if available
    db_translations = {}
    if DB_PATH.exists():
        conn = sqlite3.connect(DB_PATH)
        conn.row_factory = sqlite3.Row
        try:
            rows = conn.execute("""
                SELECT section_number, heading_te, text_te, translation_status
                FROM sections
                WHERE act_code = ?
            """, (act_code,)).fetchall()
            for r in rows:
                db_translations[str(r["section_number"]).strip()] = dict(r)
        finally:
            conn.close()

    total = len(sections)
    print(f"\n=======================================================")
    print(f"LexIndia-AI Legal Translation Engine")
    print(f"Act: {act_name} ({act_code.upper()})")
    print(f"Total sections loaded: {total}")
    print(f"SQLite DB available: {DB_PATH.exists()} ({len(db_translations)} act sections in DB)")
    print(f"Dry Run Mode: {dry_run}")
    print(f"Force Re-translation: {force}")
    print(f"=======================================================\n")

    # Filter target sections if requested
    pending_sections = []
    for idx, s in enumerate(sections):
        sec_num = str(s.get("section_number", "")).strip()

        # If specific section requested
        if section_target and sec_num != str(section_target).strip():
            continue

        # If starting point requested
        if start_from and sec_num != str(start_from).strip() and not pending_sections:
            continue

        # Check existing translation in memory or in DB
        db_rec = db_translations.get(sec_num, {})
        already_in_json = is_already_translated(s)
        already_in_db = (
            db_rec.get("translation_status") == "translated"
            and has_telugu(db_rec.get("heading_te"))
            and has_telugu(db_rec.get("text_te"))
        )

        # Merge DB translation into JSON if present in DB but missing in JSON
        if already_in_db and not already_in_json:
            s["heading_te"] = db_rec["heading_te"]
            s["text_te"] = db_rec["text_te"]
            s["translation_status"] = "translated"
            already_in_json = True

        if not force and already_in_json:
            continue

        pending_sections.append((idx, s))

    already_done_count = total - len(pending_sections)
    print(f"Already translated: {already_done_count}/{total}")
    print(f"Pending translation: {len(pending_sections)}")

    if limit and limit > 0:
        pending_sections = pending_sections[:limit]
        print(f"Applying limit: will process {len(pending_sections)} section(s).")

    if not pending_sections:
        print("\nAll target sections are already translated. Nothing to do!")
        return

    if dry_run:
        print("\n[DRY RUN] Would translate the following sections:")
        for idx, s in pending_sections[:15]:
            print(f"  - Section {s.get('section_number')}: {s.get('heading_en')[:60]}")
        if len(pending_sections) > 15:
            print(f"  ... and {len(pending_sections) - 15} more.")
        print("\n[DRY RUN] Completed without API calls or database changes.")
        return

    # Initialize API client only when actively translating
    client = get_groq_client()
    load_dotenv(BACKEND_DIR / ".env")
    model = os.getenv("GROQ_MODEL", "openai/gpt-oss-120b")
    print(f"Using Groq model: {model}\n")

    translated_count = 0
    failed_sections = []

    for item_idx, (sec_idx, s) in enumerate(pending_sections, start=1):
        sec_num = s.get("section_number")
        print(f"[{item_idx}/{len(pending_sections)}] Translating Section {sec_num}: {s.get('heading_en')}...")

        try:
            heading_te, text_te = translate_section(client, model, s, act_name)

            # Preserve original English text and attach Telugu translations
            s["heading_te"] = heading_te
            s["text_te"] = text_te
            s["translation_status"] = "translated"

            # Save JSON progress
            save_sections_json(sections_path, sections)

            # Save SQLite DB progress
            if sync_db:
                update_database_section(act_code, str(sec_num), heading_te, text_te, "translated")

            translated_count += 1
            print(f"  -> Successfully translated and saved Section {sec_num}.")

        except Exception as error:
            print(f"  ERROR: Section {sec_num} translation failed: {error}")
            s["translation_status"] = "failed"
            save_sections_json(sections_path, sections)
            if sync_db:
                update_database_section(act_code, str(sec_num), s.get("heading_te", ""), s.get("text_te", ""), "failed")
            failed_sections.append(sec_num)

    print("\n=======================================================")
    print(f"Translation run completed for {act_code.upper()}.")
    print(f"Sections translated in this run: {translated_count}")
    print(f"Sections failed in this run: {failed_sections}")
    print(f"Updated JSON file: {sections_path}")
    print("=======================================================\n")


def main():
    parser = argparse.ArgumentParser(
        description="LexIndia-AI Statutory Legal Translation Engine (BNS, BNSS, BSA)"
    )
    parser.add_argument(
        "--act",
        choices=["bns", "bnss", "bsa"],
        default="bnss",
        help="Statute act code to translate (default: bnss)",
    )
    parser.add_argument(
        "--section",
        type=str,
        default=None,
        help="Translate a single specific section (e.g. --section 1 or --section 10A)",
    )
    parser.add_argument(
        "--start-from",
        type=str,
        default=None,
        help="Resume translation starting from this section number",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="Maximum number of sections to translate in this execution",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Force re-translation of already translated sections",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Simulate execution and list pending sections without calling API or modifying data",
    )
    parser.add_argument(
        "--no-db",
        action="store_true",
        help="Do not synchronize translations to SQLite database",
    )

    args = parser.parse_args()

    run_translation(
        act=args.act,
        limit=args.limit,
        section_target=args.section,
        start_from=args.start_from,
        force=args.force,
        dry_run=args.dry_run,
        sync_db=not args.no_db,
    )


if __name__ == "__main__":
    main()
