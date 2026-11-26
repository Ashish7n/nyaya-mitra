"""
Legal text cleaner for statutory sections, chapters, and metadata separation.
"""

from dataclasses import dataclass
import re


@dataclass
class CleanedSection:
    """Cleaned statutory section representation."""

    section_number: str
    heading_en: str
    body_en: str
    text_en: str


class LegalTextCleaner:
    """
    Cleans and separates section headings and provision bodies while preserving
    subsections, clauses, provisos, explanations, exceptions, and punctuation.
    """

    # Delimiter regex matching statutory heading separators:
    # e.g., 'heading.—(1)' or 'heading. — (1)' or 'heading—body'
    # Uses typographic em-dash (\u2014, —), en-dash (\u2013, –) or double hyphen (--).
    # Explicitly excludes ASCII hyphen (-) to avoid splitting hyphenated compound words
    # such as 'life-convict', 'currency-notes', 'bank-notes', 'house-trespass'.
    HEADING_DELIMITER_RE = re.compile(
        r"([.]\s*[\u2014\u2013—–]\s*|[.]\s*--\s*|(?<=[a-zA-Z0-9\)])\s*[\u2014\u2013—–]\s*)"
    )

    def clean_section(
        self,
        section_number: str,
        raw_header_line: str,
        raw_body_text: str,
    ) -> CleanedSection:
        """
        Separates the section heading from the substantive provision body.

        Args:
            section_number: The statutory section identifier (e.g. '1', '107A').
            raw_header_line: The full line matched as the section heading.
            raw_body_text: The remaining text up to the next milestone.

        Returns:
            CleanedSection containing heading_en, body_en, and full text_en.
        """
        header_line = raw_header_line.strip()
        body_text = raw_body_text.strip()

        # Check if the header line itself contains the delimiter separating heading and body
        split_match = self.HEADING_DELIMITER_RE.search(header_line)

        if split_match:
            heading = header_line[: split_match.start()].strip()
            inline_body = header_line[split_match.end() :].strip()
            # Clean leading dash or whitespace from inline body
            inline_body = re.sub(r"^[\s\u2014\u2013—–-]+", "", inline_body).strip()

            if inline_body and body_text:
                full_body = f"{inline_body}\n{body_text}"
            elif inline_body:
                full_body = inline_body
            else:
                full_body = body_text
        else:
            # Check if heading spans across line 1 and line 2
            combined = f"{header_line}\n{body_text}"
            split_match_combined = self.HEADING_DELIMITER_RE.search(combined)

            if split_match_combined and split_match_combined.start() < 250:
                heading = combined[: split_match_combined.start()].replace("\n", " ").strip()
                full_body = combined[split_match_combined.end() :].strip()
                full_body = re.sub(r"^[\s\u2014\u2013—–-]+", "", full_body).strip()
            else:
                heading = header_line
                full_body = body_text

        # Clean heading: rejoin hyphenated line-wraps, normalize whitespace, strip trailing dots/dashes
        clean_heading = re.sub(r"([a-zA-Z])-[\s\n]+([a-zA-Z])", r"\1-\2", heading)
        clean_heading = re.sub(r"\s+", " ", clean_heading).strip().rstrip(" .—–-")

        # Clean body: strip leading/trailing whitespace, preserve internal legal punctuation and formatting
        clean_body = full_body.strip()

        # Reconstruct standard canonical full text:
        # '{section_number}. {heading}.—{body}'
        if clean_body:
            full_text = f"{section_number}. {clean_heading}.—{clean_body}"
        else:
            full_text = f"{section_number}. {clean_heading}."

        return CleanedSection(
            section_number=section_number,
            heading_en=clean_heading,
            body_en=clean_body,
            text_en=full_text,
        )

    def clean_chapter_title(self, raw_title: str) -> str:
        """Cleans and standardizes chapter title lines into a single coherent uppercase title."""
        lines = [line.strip() for line in raw_title.splitlines() if line.strip()]
        # Filter out any non-title lines (e.g. subheadings or section numbers)
        title_parts: list[str] = []
        for line in lines:
            if line.startswith("Of ") or re.match(r"^\d+[.]", line):
                break
            title_parts.append(line)

        combined = " ".join(title_parts)
        # Normalize whitespace
        return re.sub(r"\s+", " ", combined).strip()

