"""
Configurable Excel-to-Telugu workbook mapping profiles for Indian criminal statutes.

Supports BNS, BNSS, BSA, and future acts via explicit sheet names, header alias
lists, required/optional field definitions, and JSON profile loading without
hardcoding future BNSS/BSA header layouts.
"""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
DATA_DIR = BACKEND_DIR / "data"
LAWS_DIR = DATA_DIR / "laws"


DEFAULT_COLUMN_ALIASES: dict[str, list[str]] = {
    "act_name": ["చట్టం పేరు", "Act Name", "Law Name"],
    "chapter_number": [
        "అధ్యాయం_సంఖ్య",
        "అధ్యాయం సంఖ్య",
        "Chapter No",
        "Chapter Number",
        "Chapter",
    ],
    "chapter_name": [
        "అధ్యాయం_పేరు",
        "అధ్యాయం పేరు",
        "Chapter Name",
        "Chapter Title",
    ],
    "section_number": [
        "సెక్షన్_సంఖ్య",
        "సెక్షన్ సంఖ్య",
        "Section No",
        "Section Number",
        "Section",
    ],
    "heading_te": [
        "సెక్షన్_పేరు",
        "సెక్షన్ పేరు",
        "Section Heading",
        "Section Title",
        "Heading (Telugu)",
        "Telugu Heading",
    ],
    "text_te": [
        "వివరణ",
        "వివరణ ",
        "Telugu Text",
        "Section Text",
        "Section Text (Telugu)",
        "Text (Telugu)",
    ],
    "keywords": [
        "కీవర్డ్స్ (Search Terms)",
        "కీవర్డ్స్",
        "Keywords",
        "Search Terms",
    ],
    "related_ipc": [
        "పాత IPC సెక్షన్",
        "Old IPC Section",
        "Related IPC",
        "Related IPC Sections",
    ],
}


@dataclass
class WorkbookMappingConfig:
    """Explicit workbook parsing and column-mapping configuration for an Act."""

    act_code: str
    workbook_path: Path
    sheet_name: str | None = None
    header_row: int | None = None
    required_fields: set[str] = field(
        default_factory=lambda: {"section_number", "heading_te", "text_te"}
    )
    optional_fields: set[str] = field(default_factory=set)
    column_aliases: dict[str, list[str]] = field(
        default_factory=lambda: {k: list(v) for k, v in DEFAULT_COLUMN_ALIASES.items()}
    )
    exclude_chapters: set[str] = field(default_factory=set)
    sync_chapters: bool = False
    allow_new_sections: bool = False
    ipc_split_overrides: dict[str, list[str]] = field(default_factory=dict)
    provenance_source_type: str = "excel_workbook_supplied"

    def normalized_act_code(self) -> str:
        """Return normalized lowercase act_code."""
        return self.act_code.strip().lower()

    def active_fields(self) -> set[str]:
        """Return the union of required and optional logical fields."""
        return set(self.required_fields) | set(self.optional_fields)


def build_bns_profile(
    workbook_path: Path | None = None,
    sheet_name: str = "ORIGINAL DATA",
) -> WorkbookMappingConfig:
    """Build the authoritative workbook profile for Bharatiya Nyaya Sanhita (BNS)."""
    path = (
        Path(workbook_path)
        if workbook_path is not None
        else LAWS_DIR / "bns" / "DATA for BNS APP mainworkbook 05.12.2026.xlsx"
    )
    return WorkbookMappingConfig(
        act_code="bns",
        workbook_path=path,
        sheet_name=sheet_name,
        header_row=2,
        required_fields={
            "section_number",
            "heading_te",
            "text_te",
            "chapter_number",
            "chapter_name",
        },
        optional_fields={"act_name", "keywords", "related_ipc"},
        exclude_chapters=set(),
        sync_chapters=True,
        allow_new_sections=False,
        # Approved Task 1.5 / 2.1 / 2.8 decision: Section 325 raw "428429" -> ["428", "429"]
        ipc_split_overrides={"325": ["428", "429"]},
    )


def build_generic_act_profile(
    act_code: str,
    workbook_path: Path,
    sheet_name: str | None = None,
    header_row: int | None = None,
    required_fields: set[str] | None = None,
    optional_fields: set[str] | None = None,
    column_aliases: dict[str, list[str]] | None = None,
    sync_chapters: bool = False,
) -> WorkbookMappingConfig:
    """
    Build a reusable profile for BNSS, BSA, or another statute without
    requiring BNS-specific IPC or keyword columns.
    """
    merged_aliases = {k: list(v) for k, v in DEFAULT_COLUMN_ALIASES.items()}
    if column_aliases:
        for logical_field, aliases in column_aliases.items():
            merged_aliases[logical_field] = list(aliases)

    return WorkbookMappingConfig(
        act_code=act_code.strip().lower(),
        workbook_path=Path(workbook_path),
        sheet_name=sheet_name,
        header_row=header_row,
        required_fields=(
            set(required_fields)
            if required_fields is not None
            else {"section_number", "heading_te", "text_te"}
        ),
        optional_fields=(
            set(optional_fields)
            if optional_fields is not None
            else {"act_name", "chapter_number", "chapter_name"}
        ),
        column_aliases=merged_aliases,
        sync_chapters=sync_chapters,
        allow_new_sections=False,
    )


def load_profile_from_json(config_path: Path) -> WorkbookMappingConfig:
    """Load a WorkbookMappingConfig from a JSON configuration file."""
    path = Path(config_path)
    raw: dict[str, Any] = json.loads(path.read_text(encoding="utf-8"))

    wb_path = Path(raw["workbook_path"])
    if not wb_path.is_absolute():
        wb_path = (path.parent / wb_path).resolve()

    aliases = {k: list(v) for k, v in DEFAULT_COLUMN_ALIASES.items()}
    for logical_field, custom_aliases in (raw.get("column_aliases") or {}).items():
        aliases[logical_field] = list(custom_aliases)

    return WorkbookMappingConfig(
        act_code=str(raw["act_code"]).strip().lower(),
        workbook_path=wb_path,
        sheet_name=raw.get("sheet_name"),
        header_row=raw.get("header_row"),
        required_fields=set(
            raw.get("required_fields", ["section_number", "heading_te", "text_te"])
        ),
        optional_fields=set(raw.get("optional_fields", [])),
        column_aliases=aliases,
        exclude_chapters=set(str(c) for c in raw.get("exclude_chapters", [])),
        sync_chapters=bool(raw.get("sync_chapters", False)),
        allow_new_sections=bool(raw.get("allow_new_sections", False)),
        ipc_split_overrides={
            str(k): [str(x) for x in v]
            for k, v in (raw.get("ipc_split_overrides") or {}).items()
        },
        provenance_source_type=str(
            raw.get("provenance_source_type", "excel_workbook_supplied")
        ),
    )


BNS_WORKBOOK_PROFILE = build_bns_profile()
