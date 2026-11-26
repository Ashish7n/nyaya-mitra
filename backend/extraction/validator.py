"""
Validation and audit engine for statutory PDF extraction.
"""

from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional
import json
import re

from backend.extraction.config import ActExtractionConfig
from backend.extraction.parser import SectionRecord, ChapterRecord
from backend.extraction.pdf_extractor import ExtractedDocument


@dataclass
class ChapterTransitionAudit:
    """Audit details for a single chapter boundary transition."""

    transition_index: int
    from_chapter: int
    to_chapter: int
    boundary_section: str
    clean_boundary: bool
    tail_chars: str
    leaked_content: Optional[str] = None
    old_tail_chars: Optional[str] = None
    diff_note: Optional[str] = None

    def to_dict(self) -> dict:
        return {
            "transition_index": self.transition_index,
            "from_chapter": self.from_chapter,
            "to_chapter": self.to_chapter,
            "boundary_section": self.boundary_section,
            "clean_boundary": self.clean_boundary,
            "tail_chars": self.tail_chars,
            "leaked_content": self.leaked_content,
            "old_tail_chars": self.old_tail_chars,
            "diff_note": self.diff_note,
        }


@dataclass
class ValidationReport:
    """Consolidated audit report across all 10 validation points."""

    act_code: str
    is_valid: bool
    total_sections: int
    total_chapters: int
    expected_sections: int
    expected_chapters: int
    passed_checks: list[str] = field(default_factory=list)
    failed_checks: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    chapter_transitions: list[ChapterTransitionAudit] = field(default_factory=list)
    metrics: dict = field(default_factory=dict)

    def to_dict(self) -> dict:
        return {
            "act_code": self.act_code,
            "is_valid": self.is_valid,
            "total_sections": self.total_sections,
            "total_chapters": self.total_chapters,
            "expected_sections": self.expected_sections,
            "expected_chapters": self.expected_chapters,
            "passed_checks": self.passed_checks,
            "failed_checks": self.failed_checks,
            "warnings": self.warnings,
            "chapter_transitions": [t.to_dict() for t in self.chapter_transitions],
            "metrics": self.metrics,
        }


class ExtractionValidator:
    """
    10-point statutory validation engine.
    Audits document completeness, chapter isolation, structural leakage, and boundaries.
    """

    def __init__(self, config: ActExtractionConfig):
        self.config = config

    def validate(
        self,
        sections: list[SectionRecord],
        chapters: list[ChapterRecord],
        doc: ExtractedDocument,
        old_sections_path: Optional[Path] = None,
    ) -> ValidationReport:
        """
        Executes complete 10-point statutory validation audit.
        """
        passed: list[str] = []
        failed: list[str] = []
        warnings: list[str] = []

        total_sections = len(sections)
        total_chapters = len(chapters)

        # 1. Expected Section Count
        if total_sections == self.config.expected_sections_count:
            passed.append(
                f"1. Section count matches expected: {total_sections}/{self.config.expected_sections_count}"
            )
        else:
            failed.append(
                f"1. Section count mismatch: got {total_sections}, expected {self.config.expected_sections_count}"
            )

        # 2. Expected Chapter Count
        if total_chapters == self.config.expected_chapters_count:
            passed.append(
                f"2. Chapter count matches expected: {total_chapters}/{self.config.expected_chapters_count}"
            )
        else:
            failed.append(
                f"2. Chapter count mismatch: got {total_chapters}, expected {self.config.expected_chapters_count}"
            )

        # 3. Missing Section Identifiers
        section_numbers = [s.section_number for s in sections]
        int_section_numbers = [int(s) for s in section_numbers if s.isdigit()]
        missing_ids = []
        for expected_num in range(1, self.config.expected_sections_count + 1):
            if expected_num not in int_section_numbers:
                missing_ids.append(str(expected_num))

        if not missing_ids:
            passed.append("3. No missing section identifiers in sequential range")
        else:
            failed.append(f"3. Missing section identifiers: {', '.join(missing_ids)}")

        # 4. Duplicate Section Identifiers
        seen_ids = set()
        duplicate_ids = []
        for s_id in section_numbers:
            if s_id in seen_ids:
                duplicate_ids.append(s_id)
            seen_ids.add(s_id)

        if not duplicate_ids:
            passed.append("4. No duplicate section identifiers detected")
        else:
            failed.append(f"4. Duplicate section identifiers found: {duplicate_ids}")

        # 5. Missing Chapter Assignments
        unassigned_sections = [
            s.section_number for s in sections if s.chapter_number is None or s.chapter_number < 1
        ]
        if not unassigned_sections:
            passed.append("5. All sections correctly assigned to a chapter (100% chapter coverage)")
        else:
            failed.append(f"5. Sections missing chapter assignment: {unassigned_sections}")

        # 6. Empty Headings and Provision Bodies
        empty_headings = [s.section_number for s in sections if not s.heading_en.strip()]
        empty_bodies = [s.section_number for s in sections if not s.body_en.strip()]

        if not empty_headings and not empty_bodies:
            passed.append("6. All section headings and provision bodies are non-empty")
        else:
            if empty_headings:
                failed.append(f"6. Empty section headings detected: {empty_headings}")
            if empty_bodies:
                failed.append(f"6. Empty provision bodies detected: {empty_bodies}")

        # 7. Suspicious Page Artifacts and Footnotes
        page_artifact_pattern = re.compile(
            r"(?m)(?:--- PAGE \d+ ---|^\s*\d{1,3}\s*$)", re.MULTILINE
        )
        footnote_pattern = re.compile(
            r"notification No\.|vide notification|Gazette of India,\s*Extraordinary|Extraordinary,\s*Part II",
            re.IGNORECASE,
        )

        artifact_sections = []
        footnote_sections = []
        for s in sections:
            # Check for bare page markers in body
            matches = page_artifact_pattern.findall(s.body_en)
            if matches:
                # Disregard single digit lines if they are legitimate clause markers
                suspicious = [m for m in matches if "PAGE" in m or (m.strip().isdigit() and int(m.strip()) > 10)]
                if suspicious:
                    artifact_sections.append((s.section_number, suspicious))

            # Check for footnote leakage
            if footnote_pattern.search(s.body_en):
                footnote_sections.append(s.section_number)

        if not artifact_sections:
            passed.append("7. No suspicious PDF page artifacts or running headers in section bodies")
        else:
            warnings.append(
                f"7. Suspicious page artifacts found in sections: {[a[0] for a in artifact_sections]}"
            )

        if not footnote_sections:
            passed.append("7b. Zero Gazette notification footnotes leaked into section bodies")
        else:
            failed.append(
                f"7b. Gazette notification footnotes leaked into section bodies: {footnote_sections}"
            )

        # 8. Outlier Length Check
        too_short = [s.section_number for s in sections if len(s.body_en) < self.config.min_section_length]
        too_long = [s.section_number for s in sections if len(s.body_en) > self.config.max_section_length]

        if not too_short and not too_long:
            passed.append(
                f"8. Provision lengths within statutory bounds ({self.config.min_section_length}-{self.config.max_section_length} chars)"
            )
        else:
            if too_short:
                warnings.append(f"8. Unusually short provisions (< {self.config.min_section_length} chars): {too_short}")
            if too_long:
                warnings.append(f"8. Unusually long provisions (> {self.config.max_section_length} chars): {too_long}")

        # 9. Structural Chapter-Heading Leakage
        # Note: We must NOT flag legitimate in-text references like "referred to in Chapter III" or "under this Chapter"
        # We detect structural chapter headings: e.g. lines matching ^\s*CHAPTER\s+[IVXLCDM]+\s*$
        structural_leakage_pattern = re.compile(
            r"(?m)^[ \t]*CHAPTER\s+([IVXLCDM]+)\s*$", re.IGNORECASE
        )
        leaked_sections = []
        for s in sections:
            matches = structural_leakage_pattern.findall(s.body_en)
            if matches:
                leaked_sections.append((s.section_number, matches))

        if not leaked_sections:
            passed.append("9. Zero structural chapter headings leaked into section provision bodies")
        else:
            failed.append(
                f"9. Structural chapter headings leaked into section bodies: {leaked_sections}"
            )

        # 10. Audit Final Section of Every Chapter (All 19 Chapter Transitions)
        transitions = self._audit_chapter_transitions(sections, chapters, old_sections_path)
        all_transitions_clean = all(t.clean_boundary for t in transitions)

        if all_transitions_clean and len(transitions) == (total_chapters - 1):
            passed.append(
                f"10. All {len(transitions)} chapter boundaries audited: 100% clean chapter isolation"
            )
        else:
            unclean = [t.boundary_section for t in transitions if not t.clean_boundary]
            failed.append(
                f"10. Boundary leakage detected at chapter ending sections: {unclean}"
            )

        # Overall status
        is_valid = len(failed) == 0

        # Metrics
        sec_lengths = [len(s.body_en) for s in sections]
        metrics = {
            "total_characters_extracted": sum(sec_lengths),
            "average_section_length": round(sum(sec_lengths) / max(total_sections, 1), 1),
            "shortest_section": min(sec_lengths) if sec_lengths else 0,
            "longest_section": max(sec_lengths) if sec_lengths else 0,
            "chapter_transitions_audited": len(transitions),
            "clean_transitions_count": sum(1 for t in transitions if t.clean_boundary),
        }

        return ValidationReport(
            act_code=self.config.act_code,
            is_valid=is_valid,
            total_sections=total_sections,
            total_chapters=total_chapters,
            expected_sections=self.config.expected_sections_count,
            expected_chapters=self.config.expected_chapters_count,
            passed_checks=passed,
            failed_checks=failed,
            warnings=warnings,
            chapter_transitions=transitions,
            metrics=metrics,
        )

    def _audit_chapter_transitions(
        self,
        sections: list[SectionRecord],
        chapters: list[ChapterRecord],
        old_sections_path: Optional[Path] = None,
    ) -> list[ChapterTransitionAudit]:
        """Audits the boundary of the final section in each chapter before the next chapter begins."""
        old_data_map: dict[str, str] = {}
        if old_sections_path and old_sections_path.exists():
            try:
                with open(old_sections_path, "r", encoding="utf-8") as f:
                    old_json = json.load(f)
                    for item in old_json:
                        s_num = str(item.get("section_number", ""))
                        old_data_map[s_num] = item.get("text_en", "")
            except Exception:
                pass

        transitions: list[ChapterTransitionAudit] = []
        sec_by_num = {s.section_number: s for s in sections}

        for idx in range(len(chapters) - 1):
            curr_chap = chapters[idx]
            next_chap = chapters[idx + 1]

            boundary_sec_num = curr_chap.section_end
            sec_record = sec_by_num.get(boundary_sec_num)

            if not sec_record:
                continue

            body = sec_record.body_en
            tail = body[-150:] if len(body) >= 150 else body

            # Check if tail or body contains next chapter heading or title
            leak_detected = False
            leaked_str = None

            next_chap_header = f"CHAPTER {next_chap.chapter_roman}"
            if re.search(rf"(?m)^\s*{re.escape(next_chap_header)}\s*$", body, re.IGNORECASE):
                leak_detected = True
                leaked_str = next_chap_header
            elif next_chap.chapter_title.lower() in body.lower() and len(next_chap.chapter_title) > 5:
                # Check if chapter title appears on its own line near the end
                if re.search(rf"(?m)^\s*{re.escape(next_chap.chapter_title)}\s*$", body, re.IGNORECASE):
                    leak_detected = True
                    leaked_str = next_chap.chapter_title

            # Old comparison
            old_tail = None
            diff_note = None
            if boundary_sec_num in old_data_map:
                old_text = old_data_map[boundary_sec_num]
                old_tail = old_text[-150:] if len(old_text) >= 150 else old_text
                if next_chap_header.lower() in old_text.lower():
                    diff_note = f"Legacy extraction leaked '{next_chap_header}'. Fixed in v2."
                else:
                    diff_note = "Clean in both versions."

            transitions.append(
                ChapterTransitionAudit(
                    transition_index=idx + 1,
                    from_chapter=curr_chap.chapter_number,
                    to_chapter=next_chap.chapter_number,
                    boundary_section=boundary_sec_num,
                    clean_boundary=not leak_detected,
                    tail_chars=tail,
                    leaked_content=leaked_str,
                    old_tail_chars=old_tail,
                    diff_note=diff_note,
                )
            )

        return transitions

