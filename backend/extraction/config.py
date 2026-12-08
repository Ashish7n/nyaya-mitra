"""
Configuration profiles for Indian statutory legislation PDF extraction.
Universal architecture supporting BNS, BNSS, BSA, and future statutory enactments.
"""

from dataclasses import dataclass, field
from pathlib import Path


# Paths relative to backend root
BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data" 
LAWS_DIR = DATA_DIR / "laws"
AUDITS_DIR = DATA_DIR / "audits"


@dataclass
class ActExtractionConfig:
    """Configuration profile for a specific statutory act PDF."""

    act_code: str
    official_title: str
    short_name: str
    enactment_year: int
    pdf_path: Path
    section_one_phrase: str
    expected_sections_count: int
    expected_chapters_count: int

    # Regular expressions for structural detection
    section_pattern: str = (
        r"(?m)^[ \t]*([0-9]+[A-Za-z]*)[.](?:[ \t]*[\u2014\u2013—–-][ \t]*|[ \t]+)([^\n]+)"
    )
    chapter_pattern: str = r"(?m)^[ \t]*CHAPTER\s+([IVXLCDM]+|[0-9]+)\b"
    subheading_pattern: str = r"(?m)^[ \t]*(Of\s+[A-Za-z ,-]+)\s*$"

    # Document terminating markers (e.g. Schedules, Statements of Objects and Reasons)
    document_ending_markers: list[str] = field(
        default_factory=lambda: [
            "STATEMENT OF OBJECTS AND REASONS",
            "THE FIRST SCHEDULE",
            "THE SECOND SCHEDULE",
            "THE SCHEDULE",
        ]
    )

    # Validation thresholds
    min_section_length: int = 20
    max_section_length: int = 30000

    # Portal watermark filtering and milestone adjustments
    watermark_patterns: list[str] = field(default_factory=list)
    injected_milestones: list[dict] = field(default_factory=list)
    page_number_y_threshold: float = 720.0

    @property
    def law_dir(self) -> Path:
        """Directory path for this specific statute."""
        return LAWS_DIR / self.act_code

    @property
    def sections_path(self) -> Path:
        """Canonical sections JSON path."""
        return self.law_dir / "sections.json"

    @property
    def chapters_path(self) -> Path:
        """Canonical chapters JSON path."""
        return self.law_dir / "chapters.json"

    @property
    def legacy_translations_path(self) -> Path:
        """Legacy translated dataset path (preserving original translations)."""
        return self.law_dir / "sections_legacy_translations.json"

    @property
    def audit_path(self) -> Path:
        """Extraction audit report path."""
        return AUDITS_DIR / f"{self.act_code}_extraction_audit.json"


# Canonical configuration for Bharatiya Nyaya Sanhita, 2023 (BNS)
BNS_CONFIG = ActExtractionConfig(
    act_code="bns",
    official_title="THE BHARATIYA NYAYA SANHITA, 2023",
    short_name="BNS",
    enactment_year=2023,
    pdf_path=LAWS_DIR / "bns" / "source.pdf",
    section_one_phrase="Short title, commencement and application",
    expected_sections_count=358,
    expected_chapters_count=20,
    document_ending_markers=[
        "STATEMENT OF OBJECTS AND REASONS",
        "THE FIRST SCHEDULE",
        "THE SCHEDULE",
    ],
)

# Configuration profile for Bharatiya Nagarik Suraksha Sanhita, 2023 (BNSS)
BNSS_CONFIG = ActExtractionConfig(
    act_code="bnss",
    official_title="THE BHARATIYA NAGARIK SURAKSHA SANHITA, 2023",
    short_name="BNSS",
    enactment_year=2023,
    pdf_path=LAWS_DIR / "bnss" / "source.pdf",
    section_one_phrase="Short title, extent and commencement",
    expected_sections_count=531,
    expected_chapters_count=39,
    watermark_patterns=["IndiaCode"],
    injected_milestones=[
        {
            "kind": "chapter",
            "identifier": "V",
            "title": "ARREST OF PERSONS",
            "before_section": "35",
        }
    ],
    document_ending_markers=[
        "THE FIRST SCHEDULE",
        "THE SECOND SCHEDULE",
        "STATEMENT OF OBJECTS AND REASONS",
    ],
)

# Canonical configuration for Bharatiya Sakshya Adhiniyam, 2023 (BSA)
BSA_CONFIG = ActExtractionConfig(
    act_code="bsa",
    official_title="THE BHARATIYA SAKSHYA ADHINIYAM, 2023",
    short_name="BSA",
    enactment_year=2023,
    pdf_path=LAWS_DIR / "bsa" / "source.pdf",
    section_one_phrase="Short title, application and commencement",
    expected_sections_count=170,
    expected_chapters_count=12,
    document_ending_markers=[
        "THE SCHEDULE",
        "STATEMENT OF OBJECTS AND REASONS",
    ],
)
