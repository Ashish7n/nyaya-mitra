"""
Execution runner for legal PDF extraction, parsing, validation, and serialization.
Universal architecture supporting canonical law directories and audit trails.
"""

from pathlib import Path
from typing import Optional
import json
import sys

# Ensure repository root is in sys.path when executed directly
REPO_ROOT = Path(__file__).resolve().parent.parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from backend.extraction.config import ActExtractionConfig, BNS_CONFIG, BNSS_CONFIG, BSA_CONFIG
from backend.extraction.pdf_extractor import PdfDocumentExtractor
from backend.extraction.parser import TwoPassParser, SectionRecord, ChapterRecord
from backend.extraction.validator import ExtractionValidator, ValidationReport


class ExtractionRunner:
    """Orchestrates end-to-end statutory extraction, validation, and canonical dataset generation."""

    def __init__(
        self,
        config: ActExtractionConfig,
        output_sections_path: Optional[Path] = None,
        output_chapters_path: Optional[Path] = None,
        output_audit_path: Optional[Path] = None,
        legacy_sections_path: Optional[Path] = None,
    ):
        self.config = config
        self.output_sections_path = output_sections_path or config.sections_path
        self.output_chapters_path = output_chapters_path or config.chapters_path
        self.output_audit_path = output_audit_path or config.audit_path
        self.legacy_sections_path = legacy_sections_path or config.legacy_translations_path

    def run(self) -> tuple[list[SectionRecord], list[ChapterRecord], ValidationReport]:
        """Executes the extraction pipeline and writes canonical output artifacts."""
        print(f"\n{'='*70}")
        print(f"Starting Legal PDF Extraction: {self.config.official_title}")
        print(f"Act Code: {self.config.act_code.upper()} | PDF: {self.config.pdf_path}")
        print(f"{'='*70}\n")

        # Step 1: PDF Text Extraction with Page Provenance
        print("[1/4] Extracting PDF pages, cleaning running footers and footnotes...")
        extractor = PdfDocumentExtractor(self.config)
        doc = extractor.extract()
        print(f"      Total PDF pages: {doc.total_pages}")
        print(f"      Act substantive start page: {doc.start_page}")
        print(f"      Extracted Act text characters: {len(doc.act_text):,}")

        # Step 2: Two-Pass Structural Parsing & Boundary Resolution
        print("\n[2/4] Executing Two-Pass Structural Parser...")
        parser = TwoPassParser(self.config)
        sections, chapters, milestones = parser.parse(doc)
        print(f"      Detected Chapters: {len(chapters)}")
        print(f"      Detected Substantive Sections: {len(sections)}")
        print(f"      Total Milestones (Chapters + Subheadings + Sections): {len(milestones)}")

        # Step 3: Statutory Validation Engine (10-Point Audit + Footnotes)
        print("\n[3/4] Running Statutory Validation Engine...")
        validator = ExtractionValidator(self.config)
        report = validator.validate(
            sections=sections,
            chapters=chapters,
            doc=doc,
            old_sections_path=self.legacy_sections_path,
        )

        for check in report.passed_checks:
            print(f"      [PASS] {check}")
        for warning in report.warnings:
            print(f"      [WARN] {warning}")
        for failure in report.failed_checks:
            print(f"      [FAIL] {failure}")

        print(f"\n      Validation Status: {'SUCCESS' if report.is_valid else 'FAILED'}")

        # Step 4: Write Canonical Files
        print("\n[4/4] Writing canonical dataset files...")
        self.output_sections_path.parent.mkdir(parents=True, exist_ok=True)
        self.output_chapters_path.parent.mkdir(parents=True, exist_ok=True)
        self.output_audit_path.parent.mkdir(parents=True, exist_ok=True)

        # Serialize Sections (Canonical English baseline, preserving standard fields)
        sections_data = []
        for s in sections:
            item = s.to_dict()
            item["heading_te"] = ""
            item["text_te"] = ""
            item["translation_status"] = "not_translated"
            sections_data.append(item)

        self.output_sections_path.write_text(
            json.dumps(sections_data, indent=2, ensure_ascii=False),
            encoding="utf-8",
        )
        print(f"      Saved canonical sections ({len(sections_data)} records) -> {self.output_sections_path}")

        # Serialize Chapters
        chapters_data = [c.to_dict() for c in chapters]
        self.output_chapters_path.write_text(
            json.dumps(chapters_data, indent=2, ensure_ascii=False),
            encoding="utf-8",
        )
        print(f"      Saved canonical chapters ({len(chapters_data)} records) -> {self.output_chapters_path}")

        # Serialize Audit Report
        self.output_audit_path.write_text(
            json.dumps(report.to_dict(), indent=2, ensure_ascii=False),
            encoding="utf-8",
        )
        print(f"      Saved extraction audit report -> {self.output_audit_path}")

        print(f"\n{'='*70}")
        print("Canonical Extraction and Validation Pipeline Completed Successfully.")
        print(f"{'='*70}\n")

        return sections, chapters, report


if __name__ == "__main__":
    act = sys.argv[1].lower() if len(sys.argv) > 1 else "bsa"
    config_map = {
        "bns": BNS_CONFIG,
        "bnss": BNSS_CONFIG,
        "bsa": BSA_CONFIG,
    }
    cfg = config_map.get(act)
    if not cfg:
        print(f"Unknown act: '{act}'. Available: {list(config_map.keys())}")
        sys.exit(1)
    runner = ExtractionRunner(cfg)
    runner.run()
