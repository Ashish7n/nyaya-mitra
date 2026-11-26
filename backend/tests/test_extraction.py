"""
Automated tests for the universal chapter-aware legal PDF extraction engine.
Universal architecture supporting BNS, BNSS, BSA, and future statutory enactments.
"""

from pathlib import Path
import json
import pytest

from backend.extraction.config import (
    ActExtractionConfig,
    BNS_CONFIG,
    BNSS_CONFIG,
    BSA_CONFIG,
    DATA_DIR,
    LAWS_DIR,
    AUDITS_DIR,
)
from backend.extraction.parser import (
    roman_to_int,
    TwoPassParser,
    SectionRecord,
    ChapterRecord,
)
from backend.extraction.cleaner import LegalTextCleaner
from backend.extraction.pdf_extractor import (
    PageData,
    ExtractedDocument,
)
from backend.extraction.validator import ExtractionValidator


def test_act_extraction_config():
    """Verify BNS, BNSS, and BSA configuration properties and canonical paths."""
    assert BNS_CONFIG.act_code == "bns"
    assert BNS_CONFIG.expected_sections_count == 358
    assert BNS_CONFIG.expected_chapters_count == 20
    assert BNS_CONFIG.pdf_path.name == "source.pdf"
    assert BNS_CONFIG.sections_path.name == "sections.json"
    assert BNS_CONFIG.chapters_path.name == "chapters.json"
    assert BNS_CONFIG.legacy_translations_path.name == "sections_legacy_translations.json"
    assert BNS_CONFIG.audit_path.name == "bns_extraction_audit.json"

    assert BNSS_CONFIG.act_code == "bnss"
    assert BNSS_CONFIG.expected_sections_count == 531
    assert BNSS_CONFIG.expected_chapters_count == 39
    assert BNSS_CONFIG.pdf_path.name == "source.pdf"

    assert BSA_CONFIG.act_code == "bsa"
    assert BSA_CONFIG.expected_sections_count == 170
    assert BSA_CONFIG.expected_chapters_count == 12
    assert BSA_CONFIG.pdf_path.name == "source.pdf"


def test_roman_to_int():
    """Verify Roman numeral conversions up to higher numbers."""
    assert roman_to_int("I") == 1
    assert roman_to_int("IV") == 4
    assert roman_to_int("IX") == 9
    assert roman_to_int("X") == 10
    assert roman_to_int("XIV") == 14
    assert roman_to_int("XX") == 20
    assert roman_to_int("XXXIX") == 39
    assert roman_to_int("x") == 10


def test_clean_chapter_title_single_and_multi_line():
    """Verify single and multi-line chapter titles are cleanly combined."""
    cleaner = LegalTextCleaner()

    # Single-line title
    title1 = cleaner.clean_chapter_title("PRELIMINARY\n")
    assert title1 == "PRELIMINARY"

    # Multi-line title
    multi_raw = "OF OFFENCES RELATING TO COIN,\nCURRENCY-NOTES, BANK-NOTES,\nAND GOVERNMENT STAMPS\n"
    title2 = cleaner.clean_chapter_title(multi_raw)
    assert title2 == "OF OFFENCES RELATING TO COIN, CURRENCY-NOTES, BANK-NOTES, AND GOVERNMENT STAMPS"

    # Multi-line title followed by a subheading
    mixed_raw = "OF OFFENCES AGAINST PROPERTY\nOf theft\n"
    title3 = cleaner.clean_chapter_title(mixed_raw)
    assert title3 == "OF OFFENCES AGAINST PROPERTY"


def test_clean_section_heading_and_body_separation():
    """Verify separation of section heading and body with em-dash and punctuation."""
    cleaner = LegalTextCleaner()

    cleaned = cleaner.clean_section(
        section_number="1",
        raw_header_line="Short title, commencement and application.—(1) This Act may be called...",
        raw_body_text="(2) It shall come into force...",
    )
    assert cleaned.heading_en == "Short title, commencement and application"
    assert cleaned.body_en.startswith("(1) This Act may be called...")
    assert "(2) It shall come into force..." in cleaned.body_en
    assert cleaned.text_en.startswith("1. Short title, commencement and application.—")


def test_clean_section_heading_preserves_hyphenated_words():
    """Verify that compound words with hyphens (e.g. life-convict, currency-notes) are preserved."""
    cleaner = LegalTextCleaner()

    # Section 104 case
    cleaned104 = cleaner.clean_section(
        section_number="104",
        raw_header_line="Punishment for murder by life-convict.—Whoever, being under sentence...",
        raw_body_text="of imprisonment for life...",
    )
    assert cleaned104.heading_en == "Punishment for murder by life-convict"
    assert cleaned104.body_en.startswith("Whoever, being under sentence")

    # Section 178 case
    cleaned178 = cleaner.clean_section(
        section_number="178",
        raw_header_line="Counterfeiting coin, Government stamps, currency-notes or bank-notes.—Whoever...",
        raw_body_text="counterfeits, or knowingly...",
    )
    assert cleaned178.heading_en == "Counterfeiting coin, Government stamps, currency-notes or bank-notes"
    assert cleaned178.body_en.startswith("Whoever")

    # Section 217 case (no period before em-dash)
    cleaned217 = cleaner.clean_section(
        section_number="217",
        raw_header_line="False information, with intent to cause public servant to use his lawful power to injury of",
        raw_body_text="another person—Whoever gives to any public servant...",
    )
    assert cleaned217.heading_en == "False information, with intent to cause public servant to use his lawful power to injury of another person"
    assert cleaned217.body_en.startswith("Whoever gives to any public servant")


def test_subsections_clauses_provisos_preserved():
    """Verify that subsections, clauses, provisos, explanations, and punctuation are preserved."""
    cleaner = LegalTextCleaner()

    provision_body = (
        "(1) Whoever commits an offence...\n"
        "(a) any person in India;\n"
        "(b) any citizen beyond India.\n"
        "Provided that nothing herein shall apply to public servants.\n"
        "Explanation.—For the purposes of this section, an act includes omission."
    )

    cleaned = cleaner.clean_section(
        section_number="42",
        raw_header_line="Test Provision.—",
        raw_body_text=provision_body,
    )

    assert "(1) Whoever" in cleaned.body_en
    assert "(a) any person in India;" in cleaned.body_en
    assert "(b) any citizen beyond India." in cleaned.body_en
    assert "Provided that nothing herein shall apply to public servants." in cleaned.body_en
    assert "Explanation.—For the purposes of this section, an act includes omission." in cleaned.body_en


def test_alphanumeric_section_detection():
    """Verify detection of alphanumeric sections like 107A."""
    synthetic_text = (
        "CHAPTER I\n"
        "GENERAL\n"
        "107. Section heading 107.—(1) Text of 107.\n"
        "107A. Section heading 107A.—(1) Text of 107A.\n"
        "108. Section heading 108.—(1) Text of 108.\n"
    )

    config = ActExtractionConfig(
        act_code="test",
        official_title="TEST ACT",
        short_name="TEST",
        enactment_year=2024,
        pdf_path=Path("nonexistent.pdf"),
        section_one_phrase="Short title",
        expected_sections_count=3,
        expected_chapters_count=1,
    )

    doc = ExtractedDocument(
        config=config,
        pages=[PageData(page_number=1, text=synthetic_text, raw_text=synthetic_text)],
        start_page=1,
        total_pages=1,
        act_text=synthetic_text,
        page_offsets=[(0, len(synthetic_text), 1)],
    )

    parser = TwoPassParser(config)
    sections, chapters, milestones = parser.parse(doc)

    sec_nums = [s.section_number for s in sections]
    assert sec_nums == ["107", "107A", "108"]


def test_two_pass_boundary_isolation_prevents_chapter_leakage():
    """
    Verify that two-pass boundary resolution terminates a section BEFORE
    the subsequent chapter milestone, eliminating chapter heading leakage.
    """
    synthetic_text = (
        "CHAPTER I\n"
        "PRELIMINARY\n"
        "1. First Section.—(1) Body of section 1.\n"
        "2. Final Section of Chapter One.—(1) Last line of section 2 body.\n"
        "CHAPTER II\n"
        "OF PUNISHMENTS\n"
        "3. Section of Chapter Two.—(1) Body of section 3.\n"
    )

    config = ActExtractionConfig(
        act_code="test",
        official_title="TEST ACT",
        short_name="TEST",
        enactment_year=2024,
        pdf_path=Path("nonexistent.pdf"),
        section_one_phrase="First Section",
        expected_sections_count=3,
        expected_chapters_count=2,
    )

    doc = ExtractedDocument(
        config=config,
        pages=[PageData(page_number=1, text=synthetic_text, raw_text=synthetic_text)],
        start_page=1,
        total_pages=1,
        act_text=synthetic_text,
        page_offsets=[(0, len(synthetic_text), 1)],
    )

    parser = TwoPassParser(config)
    sections, chapters, milestones = parser.parse(doc)

    assert len(sections) == 3
    assert len(chapters) == 2

    # Section 2 must belong to Chapter 1
    sec2 = sections[1]
    assert sec2.section_number == "2"
    assert sec2.chapter_number == 1
    assert sec2.chapter_title == "PRELIMINARY"
    # Section 2 body must NOT leak CHAPTER II or OF PUNISHMENTS
    assert "CHAPTER II" not in sec2.body_en
    assert "OF PUNISHMENTS" not in sec2.body_en
    assert sec2.body_en == "(1) Last line of section 2 body."

    # Section 3 must belong to Chapter 2
    sec3 = sections[2]
    assert sec3.section_number == "3"
    assert sec3.chapter_number == 2
    assert sec3.chapter_title == "OF PUNISHMENTS"


def test_page_provenance_mapping():
    """Verify page number lookup across page boundaries."""
    config = ActExtractionConfig(
        act_code="test",
        official_title="TEST ACT",
        short_name="TEST",
        enactment_year=2024,
        pdf_path=Path("nonexistent.pdf"),
        section_one_phrase="First",
        expected_sections_count=1,
        expected_chapters_count=1,
    )

    offsets = [
        (0, 100, 16),
        (101, 200, 17),
        (201, 300, 18),
    ]

    doc = ExtractedDocument(
        config=config,
        pages=[],
        start_page=16,
        total_pages=18,
        act_text="x" * 300,
        page_offsets=offsets,
    )

    assert doc.get_page_range(10, 50) == (16, 16)
    assert doc.get_page_range(50, 150) == (16, 17)
    assert doc.get_page_range(150, 250) == (17, 18)


def test_validation_engine_catches_leakage_and_duplicates():
    """Verify that ExtractionValidator detects simulated chapter leakage and duplicate sections."""
    config = ActExtractionConfig(
        act_code="test",
        official_title="TEST ACT",
        short_name="TEST",
        enactment_year=2024,
        pdf_path=Path("nonexistent.pdf"),
        section_one_phrase="First",
        expected_sections_count=2,
        expected_chapters_count=1,
    )

    leaked_section = SectionRecord(
        act_code="test",
        section_number="1",
        heading_en="Heading 1",
        body_en="Some text\nCHAPTER II\nOF SOMETHING",
        text_en="1. Heading 1.—Some text\nCHAPTER II",
        chapter_number=1,
        chapter_title="TEST",
        subheading=None,
        page_start=1,
        page_end=1,
        raw_text="...",
    )

    dup_section = SectionRecord(
        act_code="test",
        section_number="1",  # duplicate ID
        heading_en="Heading 2",
        body_en="Normal body",
        text_en="1. Heading 2.—Normal body",
        chapter_number=1,
        chapter_title="TEST",
        subheading=None,
        page_start=1,
        page_end=1,
        raw_text="...",
    )

    chapter = ChapterRecord(
        act_code="test",
        chapter_number=1,
        chapter_roman="I",
        chapter_title="TEST",
        section_start="1",
        section_end="1",
        total_sections=2,
        page_start=1,
        page_end=1,
    )

    doc = ExtractedDocument(
        config=config,
        pages=[],
        start_page=1,
        total_pages=1,
        act_text="",
        page_offsets=[],
    )

    validator = ExtractionValidator(config)
    report = validator.validate([leaked_section, dup_section], [chapter], doc)

    assert not report.is_valid
    assert any("Duplicate section" in fail for fail in report.failed_checks)
    assert any("Structural chapter headings leaked" in fail for fail in report.failed_checks)


def test_bns_canonical_dataset_verification():
    """
    Comprehensive verification on the canonical BNS dataset files:
    - backend/data/laws/bns/sections.json
    - backend/data/laws/bns/chapters.json
    - backend/data/laws/bns/sections_legacy_translations.json
    - backend/data/laws/bns/source.pdf
    - backend/data/audits/bns_extraction_audit.json
    """
    assert BNS_CONFIG.sections_path.exists(), f"Canonical sections missing at {BNS_CONFIG.sections_path}"
    assert BNS_CONFIG.chapters_path.exists(), f"Canonical chapters missing at {BNS_CONFIG.chapters_path}"
    assert BNS_CONFIG.legacy_translations_path.exists(), f"Legacy translations missing at {BNS_CONFIG.legacy_translations_path}"
    assert BNS_CONFIG.pdf_path.exists(), f"Canonical source PDF missing at {BNS_CONFIG.pdf_path}"
    assert BNS_CONFIG.audit_path.exists(), f"Canonical audit report missing at {BNS_CONFIG.audit_path}"

    sections = json.loads(BNS_CONFIG.sections_path.read_text(encoding="utf-8"))
    chapters = json.loads(BNS_CONFIG.chapters_path.read_text(encoding="utf-8"))
    legacy_translations = json.loads(BNS_CONFIG.legacy_translations_path.read_text(encoding="utf-8"))
    audit = json.loads(BNS_CONFIG.audit_path.read_text(encoding="utf-8"))

    # Baseline counts
    assert len(sections) == 358, f"Expected 358 sections, got {len(sections)}"
    assert len(chapters) == 20, f"Expected 20 chapters, got {len(chapters)}"
    assert len(legacy_translations) == 358, f"Expected 358 legacy translations, got {len(legacy_translations)}"
    assert audit["is_valid"] is True, "Audit report must be valid"

    sec_map = {s["section_number"]: s for s in sections}

    # 1. Defect A: Footnote Contamination resolved
    s2 = sec_map["2"]
    assert "1st day of July" not in s2["body_en"], "Section 2 body must not contain page 16 footnote"
    assert "notification No." not in s2["body_en"], "Section 2 body must not contain notification text"

    # 2. Defect C: Hyphenated compound words preserved in headings
    s104 = sec_map["104"]
    assert s104["heading_en"] == "Punishment for murder by life-convict", (
        f"Expected 'Punishment for murder by life-convict', got {repr(s104['heading_en'])}"
    )
    assert s104["body_en"].startswith("Whoever, being under sentence of imprisonment for")

    s178 = sec_map["178"]
    assert s178["heading_en"] == "Counterfeiting coin, Government stamps, currency-notes or bank-notes", (
        f"Unexpected heading for Sec 178: {repr(s178['heading_en'])}"
    )

    s329 = sec_map["329"]
    assert s329["heading_en"] == "Criminal trespass and house-trespass", (
        f"Unexpected heading for Sec 329: {repr(s329['heading_en'])}"
    )

    # 3. Defect C: Multi-line headings resolved
    s217 = sec_map["217"]
    assert s217["heading_en"] == (
        "False information, with intent to cause public servant to use his lawful power to injury of another person"
    ), f"Unexpected heading for Sec 217: {repr(s217['heading_en'])}"

    s255 = sec_map["255"]
    assert s255["heading_en"] == (
        "Public servant disobeying direction of law with intent to save person from punishment or property from forfeiture"
    ), f"Unexpected heading for Sec 255: {repr(s255['heading_en'])}"

    # 4. Defect B: Page number check across all sections
    for s in sections:
        for line in s["body_en"].splitlines():
            stripped = line.strip()
            assert not (stripped.isdigit() and 16 <= int(stripped) <= 112), (
                f"Page number {stripped} found in Section {s['section_number']}"
            )

    # 5. Defect D: Structural components preserved
    s1 = sec_map["1"]
    assert "(1) This Act may be called" in s1["body_en"]
    assert "(2) It shall come into force" in s1["body_en"]
    assert "(3) Every person shall be liable" in s1["body_en"]

    s3 = sec_map["3"]
    assert "Illustration." in s3["body_en"] or "Illustrations." in s3["body_en"]

    # 6. Chapter boundaries clean
    transitions = audit["chapter_transitions"]
    assert len(transitions) == 19
    for t in transitions:
        assert t["clean_boundary"] is True, f"Boundary transition failed: {t}"

    # 7. Section 358 terminates cleanly
    s358 = sec_map["358"]
    assert "STATEMENT OF OBJECTS" not in s358["body_en"]
    assert "AMIT SHAH" not in s358["body_en"]
    assert "General Clauses Act" in s358["body_en"]

    # 8. Telugu translations preserved in legacy translations dataset
    for item in legacy_translations:
        assert item.get("translation_status") == "translated"
        assert item.get("heading_te")
        assert item.get("text_te")

    # 9. All canonical section records have valid act_code and provenance
    for s in sections:
        assert s["act_code"] == "bns"
        assert s["heading_en"]
        assert s["body_en"]
        assert s["text_en"]
        assert 1 <= s["chapter_number"] <= 20
        assert s["page_start"] >= 16
        assert s["page_end"] >= s["page_start"]


def test_bnss_canonical_extraction():
    """Verify canonical BNSS dataset files and 10-point audit integrity."""
    bnss_sections_path = BNSS_CONFIG.sections_path
    bnss_chapters_path = BNSS_CONFIG.chapters_path
    bnss_audit_path = BNSS_CONFIG.audit_path

    assert bnss_sections_path.exists(), f"BNSS sections not found at {bnss_sections_path}"
    assert bnss_chapters_path.exists(), f"BNSS chapters not found at {bnss_chapters_path}"
    assert bnss_audit_path.exists(), f"BNSS audit not found at {bnss_audit_path}"

    with open(bnss_sections_path, "r", encoding="utf-8") as f:
        sections = json.load(f)
    with open(bnss_chapters_path, "r", encoding="utf-8") as f:
        chapters = json.load(f)
    with open(bnss_audit_path, "r", encoding="utf-8") as f:
        audit = json.load(f)

    # 1. Total counts
    assert len(sections) == 531
    assert len(chapters) == 39
    assert audit["is_valid"] is True
    assert audit["total_sections"] == 531
    assert audit["total_chapters"] == 39

    # 2. Section mapping and ordering
    sec_map = {s["section_number"]: s for s in sections}
    assert len(sec_map) == 531
    for num in range(1, 532):
        assert str(num) in sec_map

    # 3. Section 1 verification
    s1 = sec_map["1"]
    assert s1["heading_en"] == "Short title, extent and commencement"
    assert s1["chapter_number"] == 1
    assert "Bharatiya Nagarik" in s1["body_en"]

    # 4. Chapter 5 & Section 35 verification
    s35 = sec_map["35"]
    assert s35["heading_en"] == "When police may arrest without warrant"
    assert s35["chapter_number"] == 5
    assert s35["chapter_title"] == "ARREST OF PERSONS"

    # 5. Section 531 & Schedule termination verification
    s531 = sec_map["531"]
    assert s531["heading_en"] == "Repeal and savings"
    assert s531["chapter_number"] == 39
    assert "THE FIRST SCHEDULE" not in s531["body_en"]
    assert "STATEMENT OF OBJECTS" not in s531["body_en"]

    # 6. Chapter transitions
    transitions = audit["chapter_transitions"]
    assert len(transitions) == 38
    for t in transitions:
        assert t["clean_boundary"] is True, f"Boundary transition failed: {t}"

    # 7. Chapter structure
    for c in chapters:
        assert c["act_code"] == "bnss"
        assert 1 <= c["chapter_number"] <= 39
        assert c["chapter_title"]
        assert c["total_sections"] > 0
        assert int(c["section_start"]) <= int(c["section_end"])


def test_bsa_canonical_extraction():
    """Validates the canonical BSA 2023 dataset artifacts and audit report."""
    bsa_sections_path = LAWS_DIR / "bsa" / "sections.json"
    bsa_chapters_path = LAWS_DIR / "bsa" / "chapters.json"
    bsa_audit_path = AUDITS_DIR / "bsa_extraction_audit.json"

    assert bsa_sections_path.exists(), f"BSA sections not found at {bsa_sections_path}"
    assert bsa_chapters_path.exists(), f"BSA chapters not found at {bsa_chapters_path}"
    assert bsa_audit_path.exists(), f"BSA audit not found at {bsa_audit_path}"

    with open(bsa_sections_path, "r", encoding="utf-8") as f:
        sections = json.load(f)
    with open(bsa_chapters_path, "r", encoding="utf-8") as f:
        chapters = json.load(f)
    with open(bsa_audit_path, "r", encoding="utf-8") as f:
        audit = json.load(f)

    # 1. Total counts
    assert len(sections) == 170
    assert len(chapters) == 12
    assert audit["is_valid"] is True
    assert audit["total_sections"] == 170
    assert audit["total_chapters"] == 12

    # 2. Section mapping and ordering
    sec_map = {s["section_number"]: s for s in sections}
    assert len(sec_map) == 170
    for num in range(1, 171):
        assert str(num) in sec_map

    # 3. Section 1 verification
    s1 = sec_map["1"]
    assert s1["heading_en"] == "Short title, application and commencement"
    assert s1["chapter_number"] == 1
    assert "Bharatiya Sakshya" in s1["body_en"]

    # 4. Section 63 (Electronic records) verification
    s63 = sec_map["63"]
    assert s63["heading_en"] == "Admissibility of electronic records"
    assert s63["chapter_number"] == 5
    assert s63["chapter_title"] == "OF DOCUMENTARY EVIDENCE"

    # 5. Section 170 & Schedule termination verification
    s170 = sec_map["170"]
    assert s170["heading_en"] == "Repeal and savings"
    assert s170["chapter_number"] == 12
    assert "THE SCHEDULE" not in s170["body_en"]
    assert "STATEMENT OF OBJECTS" not in s170["body_en"]

    # 6. Chapter transitions
    transitions = audit["chapter_transitions"]
    assert len(transitions) == 11
    for t in transitions:
        assert t["clean_boundary"] is True, f"Boundary transition failed: {t}"

    # 7. Chapter structure
    for c in chapters:
        assert c["act_code"] == "bsa"
        assert 1 <= c["chapter_number"] <= 12
        assert c["chapter_title"]
        assert c["total_sections"] > 0
        assert int(c["section_start"]) <= int(c["section_end"])
