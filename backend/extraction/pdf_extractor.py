"""
Page-aware PDF text extractor with provenance tracking and footer cleaning.
"""

from dataclasses import dataclass, field
from pathlib import Path
import re
import pymupdf

from backend.extraction.config import ActExtractionConfig


@dataclass
class PageData:
    """Represents a single physical page extracted from the PDF."""

    page_number: int  # 1-based physical page number
    text: str  # Cleaned page text (running footers/page numbers removed)
    raw_text: str  # Original unmodified page text
    footer_artifacts: list[str] = field(default_factory=list)
    footnote_artifacts: list[str] = field(default_factory=list)


@dataclass
class ExtractedDocument:
    """Complete extracted document with page provenance mapping."""

    config: ActExtractionConfig
    pages: list[PageData]
    start_page: int
    total_pages: int
    act_text: str
    page_offsets: list[tuple[int, int, int]]  # (start_char, end_char, page_number)

    def get_page_range(self, start_pos: int, end_pos: int) -> tuple[int, int]:
        """Find the start and end page numbers for a given character range in act_text."""
        if not self.page_offsets:
            return (self.start_page, self.start_page)

        page_start = None
        page_end = None

        for char_start, char_end, page_num in self.page_offsets:
            if page_start is None and char_end > start_pos:
                page_start = page_num
            if char_start < end_pos:
                page_end = page_num

        if page_start is None:
            page_start = self.page_offsets[0][2]
        if page_end is None:
            page_end = self.page_offsets[-1][2]

        return (page_start, page_end)


class PdfDocumentExtractor:
    """Extracts text page by page from a legal PDF while tracking provenance."""

    def __init__(self, config: ActExtractionConfig):
        self.config = config

    def extract(self) -> ExtractedDocument:
        """Extract pages from the configured PDF path and prepare the act body text."""
        pdf_path = Path(self.config.pdf_path)
        if not pdf_path.exists():
            raise FileNotFoundError(
                f"Statutory PDF not found at {pdf_path}. "
                f"Please ensure the PDF file is present before extraction."
            )

        pages: list[PageData] = []

        with pymupdf.open(pdf_path) as doc:
            total_pages = len(doc)
            for page_index in range(total_pages):
                page_number = page_index + 1
                page = doc[page_index]

                # Extract blocks sorted naturally top-to-bottom, left-to-right
                blocks = sorted(
                    page.get_text("blocks"),
                    key=lambda b: (b[1], b[0]),
                )

                # Identify horizontal footnote separator lines if present near bottom of page
                drawings = page.get_drawings()
                footnote_line_y = None
                for d in drawings:
                    r = d["rect"]
                    # Footnote separator lines are thin horizontal lines near bottom
                    if r.y0 >= 650 and r.width >= 50 and r.height <= 2:
                        footnote_line_y = r.y0
                        break

                cleaned_blocks: list[str] = []
                raw_blocks: list[str] = []
                footers: list[str] = []
                footnotes: list[str] = []

                for block in blocks:
                    block_text = block[4]
                    raw_blocks.append(block_text)

                    y0 = block[1]
                    stripped = block_text.strip()

                    # Portal watermark filtering (e.g. IndiaCode diagonal stamp)
                    if any(stripped == wm or re.match(rf"^{re.escape(wm)}$", stripped, re.IGNORECASE) for wm in self.config.watermark_patterns):
                        continue

                    # Footers: blocks near bottom of page with pure digit page numbers or matching current page number
                    if y0 >= self.config.page_number_y_threshold and (stripped.isdigit() or stripped == str(page_number)):
                        footers.append(stripped)
                        continue

                    # Footnotes: blocks at or below footnote separator line, or matching
                    # statutory notification/commencement footnote citations near bottom of page
                    is_footnote = False
                    if footnote_line_y is not None and y0 >= (footnote_line_y - 15):
                        if re.match(r"^\s*\d+\.\s+", stripped) and re.search(
                            r"notification|Gazette of India|Extraordinary|sec\.|S\.O\.", stripped, re.I
                        ):
                            is_footnote = True
                    elif y0 >= 720 and re.match(r"^\s*\d+\.\s+", stripped) and re.search(
                        r"vide notification|Gazette of India, Extraordinary", stripped, re.I
                    ):
                        is_footnote = True

                    if is_footnote:
                        footnotes.append(stripped)
                        continue

                    cleaned_blocks.append(block_text)

                cleaned_text = "\n".join(cleaned_blocks)
                raw_text = "\n".join(raw_blocks)

                pages.append(
                    PageData(
                        page_number=page_number,
                        text=cleaned_text,
                        raw_text=raw_text,
                        footer_artifacts=footers,
                        footnote_artifacts=footnotes,
                    )
                )

        # Locate the start of the substantive Act body (bypassing ARRANGEMENT OF SECTIONS)
        start_page_idx = self._find_act_start_page(pages)
        start_page = start_page_idx + 1

        # Concatenate pages from start_page to end, building page_offsets
        act_text_parts: list[str] = []
        page_offsets: list[tuple[int, int, int]] = []
        current_offset = 0

        for p_idx in range(start_page_idx, len(pages)):
            p = pages[p_idx]
            p_text = p.text

            # For the start page, trim any preamble before the enacting formula or Section 1
            if p_idx == start_page_idx:
                p_text = self._trim_start_page(p_text)

            p_len = len(p_text)
            page_offsets.append(
                (current_offset, current_offset + p_len, p.page_number)
            )
            act_text_parts.append(p_text)
            current_offset += p_len + 1  # accounts for newline separator

        full_act_text = "\n".join(act_text_parts)

        # Truncate at document ending markers (e.g. STATEMENT OF OBJECTS AND REASONS, SCHEDULES)
        full_act_text = self._truncate_at_ending_markers(full_act_text)

        return ExtractedDocument(
            config=self.config,
            pages=pages,
            start_page=start_page,
            total_pages=total_pages,
            act_text=full_act_text,
            page_offsets=page_offsets,
        )

    def _find_act_start_page(self, pages: list[PageData]) -> int:
        """Find the 0-based page index where the substantive Act begins."""
        enacting_formula = re.compile(
            r"BE it enacted by Parliament", re.IGNORECASE
        )
        sec_one_re = re.compile(
            rf"(?m)^[ \t]*1[.]\s+{re.escape(self.config.section_one_phrase)}",
            re.IGNORECASE,
        )

        # Start search after page 1 (since Table of Contents usually spans early pages)
        for idx in range(len(pages)):
            text = pages[idx].text
            if enacting_formula.search(text) or (
                sec_one_re.search(text)
                and "shall come into force" in text.lower()
            ):
                return idx

        # Fallback to page 1 if not detected
        return 0

    def _trim_start_page(self, text: str) -> str:
        """Trim preamble lines on the first substantive page so act starts at enacting formula or Chapter I."""
        match = re.search(r"(?m)^[ \t]*CHAPTER\s+I\b", text, re.IGNORECASE)
        if match:
            # We want to preserve the text starting from enacting formula or Chapter I
            enacting_match = re.search(
                r"(?m)^[ \t]*BE it enacted by Parliament.*", text, re.IGNORECASE
            )
            if enacting_match:
                return text[enacting_match.start():]
            return text[match.start():]
        return text

    def _truncate_at_ending_markers(self, text: str) -> str:
        """Truncate act text before non-statutory ending markers like Statement of Objects and Reasons."""
        for marker in self.config.document_ending_markers:
            pattern = re.compile(rf"(?m)^[ \t]*{re.escape(marker)}", re.IGNORECASE)
            match = pattern.search(text)
            if match:
                return text[:match.start()].rstrip()
        return text

