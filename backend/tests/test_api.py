
from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_home_endpoint():
    response = client.get("/")

    assert response.status_code == 200

    data = response.json()
    assert data["status"] == "success"
    assert "message" in data


def test_list_sections():
    response = client.get("/sections/")

    assert response.status_code == 200

    data = response.json()
    assert "sections" in data
    assert "total" in data
    assert isinstance(data["sections"], list)


def test_section_pagination():
    response = client.get("/sections/?page=1&page_size=5")

    assert response.status_code == 200

    data = response.json()
    assert data["page"] == 1
    assert data["page_size"] == 5
    assert len(data["sections"]) <= 5


def test_section_search():
    response = client.get("/sections/?search=1")

    assert response.status_code == 200

    data = response.json()
    assert "sections" in data


def test_section_not_found():
    response = client.get("/sections/999999")

    assert response.status_code == 404


def test_translation_progress():
    response = client.get("/sections/translation/progress")

    assert response.status_code == 200

    data = response.json()
    assert "total_sections" in data
    assert "translated_sections" in data
    assert "remaining_sections" in data


def test_english_language_endpoint():
    response = client.get("/sections/1/language/en")

    assert response.status_code == 200

    data = response.json()
    assert data["language"] == "en"
    assert "heading" in data
    assert "text" in data


def test_telugu_language_endpoint():
    response = client.get("/sections/1/language/te")

    assert response.status_code == 200

    data = response.json()
    assert data["language"] == "te"
    assert "heading" in data
    assert "text" in data



def test_invalid_page_number():
    response = client.get("/sections/?page=0")

    assert response.status_code == 422


def test_page_size_over_limit():
    response = client.get("/sections/?page_size=101")

    assert response.status_code == 422


def test_unsupported_language():
    response = client.get("/sections/1/language/hi")

    assert response.status_code == 400


def test_missing_section_language_endpoint():
    response = client.get("/sections/999999/language/en")

    assert response.status_code == 404


def test_invalid_page_size_zero():
    response = client.get("/sections/?page_size=0")

    assert response.status_code == 422


def test_bnss_list_sections():
    response = client.get("/sections/?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 531
    assert len(data["sections"]) > 0


def test_bnss_get_section():
    response = client.get("/sections/1?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bnss"
    assert data["heading_en"] == "Short title, extent and commencement"
    assert str(data["chapter_number"]) == "1"

    # End boundary section
    response = client.get("/sections/531?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bnss"
    assert data["heading_en"] == "Repeal and savings"
    assert str(data["chapter_number"]) == "39"


def test_bnss_search():
    response = client.get("/sections/?search=arrest&act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["total"] > 0
    assert any("arrest" in s["heading_en"].lower() or "arrest" in s["text_en"].lower() for s in data["sections"])


def test_bnss_translation_progress():
    response = client.get("/sections/translation/progress?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["total_sections"] == 531
    assert data["translated_sections"] == 0
    assert data["remaining_sections"] == 531


def test_bsa_list_sections():
    response = client.get("/sections/?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 170
    assert len(data["sections"]) == 20  # page_size=20
    assert data["sections"][0]["section_number"] == 1
    assert data["sections"][0]["heading_en"] == "Short title, application and commencement"
    assert data["sections"][0]["translation_status"] == "not_translated"


def test_bsa_get_section():
    # Start boundary section
    response = client.get("/sections/1?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bsa"
    assert data["heading_en"] == "Short title, application and commencement"
    assert str(data["chapter_number"]) == "1"

    # Electronic records provision (Section 63)
    response = client.get("/sections/63?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bsa"
    assert data["heading_en"] == "Admissibility of electronic records"
    assert str(data["chapter_number"]) == "5"

    # End boundary section (Section 170)
    response = client.get("/sections/170?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bsa"
    assert data["heading_en"] == "Repeal and savings"
    assert str(data["chapter_number"]) == "12"


def test_bsa_search():
    response = client.get("/sections/?search=electronic&act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["total"] > 0
    assert any("electronic" in s["heading_en"].lower() or "electronic" in s["text_en"].lower() for s in data["sections"])


def test_bsa_translation_progress():
    response = client.get("/sections/translation/progress?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["total_sections"] == 170
    assert data["translated_sections"] == 0
    assert data["remaining_sections"] == 170


def test_list_chapters_endpoint():
    # BNS chapters (explicit and default: all 20 canonical chapters 1-20)
    response = client.get("/chapters/?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert data["act"] == "bns"
    assert data["total"] == 20
    assert len(data["chapters"]) == 20
    assert data["chapters"][0]["heading_en"] == "PRELIMINARY"
    assert data["chapters"][0]["chapter_number"] == 1
    assert data["chapters"][1]["heading_en"] == "OF PUNISHMENTS"
    assert data["chapters"][1]["chapter_number"] == 2
    assert data["chapters"][15]["heading_en"] == "OF OFFENCES RELATING TO RELIGION"
    assert data["chapters"][15]["chapter_number"] == 16
    assert data["chapters"][19]["heading_en"] == "REPEAL AND SAVINGS"
    assert data["chapters"][19]["chapter_number"] == 20

    # Default act is BNS
    response_default = client.get("/chapters/")
    assert response_default.status_code == 200
    assert response_default.json()["total"] == 20

    # BNSS chapters
    response = client.get("/chapters/?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["act"] == "bnss"
    assert data["total"] == 39
    assert len(data["chapters"]) == 39
    assert data["chapters"][0]["heading_en"] == "PRELIMINARY"
    assert data["chapters"][4]["heading_en"] == "ARREST OF PERSONS"

    # BSA chapters
    response = client.get("/chapters/?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act"] == "bsa"
    assert data["total"] == 12
    assert len(data["chapters"]) == 12
    assert data["chapters"][0]["heading_en"] == "PRELIMINARY"
    assert data["chapters"][11]["heading_en"] == "REPEAL AND SAVINGS"

    # Verify isolation between BNS, BNSS, and BSA
    bns_numbers = [c["chapter_number"] for c in client.get("/chapters/?act=bns").json()["chapters"]]
    bnss_numbers = [c["chapter_number"] for c in client.get("/chapters/?act=bnss").json()["chapters"]]
    bsa_numbers = [c["chapter_number"] for c in client.get("/chapters/?act=bsa").json()["chapters"]]
    assert len(bns_numbers) == 20
    assert 16 in bns_numbers
    assert bns_numbers == list(range(1, 21))
    assert len(bnss_numbers) == 39
    assert len(bsa_numbers) == 12

    # Unsupported act
    response = client.get("/chapters/?act=unknown")
    assert response.status_code == 400


def test_get_chapter_detail_endpoint():
    # BNS Chapter 1
    response = client.get("/chapters/1?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bns"
    assert data["chapter_number"] == 1
    assert data["heading_en"] == "PRELIMINARY"
    assert data["total_sections"] == 3
    assert [s["section_number"] for s in data["sections"]] == [1, 2, 3]

    # BNS Chapter 16 (Offences Relating to Religion)
    response = client.get("/chapters/16?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert data["chapter_number"] == 16
    assert data["heading_en"] == "OF OFFENCES RELATING TO RELIGION"
    assert data["total_sections"] == 5
    assert [s["section_number"] for s in data["sections"]] == [298, 299, 300, 301, 302]

    # BNS Chapter 20 (Repeal and Savings)
    response = client.get("/chapters/20?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert data["heading_en"] == "REPEAL AND SAVINGS"
    assert data["total_sections"] == 1
    assert data["sections"][0]["section_number"] == 358

    # BNSS Chapter 1
    response = client.get("/chapters/1?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bnss"
    assert data["chapter_number"] == 1
    assert data["heading_en"] == "PRELIMINARY"
    assert data["total_sections"] == 5
    assert len(data["sections"]) == 5

    # BNSS Chapter 5 (Arrest of Persons)
    response = client.get("/chapters/5?act=bnss")
    assert response.status_code == 200
    data = response.json()
    assert data["heading_en"] == "ARREST OF PERSONS"
    assert data["sections"][0]["section_number"] == 35

    # BSA Chapter 1
    response = client.get("/chapters/1?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bsa"
    assert data["chapter_number"] == 1
    assert data["heading_en"] == "PRELIMINARY"
    assert data["total_sections"] == 2
    assert [s["section_number"] for s in data["sections"]] == [1, 2]

    # BSA Chapter 12 (Repeal and Savings)
    response = client.get("/chapters/12?act=bsa")
    assert response.status_code == 200
    data = response.json()
    assert data["act_code"] == "bsa"
    assert data["heading_en"] == "REPEAL AND SAVINGS"
    assert data["total_sections"] == 1
    assert data["sections"][0]["section_number"] == 170

    # Not found
    response = client.get("/chapters/999?act=bns")
    assert response.status_code == 404
    response = client.get("/chapters/999?act=bnss")
    assert response.status_code == 404
    response = client.get("/chapters/999?act=bsa")
    assert response.status_code == 404


def test_bns_section_detail_with_chapter_and_telugu_preservation():
    # Section 42 (in Chapter 3)
    response = client.get("/sections/42?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert str(data["section_number"]) == "42"
    assert str(data["chapter_number"]) == "3"

    # Section 62 (Preservation check)
    response = client.get("/sections/62?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert str(data["chapter_number"]) == "4"
    assert data["translation_status"] == "translated"
    assert len(data["heading_te"]) > 0
    assert len(data["text_te"]) > 0

    # Section 358 (Preservation check)
    response = client.get("/sections/358?act=bns")
    assert response.status_code == 200
    data = response.json()
    assert str(data["chapter_number"]) == "20"
    assert data["translation_status"] == "translated"
    assert len(data["heading_te"]) > 0
    assert len(data["text_te"]) > 0
