"""
Reusable, preview-first Excel-to-Telugu importer for BNS, BNSS, BSA, and future Acts.

Reads configured Excel workbooks using explicit sheet and header-alias mappings,
preserves all source cell values verbatim (including whitespace), validates records
against the SQLite database without altering English statutory content, and applies
changes atomically only upon explicit approval.
"""

from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
from collections import defaultdict
from dataclasses import asdict, dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any

import openpyxl

BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from database import DATABASE_PATH, get_translation_progress, has_telugu, validate_act
from scripts.database.migrate_workbook_schema import get_table_columns
from scripts.database.workbook_profiles import (
    BNS_WORKBOOK_PROFILE,
    WorkbookMappingConfig,
    load_profile_from_json,
)

SECTION_ID_PATTERN = re.compile(r"^\d+[A-Za-z]*$")
ROMAN_MAP = {"I": 1, "V": 5, "X": 10, "L": 50, "C": 100, "D": 500, "M": 1000}


class WorkbookMappingError(ValueError):
    """Raised when workbook sheets or column headers fail strict resolution."""


@dataclass
class ImportedSectionRecord:
    """Common internal representation of one workbook section row."""

    act_code: str
    section_number: str
    heading_te: str
    text_te: str
    chapter_number: str | None = None
    chapter_number_supplied: str | None = None
    chapter_name: str | None = None
    keywords: list[str] | None = None
    keywords_raw: str | None = None
    related_ipc_sections: list[str] | None = None
    ipc_original: str | None = None
    is_new_provision: bool | None = None
    translation_status: str = "translated"
    translation_provenance: dict[str, Any] = field(default_factory=dict)
    original_values: dict[str, Any] = field(default_factory=dict)
    source_row: int = 0


@dataclass
class ImportedChapterRecord:
    """Aggregated workbook chapter preserving primary name and verbatim aliases."""

    act_code: str
    chapter_number: str
    chapter_number_supplied: str
    chapter_name: str
    chapter_name_aliases: list[str]
    all_supplied_chapter_names: list[str]
    sections: list[str]
    section_count: int


@dataclass
class ValidationIssue:
    """Structured pre-import validation finding."""

    severity: str  # "error" | "warning"
    code: str
    message: str
    section_number: str | None = None
    chapter_number: str | None = None
    row: int | None = None


@dataclass
class ImportPreview:
    """Complete read-only preview and proposed database change summary."""

    act_code: str
    workbook_path: str
    sheet_name: str
    header_mapping: dict[str, str]
    total_workbook_rows: int
    parsed_sections: list[ImportedSectionRecord]
    parsed_chapters: list[ImportedChapterRecord]
    issues: list[ValidationIssue]
    to_update: list[dict[str, Any]]
    unchanged: list[dict[str, Any]]
    unmatched_workbook_sections: list[str]
    missing_db_sections: list[str]
    chapter_conflicts: list[dict[str, Any]]

    @property
    def errors(self) -> list[ValidationIssue]:
        return [i for i in self.issues if i.severity == "error"]

    @property
    def warnings(self) -> list[ValidationIssue]:
        return [i for i in self.issues if i.severity == "warning"]

    @property
    def has_errors(self) -> bool:
        return len(self.errors) > 0

    def summary_counts(self) -> dict[str, int]:
        return {
            "total_workbook_rows": self.total_workbook_rows,
            "insert": 0,  # Enrichment updates existing DB provisions; unmatched reported separately
            "update": len(self.to_update),
            "unchanged": len(self.unchanged),
            "unmatched": len(self.unmatched_workbook_sections),
            "missing_in_workbook": len(self.missing_db_sections),
            "chapters_in_workbook": len(self.parsed_chapters),
            "chapter_conflicts": len(self.chapter_conflicts),
            "errors": len(self.errors),
            "warnings": len(self.warnings),
        }

    def to_dict(self) -> dict[str, Any]:
        return {
            "generated_at": datetime.now().isoformat(),
            "act_code": self.act_code,
            "workbook_path": self.workbook_path,
            "sheet_name": self.sheet_name,
            "header_mapping": self.header_mapping,
            "summary": self.summary_counts(),
            "unmatched_workbook_sections": self.unmatched_workbook_sections,
            "missing_db_sections": self.missing_db_sections,
            "chapter_conflicts": self.chapter_conflicts,
            "issues": [asdict(i) for i in self.issues],
            "proposed_updates": self.to_update,
        }


def _roman_to_int(roman: str) -> int | None:
    s = roman.strip().upper()
    if not s or any(ch not in ROMAN_MAP for ch in s):
        return None
    total = 0
    prev = 0
    for ch in reversed(s):
        val = ROMAN_MAP[ch]
        total = total - val if val < prev else total + val
        prev = val
    return total


def normalize_section_key(raw_value: Any) -> str:
    """Normalize a section identifier strictly for internal matching (e.g. ' 107a ' -> '107A')."""
    if raw_value is None:
        return ""
    if isinstance(raw_value, float) and raw_value.is_integer():
        return str(int(raw_value))
    text = str(raw_value).strip()
    match = re.fullmatch(r"(\d+)([A-Za-z]*)", text)
    if not match:
        return text
    digits, suffix = match.groups()
    return f"{int(digits)}{suffix.upper()}"


def normalize_chapter_key(raw_value: Any) -> str:
    """Extract normalized chapter identifier for matching (e.g. 'అధ్యాయం-15' -> '15')."""
    if raw_value is None:
        return ""
    if isinstance(raw_value, float) and raw_value.is_integer():
        return str(int(raw_value))
    text = str(raw_value).strip()
    digit_match = re.search(r"(\d+)", text)
    if digit_match:
        return str(int(digit_match.group(1)))
    roman_match = re.search(r"\b([IVXLCDM]+)\b", text, re.IGNORECASE)
    if roman_match:
        converted = _roman_to_int(roman_match.group(1))
        if converted is not None:
            return str(converted)
    return text


def parse_keywords_list(raw_keywords: str | None) -> list[str]:
    """Split workbook keyword cell into deduplicated tokens without mutating keywords_raw."""
    if not raw_keywords:
        return []
    tokens = re.split(r"[\r\n,;]+", raw_keywords)
    cleaned: list[str] = []
    seen: set[str] = set()
    for tok in tokens:
        item = tok.strip().strip("'\"")
        if item and item not in seen:
            seen.add(item)
            cleaned.append(item)
    return cleaned


def parse_ipc_references(
    raw_ipc: Any,
    section_number: str,
    ipc_split_overrides: dict[str, list[str]],
) -> tuple[list[str], str | None, bool]:
    """
    Parse structured IPC references while retaining raw cell value verbatim.
    Returns (related_ipc_sections, ipc_original, is_new_provision).
    """
    if raw_ipc is None:
        return [], None, False

    ipc_original = str(raw_ipc)
    trimmed = ipc_original.strip()
    if not trimmed:
        return [], ipc_original, False

    if "కొత్త" in trimmed or "క్రొత్త" in trimmed:
        return [], ipc_original, True

    # Non-applicable Telugu/English IPC labels (e.g. Section 358 'వర్తించదు ')
    if trimmed.rstrip(".") == "వర్తించదు" or trimmed.casefold().rstrip(".") in {
        "n/a",
        "na",
        "none",
        "nil",
        "not applicable",
    }:
        return [], ipc_original, False

    if section_number in ipc_split_overrides:
        return list(ipc_split_overrides[section_number]), ipc_original, False

    m_te = re.match(r"^(\d+)\s*నుండి\s*(\d+)$", trimmed)
    if m_te:
        return [f"{m_te.group(1)}-{m_te.group(2)}"], ipc_original, False

    m_to = re.match(r"^(\d+)\s+TO\s+(\d+)$", trimmed, re.IGNORECASE)
    if m_to:
        return [f"{m_to.group(1)}-{m_to.group(2)}"], ipc_original, False

    m_hyphen = re.match(r"^(\d+)\s*-\s*(\d+)$", trimmed)
    if m_hyphen:
        return [f"{m_hyphen.group(1)}-{m_hyphen.group(2)}"], ipc_original, False

    clean = trimmed.rstrip(".")
    tokens = [t.strip() for t in clean.split(",") if t.strip()]
    return tokens, ipc_original, False


def _build_alias_lookup(config: WorkbookMappingConfig) -> dict[str, set[str]]:
    active = config.active_fields()
    lookup: dict[str, set[str]] = {}
    for logical_field in active:
        aliases = config.column_aliases.get(logical_field, [])
        lookup[logical_field] = {a.strip().casefold() for a in aliases if a and a.strip()}
    return lookup


def _match_row_headers(
    row_values: list[Any],
    alias_lookup: dict[str, set[str]],
) -> tuple[dict[str, int], dict[str, str], list[str], list[str]]:
    """
    Match one candidate header row against configured field aliases.
    Returns (field_to_col_idx, field_to_header_text, ambiguous_errors, duplicate_errors).
    """
    field_to_col: dict[str, int] = {}
    field_to_header: dict[str, str] = {}
    ambiguous: list[str] = []
    duplicates: list[str] = []

    for col_idx, cell_val in enumerate(row_values):
        if cell_val is None:
            continue
        header_text = str(cell_val)
        header_norm = header_text.strip().casefold()
        if not header_norm:
            continue

        matched_fields = [
            f for f, norm_aliases in alias_lookup.items() if header_norm in norm_aliases
        ]
        if len(matched_fields) > 1:
            ambiguous.append(
                f"Header {header_text!r} (col {col_idx + 1}) matches multiple fields: {matched_fields}"
            )
            continue
        if len(matched_fields) == 1:
            logical_field = matched_fields[0]
            if logical_field in field_to_col:
                duplicates.append(
                    f"Logical field '{logical_field}' matched multiple columns: "
                    f"{field_to_header[logical_field]!r} (col {field_to_col[logical_field] + 1}) "
                    f"and {header_text!r} (col {col_idx + 1})"
                )
            else:
                field_to_col[logical_field] = col_idx
                field_to_header[logical_field] = header_text

    return field_to_col, field_to_header, ambiguous, duplicates


def resolve_sheet_and_headers(
    wb: openpyxl.Workbook,
    config: WorkbookMappingConfig,
) -> tuple[Any, int, dict[str, int], dict[str, str]]:
    """Resolve target worksheet, header row, and unambiguous column indexes."""
    if config.sheet_name is not None:
        if config.sheet_name not in wb.sheetnames:
            raise WorkbookMappingError(
                f"Worksheet '{config.sheet_name}' not found. Available sheets: {wb.sheetnames}"
            )
        target_sheet_name = config.sheet_name
    elif len(wb.sheetnames) == 1:
        target_sheet_name = wb.sheetnames[0]
    else:
        raise WorkbookMappingError(
            f"Workbook has multiple sheets {wb.sheetnames}; explicit sheet_name is required."
        )

    sheet = wb[target_sheet_name]
    alias_lookup = _build_alias_lookup(config)

    if config.header_row is not None:
        candidate_rows = [config.header_row]
    else:
        candidate_rows = list(range(1, min(16, (sheet.max_row or 15) + 1)))

    matches: list[tuple[int, dict[str, int], dict[str, str]]] = []
    last_row_headers: list[str] = []

    for r_idx in candidate_rows:
        row_cells = next(
            sheet.iter_rows(min_row=r_idx, max_row=r_idx, values_only=True),
            (),
        )
        row_vals = list(row_cells)
        if not any(v is not None and str(v).strip() for v in row_vals):
            continue
        last_row_headers = [str(v) for v in row_vals if v is not None]

        field_to_col, field_to_header, ambiguous, duplicates = _match_row_headers(
            row_vals, alias_lookup
        )
        if ambiguous or duplicates:
            problems = "; ".join(ambiguous + duplicates)
            raise WorkbookMappingError(
                f"Ambiguous or duplicate column mapping on row {r_idx}: {problems}"
            )

        if config.header_row is not None:
            missing_req = sorted(config.required_fields - set(field_to_col.keys()))
            if missing_req:
                raise WorkbookMappingError(
                    f"Missing required columns {missing_req} on header row {r_idx}. "
                    f"Detected headers: {last_row_headers}"
                )
            return sheet, r_idx, field_to_col, field_to_header

        if config.required_fields.issubset(field_to_col.keys()):
            matches.append((r_idx, field_to_col, field_to_header))

    if len(matches) == 1:
        r_idx, field_to_col, field_to_header = matches[0]
        return sheet, r_idx, field_to_col, field_to_header
    if len(matches) > 1:
        rows = [m[0] for m in matches]
        raise WorkbookMappingError(
            f"Ambiguous header detection: rows {rows} all match required fields. "
            "Specify header_row explicitly."
        )

    raise WorkbookMappingError(
        f"Could not locate all required columns {sorted(config.required_fields)} "
        f"in sheet '{target_sheet_name}'. Sample detected headers: {last_row_headers}"
    )


def parse_workbook(
    config: WorkbookMappingConfig,
) -> tuple[str, dict[str, str], list[ImportedSectionRecord], list[ImportedChapterRecord], list[ValidationIssue]]:
    """
    Read the Excel workbook in read-only mode, preserve exact cell values,
    and build normalized internal section and chapter records.
    """
    if not config.workbook_path.exists():
        raise FileNotFoundError(f"Workbook not found: {config.workbook_path}")

    wb = openpyxl.load_workbook(config.workbook_path, data_only=True, read_only=True)
    try:
        sheet, header_row_idx, field_to_col, field_to_header = resolve_sheet_and_headers(
            wb, config
        )
        sheet_title = sheet.title
        act_code = config.normalized_act_code()

        sections: list[ImportedSectionRecord] = []
        issues: list[ValidationIssue] = []
        seen_section_rows: dict[str, list[int]] = defaultdict(list)

        for row_idx, row_tuple in enumerate(
            sheet.iter_rows(min_row=header_row_idx + 1, values_only=True),
            start=header_row_idx + 1,
        ):
            row_vals = list(row_tuple)
            # Check only mapped columns + general emptiness
            if not any(v is not None and str(v).strip() != "" for v in row_vals):
                continue

            def _cell(logical_field: str) -> Any:
                idx = field_to_col.get(logical_field)
                if idx is None or idx >= len(row_vals):
                    return None
                return row_vals[idx]

            original_values = {
                logical_field: _cell(logical_field)
                for logical_field in field_to_col
            }

            raw_sec = _cell("section_number")
            sec_key = normalize_section_key(raw_sec)
            if not sec_key or not SECTION_ID_PATTERN.fullmatch(sec_key):
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="INVALID_SECTION_NUMBER",
                        message=f"Invalid or empty section_number {raw_sec!r} at row {row_idx}.",
                        section_number=sec_key or None,
                        row=row_idx,
                    )
                )
                continue

            seen_section_rows[sec_key].append(row_idx)

            raw_h_te = _cell("heading_te")
            raw_t_te = _cell("text_te")
            heading_te = str(raw_h_te) if raw_h_te is not None else ""
            text_te = str(raw_t_te) if raw_t_te is not None else ""

            if not heading_te.strip():
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="EMPTY_HEADING_TE",
                        message=f"Section {sec_key} has empty heading_te at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )
            elif not has_telugu(heading_te):
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="NON_TELUGU_HEADING_TE",
                        message=f"Section {sec_key} heading_te lacks Telugu Unicode characters at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )

            if not text_te.strip():
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="EMPTY_TEXT_TE",
                        message=f"Section {sec_key} has empty text_te at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )
            elif not has_telugu(text_te):
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="NON_TELUGU_TEXT_TE",
                        message=f"Section {sec_key} text_te lacks Telugu Unicode characters at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )

            # Optional / Act-configured chapter fields
            raw_ch_num = _cell("chapter_number")
            raw_ch_name = _cell("chapter_name")
            ch_sup = str(raw_ch_num) if raw_ch_num is not None else None
            ch_key = normalize_chapter_key(raw_ch_num) if raw_ch_num is not None else None
            ch_name = str(raw_ch_name) if raw_ch_name is not None else None

            if "chapter_number" in config.required_fields and not ch_key:
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="EMPTY_CHAPTER_NUMBER",
                        message=f"Section {sec_key} missing required chapter_number at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )
            if "chapter_name" in config.required_fields and (ch_name is None or not ch_name.strip()):
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="EMPTY_CHAPTER_NAME",
                        message=f"Section {sec_key} missing required chapter_name at row {row_idx}.",
                        section_number=sec_key,
                        row=row_idx,
                    )
                )
            if ch_key and ch_key in config.exclude_chapters:
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="EXCLUDED_CHAPTER",
                        message=f"Section {sec_key} references excluded chapter '{ch_key}' at row {row_idx}.",
                        section_number=sec_key,
                        chapter_number=ch_key,
                        row=row_idx,
                    )
                )

            # Optional keywords
            keywords: list[str] | None = None
            keywords_raw: str | None = None
            if "keywords" in field_to_col:
                raw_kw = _cell("keywords")
                keywords_raw = str(raw_kw) if raw_kw is not None else ""
                keywords = parse_keywords_list(keywords_raw)

            # Optional IPC cross-references
            related_ipc: list[str] | None = None
            ipc_original: str | None = None
            is_new_prov: bool | None = None
            if "related_ipc" in field_to_col:
                related_ipc, ipc_original, is_new_prov = parse_ipc_references(
                    _cell("related_ipc"), sec_key, config.ipc_split_overrides
                )

            provenance = {
                "source_type": config.provenance_source_type,
                "workbook": config.workbook_path.name,
                "sheet": sheet_title,
                "row": row_idx,
            }

            sections.append(
                ImportedSectionRecord(
                    act_code=act_code,
                    section_number=sec_key,
                    heading_te=heading_te,
                    text_te=text_te,
                    chapter_number=ch_key,
                    chapter_number_supplied=ch_sup,
                    chapter_name=ch_name,
                    keywords=keywords,
                    keywords_raw=keywords_raw,
                    related_ipc_sections=related_ipc,
                    ipc_original=ipc_original,
                    is_new_provision=is_new_prov,
                    translation_status="translated",
                    translation_provenance=provenance,
                    original_values=original_values,
                    source_row=row_idx,
                )
            )
    finally:
        wb.close()

    # Flag duplicate section numbers
    for sec_key, rows in seen_section_rows.items():
        if len(rows) > 1:
            issues.append(
                ValidationIssue(
                    severity="error",
                    code="DUPLICATE_SECTION_NUMBER",
                    message=f"Duplicate section_number '{sec_key}' found in workbook rows {rows}.",
                    section_number=sec_key,
                )
            )

    # Sort sections in legal order (row-order independent)
    def _sec_sort_key(rec: ImportedSectionRecord) -> tuple[int, str]:
        m = re.match(r"^(\d+)(.*)$", rec.section_number)
        return (int(m.group(1)), m.group(2)) if m else (0, rec.section_number)

    sections.sort(key=_sec_sort_key)

    # Aggregate chapters (exact verbatim names & aliases, no stripping)
    chapters: list[ImportedChapterRecord] = []
    if "chapter_number" in field_to_col:
        ch_groups: dict[str, list[ImportedSectionRecord]] = defaultdict(list)
        for rec in sections:
            if rec.chapter_number:
                ch_groups[rec.chapter_number].append(rec)

        def _ch_sort_key(ch_id: str) -> tuple[int, str]:
            return (0, f"{int(ch_id):09d}") if ch_id.isdigit() else (1, ch_id)

        for ch_key in sorted(ch_groups.keys(), key=_ch_sort_key):
            recs = ch_groups[ch_key]
            all_names = list(
                dict.fromkeys(r.chapter_name for r in recs if r.chapter_name is not None)
            )
            primary_name = all_names[0] if all_names else ""
            aliases = all_names[1:]
            supplied_labels = list(
                dict.fromkeys(
                    r.chapter_number_supplied
                    for r in recs
                    if r.chapter_number_supplied is not None
                )
            )
            if len(supplied_labels) > 1:
                issues.append(
                    ValidationIssue(
                        severity="warning",
                        code="MULTIPLE_CHAPTER_LABELS",
                        message=f"Chapter '{ch_key}' has multiple supplied labels: {supplied_labels}.",
                        chapter_number=ch_key,
                    )
                )
            if len(all_names) > 1:
                issues.append(
                    ValidationIssue(
                        severity="warning",
                        code="CONFLICTING_CHAPTER_NAMES",
                        message=(
                            f"Chapter '{ch_key}' has {len(all_names)} distinct names; "
                            f"using first '{primary_name}' with aliases {aliases}."
                        ),
                        chapter_number=ch_key,
                    )
                )

            chapters.append(
                ImportedChapterRecord(
                    act_code=config.normalized_act_code(),
                    chapter_number=ch_key,
                    chapter_number_supplied=supplied_labels[0] if supplied_labels else ch_key,
                    chapter_name=primary_name,
                    chapter_name_aliases=aliases,
                    all_supplied_chapter_names=all_names,
                    sections=[r.section_number for r in recs],
                    section_count=len(recs),
                )
            )

    return sheet_title, field_to_header, sections, chapters, issues


def preview_workbook_import(
    conn: sqlite3.Connection,
    config: WorkbookMappingConfig,
) -> ImportPreview:
    """Validate parsed workbook records against SQLite and build a proposed changeset."""
    act_code = validate_act(config.act_code, conn)
    sheet_title, header_mapping, sections, chapters, issues = parse_workbook(config)

    db_rows = conn.execute(
        """
        SELECT section_number, heading_en, text_en, heading_te, text_te,
               translation_status, chapter_number, source
        FROM sections
        WHERE act_code = ?
        """,
        (act_code,),
    ).fetchall()
    db_by_upper = {str(r["section_number"]).upper(): dict(r) for r in db_rows}

    db_chapters = {
        str(r["chapter_number"]): dict(r)
        for r in conn.execute(
            "SELECT chapter_number, heading_en, heading_te FROM chapters WHERE act_code = ?",
            (act_code,),
        ).fetchall()
    }

    # Verify chapter references when sync_chapters=False
    if chapters and not config.sync_chapters:
        for c in chapters:
            if c.chapter_number not in db_chapters:
                issues.append(
                    ValidationIssue(
                        severity="error",
                        code="INVALID_CHAPTER_REFERENCE",
                        message=(
                            f"Workbook chapter '{c.chapter_number}' does not exist in DB "
                            f"chapters table for act '{act_code}'."
                        ),
                        chapter_number=c.chapter_number,
                    )
                )

    to_update: list[dict[str, Any]] = []
    unchanged: list[dict[str, Any]] = []
    unmatched: list[str] = []
    chapter_conflicts: list[dict[str, Any]] = []
    matched_upper_keys: set[str] = set()

    for rec in sections:
        key_upper = rec.section_number.upper()
        if key_upper not in db_by_upper:
            unmatched.append(rec.section_number)
            issues.append(
                ValidationIssue(
                    severity="error" if not config.allow_new_sections else "warning",
                    code="UNKNOWN_SECTION_NUMBER",
                    message=(
                        f"Workbook section '{rec.section_number}' does not exist in DB "
                        f"for act '{act_code}' (row {rec.source_row})."
                    ),
                    section_number=rec.section_number,
                    row=rec.source_row,
                )
            )
            continue

        matched_upper_keys.add(key_upper)
        db_rec = db_by_upper[key_upper]

        if rec.chapter_number and db_rec["chapter_number"] != rec.chapter_number:
            conflict = {
                "section_number": db_rec["section_number"],
                "db_chapter_number": db_rec["chapter_number"],
                "workbook_chapter_number": rec.chapter_number,
                "workbook_chapter_name": rec.chapter_name,
            }
            chapter_conflicts.append(conflict)
            issues.append(
                ValidationIssue(
                    severity="warning",
                    code="CHAPTER_ASSIGNMENT_DIFF",
                    message=(
                        f"Section {db_rec['section_number']}: DB chapter '{db_rec['chapter_number']}' "
                        f"differs from workbook chapter '{rec.chapter_number}'."
                    ),
                    section_number=db_rec["section_number"],
                    chapter_number=rec.chapter_number,
                    row=rec.source_row,
                )
            )

        changed_fields: list[str] = []
        if db_rec["heading_te"] != rec.heading_te:
            changed_fields.append("heading_te")
        if db_rec["text_te"] != rec.text_te:
            changed_fields.append("text_te")
        if db_rec["translation_status"] != rec.translation_status:
            changed_fields.append("translation_status")
        if config.sync_chapters and rec.chapter_number and db_rec["chapter_number"] != rec.chapter_number:
            changed_fields.append("chapter_number")

        entry = {
            "section_number": db_rec["section_number"],
            "changed_fields": changed_fields,
            "previous_status": db_rec["translation_status"],
            "new_status": rec.translation_status,
        }
        if changed_fields or rec.keywords_raw is not None or rec.ipc_original is not None:
            to_update.append(entry)
        else:
            unchanged.append(entry)

    missing_db = [
        db_by_upper[k]["section_number"]
        for k in sorted(
            db_by_upper.keys() - matched_upper_keys,
            key=lambda x: (
                int(re.match(r"^(\d+)", x).group(1)) if re.match(r"^(\d+)", x) else 0,
                x,
            ),
        )
    ]
    if missing_db:
        issues.append(
            ValidationIssue(
                severity="warning",
                code="MISSING_DB_SECTIONS",
                message=(
                    f"{len(missing_db)} section(s) present in DB for '{act_code}' "
                    f"were not in workbook (sample: {missing_db[:10]})."
                ),
            )
        )

    return ImportPreview(
        act_code=act_code,
        workbook_path=str(config.workbook_path),
        sheet_name=sheet_title,
        header_mapping=header_mapping,
        total_workbook_rows=len(sections),
        parsed_sections=sections,
        parsed_chapters=chapters,
        issues=issues,
        to_update=to_update,
        unchanged=unchanged,
        unmatched_workbook_sections=unmatched,
        missing_db_sections=missing_db,
        chapter_conflicts=chapter_conflicts,
    )


def format_preview_markdown(preview: ImportPreview) -> str:
    """Render a human-readable Markdown validation and preview summary."""
    counts = preview.summary_counts()
    lines = [
        f"# Workbook Import Preview — {preview.act_code.upper()}",
        "",
        f"- **Workbook:** `{preview.workbook_path}`",
        f"- **Worksheet:** `{preview.sheet_name}`",
        f"- **Header Mapping:** `{json.dumps(preview.header_mapping, ensure_ascii=False)}`",
        "",
        "## Proposed Change Summary",
        f"- Total workbook rows parsed: **{counts['total_workbook_rows']}**",
        f"- Sections to update: **{counts['update']}**",
        f"- Unchanged sections: **{counts['unchanged']}**",
        f"- Unmatched workbook sections: **{counts['unmatched']}**",
        f"- DB sections missing from workbook: **{counts['missing_in_workbook']}**",
        f"- Workbook chapters detected: **{counts['chapters_in_workbook']}**",
        f"- Section-to-chapter diffs vs DB: **{counts['chapter_conflicts']}**",
        f"- Validation Errors: **{counts['errors']}** | Warnings: **{counts['warnings']}**",
    ]
    if preview.issues:
        lines.extend(["", "## Validation Findings (Top 25)"])
        for issue in preview.issues[:25]:
            lines.append(f"- **[{issue.severity.upper()}] {issue.code}:** {issue.message}")
        if len(preview.issues) > 25:
            lines.append(f"- ... and {len(preview.issues) - 25} more findings.")
    return "\n".join(lines)


def _sync_chapters_in_tx(
    conn: sqlite3.Connection,
    act_code: str,
    chapters: list[ImportedChapterRecord],
    source_name: str,
) -> None:
    """Synchronize workbook chapters safely without violating FK constraints or creating excluded chapters."""
    existing_cols = get_table_columns(conn, "chapters")
    has_extended = {
        "chapter_number_supplied",
        "heading_te_aliases",
        "all_supplied_chapter_names",
    }.issubset(existing_cols)

    existing_rows = {
        str(r["chapter_number"]): dict(r)
        for r in conn.execute(
            "SELECT * FROM chapters WHERE act_code = ?", (act_code,)
        ).fetchall()
    }

    target_ch_nums = {c.chapter_number for c in chapters}

    # Upsert target chapters first so section FK updates succeed cleanly
    for order_idx, ch in enumerate(chapters, start=1):
        prev = existing_rows.get(ch.chapter_number)
        heading_en = prev["heading_en"] if prev else ""
        ch_order = int(ch.chapter_number) if ch.chapter_number.isdigit() else order_idx

        if prev is None:
            if has_extended:
                conn.execute(
                    """
                    INSERT INTO chapters (
                        act_code, chapter_number, heading_en, heading_te,
                        chapter_order, source, chapter_number_supplied,
                        heading_te_aliases, all_supplied_chapter_names
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        act_code,
                        ch.chapter_number,
                        heading_en,
                        ch.chapter_name,
                        ch_order,
                        source_name,
                        ch.chapter_number_supplied,
                        json.dumps(ch.chapter_name_aliases, ensure_ascii=False),
                        json.dumps(ch.all_supplied_chapter_names, ensure_ascii=False),
                    ),
                )
            else:
                conn.execute(
                    """
                    INSERT INTO chapters (
                        act_code, chapter_number, heading_en, heading_te, chapter_order, source
                    )
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (act_code, ch.chapter_number, heading_en, ch.chapter_name, ch_order, source_name),
                )
        else:
            if has_extended:
                conn.execute(
                    """
                    UPDATE chapters
                    SET heading_te = ?, chapter_order = ?, source = ?,
                        chapter_number_supplied = ?, heading_te_aliases = ?,
                        all_supplied_chapter_names = ?
                    WHERE act_code = ? AND chapter_number = ?
                    """,
                    (
                        ch.chapter_name,
                        ch_order,
                        source_name,
                        ch.chapter_number_supplied,
                        json.dumps(ch.chapter_name_aliases, ensure_ascii=False),
                        json.dumps(ch.all_supplied_chapter_names, ensure_ascii=False),
                        act_code,
                        ch.chapter_number,
                    ),
                )
            else:
                conn.execute(
                    """
                    UPDATE chapters
                    SET heading_te = ?, chapter_order = ?, source = ?
                    WHERE act_code = ? AND chapter_number = ?
                    """,
                    (ch.chapter_name, ch_order, source_name, act_code, ch.chapter_number),
                )

    # Re-link sections to workbook chapters before removing obsolete chapters (e.g., BNS Ch 16)
    for ch in chapters:
        for sec_num in ch.sections:
            conn.execute(
                """
                UPDATE sections
                SET chapter_number = ?
                WHERE act_code = ? AND UPPER(section_number) = UPPER(?)
                """,
                (ch.chapter_number, act_code, sec_num),
            )

    obsolete_chapters = [cn for cn in existing_rows if cn not in target_ch_nums]
    for ob_ch in obsolete_chapters:
        conn.execute(
            "DELETE FROM chapters WHERE act_code = ? AND chapter_number = ?",
            (act_code, ob_ch),
        )


def apply_workbook_import(
    conn: sqlite3.Connection,
    config: WorkbookMappingConfig,
    preview: ImportPreview | None = None,
    approved: bool = False,
) -> dict[str, Any]:
    """
    Transactionally apply a validated preview to SQLite.

    Requires `approved=True` and zero validation errors. Never modifies English
    `heading_en` or `text_en` columns, and verifies cross-act isolation and
    foreign-key integrity before committing.
    """
    if not approved:
        raise PermissionError("Import apply requires explicit approval (approved=True).")

    if preview is None:
        preview = preview_workbook_import(conn, config)

    if preview.has_errors:
        err_msgs = "; ".join(e.message for e in preview.errors[:5])
        raise ValueError(f"Cannot apply import with {len(preview.errors)} validation error(s): {err_msgs}")

    act_code = preview.act_code
    source_name = config.workbook_path.name

    # Pre-apply snapshots for strict English immutability & cross-act isolation checks
    pre_english = {
        r["section_number"]: (r["heading_en"], r["text_en"])
        for r in conn.execute(
            "SELECT section_number, heading_en, text_en FROM sections WHERE act_code = ?",
            (act_code,),
        ).fetchall()
    }
    pre_other_acts_counts = {
        r["act_code"]: r["cnt"]
        for r in conn.execute(
            "SELECT act_code, COUNT(*) AS cnt FROM sections WHERE act_code != ? GROUP BY act_code",
            (act_code,),
        ).fetchall()
    }

    sec_cols = get_table_columns(conn, "sections")
    has_ext_sec = {
        "chapter_name_te",
        "keywords_json",
        "keywords_raw",
        "related_ipc_json",
        "ipc_original",
        "is_new_provision",
        "translation_provenance",
    }.issubset(sec_cols)

    legacy_exists = (
        conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bns_sections'"
        ).fetchone()
        is not None
    )

    updated_count = 0
    with conn:
        if config.sync_chapters and preview.parsed_chapters:
            _sync_chapters_in_tx(conn, act_code, preview.parsed_chapters, source_name)

        for rec in preview.parsed_sections:
            row = conn.execute(
                """
                SELECT section_number FROM sections
                WHERE act_code = ? AND UPPER(section_number) = UPPER(?)
                """,
                (act_code, rec.section_number),
            ).fetchone()
            if not row:
                raise ValueError(f"Section '{rec.section_number}' vanished before apply.")
            exact_sec_num = row["section_number"]

            if has_ext_sec:
                conn.execute(
                    """
                    UPDATE sections
                    SET heading_te = ?,
                        text_te = ?,
                        translation_status = ?,
                        source = ?,
                        chapter_name_te = ?,
                        keywords_json = ?,
                        keywords_raw = ?,
                        related_ipc_json = ?,
                        ipc_original = ?,
                        is_new_provision = ?,
                        translation_provenance = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE act_code = ? AND section_number = ?
                    """,
                    (
                        rec.heading_te,
                        rec.text_te,
                        rec.translation_status,
                        source_name,
                        rec.chapter_name or "",
                        json.dumps(rec.keywords or [], ensure_ascii=False),
                        rec.keywords_raw or "",
                        json.dumps(rec.related_ipc_sections or [], ensure_ascii=False),
                        rec.ipc_original,
                        1 if rec.is_new_provision else 0,
                        json.dumps(rec.translation_provenance, ensure_ascii=False),
                        act_code,
                        exact_sec_num,
                    ),
                )
            else:
                conn.execute(
                    """
                    UPDATE sections
                    SET heading_te = ?,
                        text_te = ?,
                        translation_status = ?,
                        source = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE act_code = ? AND section_number = ?
                    """,
                    (
                        rec.heading_te,
                        rec.text_te,
                        rec.translation_status,
                        source_name,
                        act_code,
                        exact_sec_num,
                    ),
                )

            # Mirror numeric BNS records to legacy bns_sections table if present
            if legacy_exists and act_code == "bns" and str(exact_sec_num).isdigit():
                conn.execute(
                    """
                    UPDATE bns_sections
                    SET heading_te = ?,
                        text_te = ?,
                        translation_status = ?,
                        source = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE section_number = ?
                    """,
                    (
                        rec.heading_te,
                        rec.text_te,
                        rec.translation_status,
                        source_name,
                        int(exact_sec_num),
                    ),
                )

            updated_count += 1

        fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
        if fk_violations:
            raise sqlite3.IntegrityError(f"Foreign key violations after import: {fk_violations}")

        # Verify English statutory content immutability before commit
        post_english = {
            r["section_number"]: (r["heading_en"], r["text_en"])
            for r in conn.execute(
                "SELECT section_number, heading_en, text_en FROM sections WHERE act_code = ?",
                (act_code,),
            ).fetchall()
        }
        if pre_english != post_english:
            raise RuntimeError("English statutory text/heading mutation detected! Rolling back.")

    # Post-commit integrity & isolation checks
    integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
    if integrity != "ok":
        raise sqlite3.DatabaseError(f"Post-import integrity_check failed: {integrity}")

    post_other_acts_counts = {
        r["act_code"]: r["cnt"]
        for r in conn.execute(
            "SELECT act_code, COUNT(*) AS cnt FROM sections WHERE act_code != ? GROUP BY act_code",
            (act_code,),
        ).fetchall()
    }
    if pre_other_acts_counts != post_other_acts_counts:
        raise RuntimeError("Cross-act row counts changed unexpectedly!")

    progress = get_translation_progress(act=act_code, connection=conn)
    return {
        "act_code": act_code,
        "updated_sections": updated_count,
        "chapters_synced": config.sync_chapters,
        "integrity_check": integrity,
        "translation_progress": progress,
    }


def _backup_database(db_path: Path) -> Path:
    backup_dir = db_path.parent / "backups"
    backup_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    backup_path = backup_dir / f"lexindia_pre_workbook_import_{stamp}.db"
    src = sqlite3.connect(db_path)
    dst = sqlite3.connect(backup_path)
    with dst:
        src.backup(dst)
    dst.close()
    src.close()
    return backup_path


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Reusable Excel-to-Telugu Importer (preview-first)."
    )
    parser.add_argument("--act", default="bns", help="Act code (bns, bnss, bsa).")
    parser.add_argument("--config", type=Path, default=None, help="Optional JSON mapping config.")
    parser.add_argument("--db-path", type=Path, default=DATABASE_PATH, help="SQLite DB path.")
    parser.add_argument("--apply", action="store_true", help="Apply validated changes to DB.")
    parser.add_argument("--confirm", action="store_true", help="Explicit confirmation for --apply.")
    args = parser.parse_args()

    if args.config is not None:
        config = load_profile_from_json(args.config)
    elif args.act.strip().lower() == "bns":
        config = BNS_WORKBOOK_PROFILE
    else:
        raise SystemExit(
            f"For act '{args.act}', supply an explicit --config JSON mapping file."
        )

    if not args.apply:
        ro_conn = sqlite3.connect(f"file:{args.db_path.resolve()}?mode=ro", uri=True)
        ro_conn.row_factory = sqlite3.Row
        try:
            preview = preview_workbook_import(ro_conn, config)
            print(format_preview_markdown(preview))
        finally:
            ro_conn.close()
        return

    if not args.confirm:
        raise SystemExit("Refusing to import without both --apply and --confirm.")

    backup_path = _backup_database(args.db_path)
    print(f"Pre-import backup created: {backup_path}")
    conn = sqlite3.connect(args.db_path)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    try:
        preview = preview_workbook_import(conn, config)
        result = apply_workbook_import(conn, config, preview=preview, approved=True)
        print("Import applied successfully:", result)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
