"""
LexIndia-AI Legal PDF Extraction Engine.

Modular, chapter-aware extraction system for Indian statutory legislation PDFs.
"""

from backend.extraction.config import (
    ActExtractionConfig,
    BNS_CONFIG,
    BNSS_CONFIG,
)
from backend.extraction.pdf_extractor import (
    PdfDocumentExtractor,
    ExtractedDocument,
    PageData,
)
from backend.extraction.parser import (
    TwoPassParser,
    Milestone,
    SectionRecord,
    ChapterRecord,
)
from backend.extraction.cleaner import LegalTextCleaner
from backend.extraction.validator import (
    ExtractionValidator,
    ValidationReport,
    ChapterTransitionAudit,
)
from backend.extraction.runner import ExtractionRunner

__all__ = [
    "ActExtractionConfig",
    "BNS_CONFIG",
    "BNSS_CONFIG",
    "PdfDocumentExtractor",
    "ExtractedDocument",
    "PageData",
    "TwoPassParser",
    "Milestone",
    "SectionRecord",
    "ChapterRecord",
    "LegalTextCleaner",
    "ExtractionValidator",
    "ValidationReport",
    "ChapterTransitionAudit",
    "ExtractionRunner",
]

