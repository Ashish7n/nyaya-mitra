"""
Two-pass structural parser for legal legislation documents.
"""

from dataclasses import dataclass
from typing import Optional
import re

from backend.extraction.config import ActExtractionConfig
from backend.extraction.pdf_extractor import ExtractedDocument
from backend.extraction.cleaner import LegalTextCleaner


def roman_to_int(roman: str) -> int:
    """Converts a Roman numeral string (e.g. 'I', 'XX', 'XXXIX') to an integer."""
    roman_map = {
        "I": 1,
        "V": 5,
        "X": 10,
        "L": 50,
        "C": 100,
        "D": 500,
        "M": 1000,
    }
    s = roman.upper().strip()
    total = 0
    prev_val = 0
    for char in reversed(s):
        val = roman_map.get(char, 0)
        if val >= prev_val:
            total += val
        else:
            total -= val
        prev_val = val
    return total if total > 0 else 1


@dataclass
class Milestone:
    """Represents a structural anchor in the document."""

    kind: str  # 'chapter', 'subheading', 'section', 'document_end'
    identifier: str  # e.g. '1', 'I', '107A', or ''
    title: str  # Header title or descriptive label
    start_pos: int  # Start character index in act_text
    header_end_pos: int  # End character index of the header line/block
    raw_header: str  # Original text of the header


@dataclass
class SectionRecord:
    """Complete statutory section record."""

    act_code: str
    section_number: str
    heading_en: str
    body_en: str
    text_en: str
    chapter_number: int
    chapter_title: str
    subheading: Optional[str]
    page_start: int
    page_end: int
    raw_text: str

    def to_dict(self) -> dict:
        """Serializes to dictionary compatible with backend and unified schemas."""
        return {
            "act_code": self.act_code,
            "section_number": self.section_number,
            "heading_en": self.heading_en,
            "body_en": self.body_en,
            "text_en": self.text_en,
            "chapter_number": self.chapter_number,
            "chapter_title": self.chapter_title,
            "subheading": self.subheading,
            "page_start": self.page_start,
            "page_end": self.page_end,
            "raw_text": self.raw_text,
        }


@dataclass
class ChapterRecord:
    """Metadata record for a legislation chapter."""

    act_code: str
    chapter_number: int
    chapter_roman: str
    chapter_title: str
    section_start: str
    section_end: str
    total_sections: int
    page_start: int
    page_end: int

    def to_dict(self) -> dict:
        """Serializes to dictionary."""
        return {
            "act_code": self.act_code,
            "chapter_number": self.chapter_number,
            "chapter_roman": self.chapter_roman,
            "chapter_title": self.chapter_title,
            "section_start": self.section_start,
            "section_end": self.section_end,
            "total_sections": self.total_sections,
            "page_start": self.page_start,
            "page_end": self.page_end,
        }


class TwoPassParser:
    """
    Two-pass parser for statutory acts.

    Pass 1: Independently detects chapters, subheadings, and section anchors.
    Pass 2: Resolves section boundaries strictly before subsequent milestones,
            preventing chapter headings and titles from leaking into provision text.
    """

    def __init__(self, config: ActExtractionConfig):
        self.config = config
        self.cleaner = LegalTextCleaner()

    def parse(
        self, doc: ExtractedDocument
    ) -> tuple[list[SectionRecord], list[ChapterRecord], list[Milestone]]:
        """
        Executes the two-pass parse on the extracted document.

        Returns:
            (sections, chapters, milestones)
        """
        act_text = doc.act_text

        # ----------------------------------------------------
        # Pass 1: Structural Detection
        # ----------------------------------------------------
        milestones: list[Milestone] = []

        # 1. Detect Section Candidates
        sec_re = re.compile(self.config.section_pattern)
        candidates = list(sec_re.finditer(act_text))

        # Filter section candidates to maintain statutory monotonic progression
        # (rejecting footnote references like '1. 1st day of July...' or accidental numbered lists)
        last_numeric_id = 0
        accepted_sec_anchors: list[Milestone] = []

        for m in candidates:
            sec_num_str = m.group(1).strip()
            header_line = m.group(2).strip()

            # Check if numeric or alphanumeric
            num_match = re.match(r"^(\d+)([A-Za-z]*)$", sec_num_str)
            if not num_match:
                continue

            base_num = int(num_match.group(1))
            suffix = num_match.group(2).upper()

            # Statutory check:
            # - First section initializes last_numeric_id
            # - For pure numeric: base_num must advance by 1
            # - For alphanumeric (e.g. 107A): base_num must equal last_numeric_id
            if last_numeric_id == 0:
                last_numeric_id = base_num
            elif not suffix:
                if base_num != last_numeric_id + 1:
                    continue
                last_numeric_id = base_num
            else:
                if base_num != last_numeric_id:
                    continue

            accepted_sec_anchors.append(
                Milestone(
                    kind="section",
                    identifier=sec_num_str,
                    title=header_line,
                    start_pos=m.start(),
                    header_end_pos=m.end(),
                    raw_header=m.group(0).strip(),
                )
            )

        milestones.extend(accepted_sec_anchors)

        # 2. Detect Chapters (enforcing monotonic progression and handling configured injections)
        chap_re = re.compile(self.config.chapter_pattern, re.IGNORECASE)
        expected_chap_num = 1

        for m in chap_re.finditer(act_text):
            chap_id = m.group(1).upper()
            c_int = roman_to_int(chap_id) if not chap_id.isdigit() else int(chap_id)

            # Check if an injected milestone is configured before accepting this or higher chapter
            if self.config.injected_milestones:
                for inj in self.config.injected_milestones:
                    inj_id = inj.get("identifier", "").upper()
                    inj_int = roman_to_int(inj_id) if not inj_id.isdigit() else int(inj_id)
                    if inj_int == expected_chap_num and c_int > expected_chap_num:
                        target_sec = inj.get("before_section")
                        sec_anchor = next(
                            (s for s in accepted_sec_anchors if s.identifier == str(target_sec)), None
                        )
                        inj_pos = sec_anchor.start_pos - 1 if sec_anchor else m.start() - 1
                        milestones.append(
                            Milestone(
                                kind=inj.get("kind", "chapter"),
                                identifier=inj_id,
                                title=self.cleaner.clean_chapter_title(inj.get("title", "")),
                                start_pos=inj_pos,
                                header_end_pos=inj_pos,
                                raw_header=f"CHAPTER {inj_id}\n{inj.get('title', '')}",
                            )
                        )
                        expected_chap_num += 1

            # Reject non-sequential in-text mentions (e.g. "referred to in Chapter IX")
            if c_int != expected_chap_num:
                continue

            # Read following lines to capture chapter title (up to 3 non-empty lines)
            after_header = act_text[m.end() : m.end() + 350]
            raw_title_lines: list[str] = []
            title_end = m.end()

            for line in after_header.splitlines():
                s = line.strip()
                if not s:
                    if raw_title_lines:
                        # Empty line after title signifies end of title block
                        break
                    continue
                # Stop if we hit a subheading or a section line
                if s.startswith("Of ") or re.match(r"^\d+[.]", s) or s.startswith("CHAPTER "):
                    break
                raw_title_lines.append(s)
                title_end += len(line) + 1

            clean_title = self.cleaner.clean_chapter_title("\n".join(raw_title_lines))
            milestones.append(
                Milestone(
                    kind="chapter",
                    identifier=chap_id,
                    title=clean_title,
                    start_pos=m.start(),
                    header_end_pos=title_end,
                    raw_header=act_text[m.start() : title_end].strip(),
                )
            )
            expected_chap_num += 1

        # 3. Detect Subheadings
        sub_re = re.compile(self.config.subheading_pattern)
        for m in sub_re.finditer(act_text):
            sub_title = m.group(1).strip()
            # Verify it's a standalone line and reasonable length
            if len(sub_title) <= 120 and not sub_title.endswith((".", ";", ",")):
                milestones.append(
                    Milestone(
                        kind="subheading",
                        identifier="",
                        title=sub_title,
                        start_pos=m.start(),
                        header_end_pos=m.end(),
                        raw_header=m.group(0).strip(),
                    )
                )

        # Sort all milestones by start character position
        milestones.sort(key=lambda x: x.start_pos)

        # ----------------------------------------------------
        # Pass 2: Boundary Resolution
        # ----------------------------------------------------
        sections: list[SectionRecord] = []

        # Track active chapter and subheading as we walk milestones
        current_chapter_record: Optional[Milestone] = None
        current_subheading: Optional[str] = None

        total_milestones = len(milestones)

        for i, m in enumerate(milestones):
            if m.kind == "chapter":
                current_chapter_record = m
                current_subheading = None
                continue

            if m.kind == "subheading":
                current_subheading = m.title
                continue

            if m.kind == "section":
                sec_milestone = m

                # The body of this section terminates at the START of the immediate NEXT milestone
                next_m = milestones[i + 1] if i + 1 < total_milestones else None
                body_end_pos = next_m.start_pos if next_m else len(act_text)

                raw_section_text = act_text[sec_milestone.start_pos : body_end_pos].strip()
                raw_body_text = act_text[sec_milestone.header_end_pos : body_end_pos].strip()

                # Clean section heading and body
                cleaned = self.cleaner.clean_section(
                    section_number=sec_milestone.identifier,
                    raw_header_line=sec_milestone.title,
                    raw_body_text=raw_body_text,
                )

                # Determine chapter details
                if current_chapter_record:
                    chap_roman = current_chapter_record.identifier
                    chap_num = (
                        roman_to_int(chap_roman)
                        if not chap_roman.isdigit()
                        else int(chap_roman)
                    )
                    chap_title = current_chapter_record.title
                else:
                    chap_num = 1
                    chap_title = "PRELIMINARY"

                # Provenance
                page_start, page_end = doc.get_page_range(
                    sec_milestone.start_pos, body_end_pos
                )

                sec_record = SectionRecord(
                    act_code=self.config.act_code,
                    section_number=sec_milestone.identifier,
                    heading_en=cleaned.heading_en,
                    body_en=cleaned.body_en,
                    text_en=cleaned.text_en,
                    chapter_number=chap_num,
                    chapter_title=chap_title,
                    subheading=current_subheading,
                    page_start=page_start,
                    page_end=page_end,
                    raw_text=raw_section_text,
                )
                sections.append(sec_record)

        # ----------------------------------------------------
        # Compile Chapter Records
        # ----------------------------------------------------
        chapters: list[ChapterRecord] = []
        chapter_milestones = [m for m in milestones if m.kind == "chapter"]

        for chap_m in chapter_milestones:
            chap_roman = chap_m.identifier
            chap_num = (
                roman_to_int(chap_roman)
                if not chap_roman.isdigit()
                else int(chap_roman)
            )
            # Find all sections belonging to this chapter
            chap_sections = [s for s in sections if s.chapter_number == chap_num]

            if chap_sections:
                sec_start = chap_sections[0].section_number
                sec_end = chap_sections[-1].section_number
                p_start = chap_sections[0].page_start
                p_end = chap_sections[-1].page_end
                total_sec = len(chap_sections)
            else:
                sec_start = ""
                sec_end = ""
                p_start, p_end = doc.get_page_range(
                    chap_m.start_pos, chap_m.header_end_pos
                )
                total_sec = 0

            chapters.append(
                ChapterRecord(
                    act_code=self.config.act_code,
                    chapter_number=chap_num,
                    chapter_roman=chap_roman,
                    chapter_title=chap_m.title,
                    section_start=sec_start,
                    section_end=sec_end,
                    total_sections=total_sec,
                    page_start=p_start,
                    page_end=p_end,
                )
            )

        return sections, chapters, milestones
