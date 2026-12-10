"""
Nyaya Mitra Legal Translation Audit Tool.

Audits translated legal sections for completeness, linguistic validity,
and data integrity across BNS, BNSS, and BSA statutes.

Checks:
- Translation status (translated, not_translated, failed)
- Presence of Telugu characters in headings and bodies
- Telugu vs English character ratio
- Length thresholds to detect truncated translations
- English copy detection (SequenceMatcher similarity >= 0.85)
- Act section count verification against canonical targets
- Exports audit findings to CSV
"""

import argparse
import csv
import json
import re
import sqlite3
import sys
from collections import Counter
from difflib import SequenceMatcher
from pathlib import Path
from typing import Any, Dict, List, Optional

# Paths
SCRIPT_DIR = Path(__file__).resolve().parent
BACKEND_DIR = SCRIPT_DIR.parent.parent
DATA_DIR = BACKEND_DIR / "data"
LAWS_DIR = DATA_DIR / "laws"
AUDITS_DIR = DATA_DIR / "audits"
DB_PATH = DATA_DIR / "lexindia.db"

TELUGU_PATTERN = re.compile(r"[\u0C00-\u0C7F]")
ENGLISH_PATTERN = re.compile(r"[A-Za-z]")
WHITESPACE_PATTERN = re.compile(r"\s+")

ACT_METADATA = {
    "bns": {
        "name": "Bharatiya Nyaya Sanhita, 2023",
        "expected_count": 358,
        "json_path": LAWS_DIR / "bns" / "sections_legacy_translations.json",
        "canonical_json": LAWS_DIR / "bns" / "sections.json",
    },
    "bnss": {
        "name": "Bharatiya Nagarik Suraksha Sanhita, 2023",
        "expected_count": 531,
        "json_path": LAWS_DIR / "bnss" / "sections.json",
        "canonical_json": LAWS_DIR / "bnss" / "sections.json",
    },
    "bsa": {
        "name": "Bharatiya Sakshya Adhiniyam, 2023",
        "expected_count": 170,
        "json_path": LAWS_DIR / "bsa" / "sections.json",
        "canonical_json": LAWS_DIR / "bsa" / "sections.json",
    },
}


def clean_text(text: Optional[str]) -> str:
    """Normalize whitespace and lowercase for similarity comparisons."""
    text = str(text or "").strip().lower()
    return WHITESPACE_PATTERN.sub(" ", text)


def audit_section(section: Dict[str, Any]) -> Dict[str, Any]:
    """Audit one section record for translation quality and integrity."""
    sec_num = str(section.get("section_number", "")).strip()
    status = str(section.get("translation_status", "")).strip()

    heading_en = str(section.get("heading_en", "") or "").strip()
    text_en = str(section.get("text_en", "") or "").strip()
    heading_te = str(section.get("heading_te", "") or "").strip()
    text_te = str(section.get("text_te", "") or "").strip()

    issues = []

    if status != "translated":
        issues.append("STATUS_NOT_TRANSLATED")

    if not heading_te:
        issues.append("MISSING_TELUGU_HEADING")

    if not text_te:
        issues.append("MISSING_TELUGU_TEXT")

    telugu_count = 0
    english_count = 0
    similarity = 0.0

    if text_te:
        telugu_count = len(TELUGU_PATTERN.findall(text_te))
        english_count = len(ENGLISH_PATTERN.findall(text_te))
        total_letters = telugu_count + english_count

        if len(text_te) < 50:
            issues.append("VERY_SHORT_TRANSLATION")

        if total_letters > 0:
            telugu_ratio = telugu_count / total_letters
            if telugu_ratio < 0.20:
                issues.append("LOW_TELUGU_CONTENT")

        # Flag text that appears almost identical to English source
        src_norm = clean_text(text_en)
        tr_norm = clean_text(text_te)

        if src_norm and tr_norm:
            similarity = SequenceMatcher(None, src_norm, tr_norm).ratio()
            if similarity >= 0.85:
                issues.append("POSSIBLE_COPIED_ENGLISH")

    if heading_te:
        heading_telugu = len(TELUGU_PATTERN.findall(heading_te))
        if heading_telugu == 0:
            issues.append("HEADING_HAS_NO_TELUGU")

    if not issues:
        issues.append("NO_AUTOMATED_FLAGS")

    return {
        "section_number": sec_num,
        "translation_status": status or "missing",
        "heading_en": heading_en,
        "heading_te": heading_te,
        "english_text_length": len(text_en),
        "telugu_text_length": len(text_te),
        "telugu_character_count": telugu_count,
        "english_character_count": english_count,
        "source_similarity": round(similarity, 3),
        "audit_result": "; ".join(issues),
    }


def load_sections_from_db(act_code: str) -> List[Dict[str, Any]]:
    """Load section records from SQLite database for an act."""
    if not DB_PATH.exists():
        raise FileNotFoundError(f"Database not found at: {DB_PATH}")

    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        rows = conn.execute("""
            SELECT section_number, heading_en, text_en,
                   heading_te, text_te, translation_status, chapter_number
            FROM sections
            WHERE act_code = ?
            ORDER BY
                CAST(section_number AS INTEGER),
                section_number
        """, (act_code,)).fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


def load_sections_from_json(act_code: str) -> List[Dict[str, Any]]:
    """Load section records from canonical JSON for an act."""
    meta = ACT_METADATA[act_code]
    path = meta["json_path"]
    if not path.exists():
        path = meta["canonical_json"]
    if not path.exists():
        raise FileNotFoundError(f"JSON not found for act {act_code}: {path}")

    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def audit_act(act_code: str, source: str = "db", save_csv: bool = True) -> Dict[str, Any]:
    """Execute audit for a single statute act."""
    meta = ACT_METADATA[act_code]
    act_name = meta["name"]
    expected_count = meta["expected_count"]

    if source == "db":
        sections = load_sections_from_db(act_code)
    else:
        sections = load_sections_from_json(act_code)

    results = [audit_section(s) for s in sections]
    status_counts = Counter(r["translation_status"] for r in results)

    flagged = [r for r in results if r["audit_result"] != "NO_AUTOMATED_FLAGS"]
    fully_translated = [r for r in results if r["audit_result"] == "NO_AUTOMATED_FLAGS"]

    AUDITS_DIR.mkdir(parents=True, exist_ok=True)
    csv_path = AUDITS_DIR / f"{act_code}_translation_audit.csv"

    if save_csv:
        columns = [
            "section_number",
            "translation_status",
            "heading_en",
            "heading_te",
            "english_text_length",
            "telugu_text_length",
            "telugu_character_count",
            "english_character_count",
            "source_similarity",
            "audit_result",
        ]
        with csv_path.open("w", newline="", encoding="utf-8-sig") as f:
            writer = csv.DictWriter(f, fieldnames=columns)
            writer.writeheader()
            writer.writerows(results)

    print(f"\n=======================================================")
    print(f"Translation Audit: {act_name} ({act_code.upper()})")
    print(f"Data Source: {source.upper()} ({DB_PATH if source == 'db' else meta['json_path']})")
    print(f"Total Sections Found: {len(results)} (Expected: {expected_count})")
    print(f"Translation Statuses: {dict(status_counts)}")
    print(f"Cleanly Translated (Zero Flags): {len(fully_translated)} ({len(fully_translated)/len(results)*100:.1f}%)")
    print(f"Sections with Flags: {len(flagged)}")
    if save_csv:
        print(f"CSV Audit Report: {csv_path}")
    print(f"=======================================================")

    if flagged and act_code == "bns":
        print("\nBNS Flagged sections sample:")
        for r in flagged[:5]:
            print(f"  Section {r['section_number']}: {r['audit_result']}")

    return {
        "act_code": act_code,
        "total": len(results),
        "expected": expected_count,
        "statuses": dict(status_counts),
        "clean_count": len(fully_translated),
        "flagged_count": len(flagged),
        "csv_path": str(csv_path),
    }


def main():
    parser = argparse.ArgumentParser(
        description="Nyaya Mitra Statutory Legal Translation Audit Tool"
    )
    parser.add_argument(
        "--act",
        choices=["bns", "bnss", "bsa", "all"],
        default="all",
        help="Act code to audit (default: all)",
    )
    parser.add_argument(
        "--source",
        choices=["db", "json"],
        default="db",
        help="Source of section records to audit (default: db)",
    )
    parser.add_argument(
        "--no-csv",
        action="store_true",
        help="Skip saving CSV audit report to backend/data/audits/",
    )

    args = parser.parse_args()

    acts_to_audit = ["bns", "bnss", "bsa"] if args.act == "all" else [args.act]

    print("\nStarting Nyaya Mitra Translation Audit across statutes...")
    summaries = []
    for act in acts_to_audit:
        summaries.append(audit_act(act, source=args.source, save_csv=not args.no_csv))

    print("\n================== AUDIT SUMMARY ==================")
    for s in summaries:
        print(
            f"{s['act_code'].upper():<6} | Total: {s['total']:<4} | "
            f"Statuses: {s['statuses']} | Flags: {s['flagged_count']}"
        )
    print("===================================================\n")


if __name__ == "__main__":
    main()
