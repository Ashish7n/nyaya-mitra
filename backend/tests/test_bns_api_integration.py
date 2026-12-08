from fastapi.testclient import TestClient

import database
from main import app

client = TestClient(app)


def test_bns_chapters_20_structure_and_all_multi_heading_groups():
    response = client.get("/chapters/?act=bns")
    assert response.status_code == 200
    payload = response.json()

    assert payload["act"] == "bns"
    assert payload["total"] == 20
    chapter_numbers = [ch["chapter_number"] for ch in payload["chapters"]]
    assert chapter_numbers == list(range(1, 21))
    assert 16 in chapter_numbers

    by_num = {ch["chapter_number"]: ch for ch in payload["chapters"]}

    # Verify Chapter 11 and Chapter 12 preserve 'ప్రజా ప్రశాంతత' independently
    assert by_num[11]["heading_en"] == "OF OFFENCES AGAINST THE PUBLIC TRANQUILLITY"
    assert by_num[11]["heading_te"] == "ప్రజా ప్రశాంతత"
    assert by_num[11]["chapter_name_aliases"] == []
    assert by_num[11]["heading_groups"] == [
        {
            "heading_te": "ప్రజా ప్రశాంతత",
            "is_primary": True,
            "section_numbers": list(range(189, 198)),
        }
    ]

    # Chapter 12 mandatory exact main/secondary headings and section associations
    assert by_num[12]["heading_en"] == "OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS"
    assert by_num[12]["heading_te"] == "ప్రజా ప్రశాంతత"
    assert by_num[12]["chapter_name_aliases"] == ["ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "]
    assert by_num[12]["all_supplied_chapter_names"] == [
        "ప్రజా ప్రశాంతత",
        "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ",
    ]
    assert by_num[12]["heading_groups"] == [
        {
            "heading_te": "ప్రజా ప్రశాంతత",
            "is_primary": True,
            "section_numbers": [198, 199, 200, 201, 202],
        },
        {
            "heading_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ",
            "is_primary": False,
            "section_numbers": [203, 204, 205],
        },
    ]

    # All 8 multi-heading chapters preserve exact count and order of headings
    expected_multi_heading_counts = {
        3: 3,
        4: 3,
        5: 4,
        6: 4,
        12: 2,
        17: 4,
        18: 2,
        19: 3,
    }
    for ch_num, expected_count in expected_multi_heading_counts.items():
        ch = by_num[ch_num]
        assert len(ch["all_supplied_chapter_names"]) == expected_count
        assert len(ch["heading_groups"]) == expected_count
        assert ch["heading_groups"][0]["is_primary"] is True
        assert ch["heading_groups"][0]["heading_te"] == ch["heading_te"]
        assert [g["heading_te"] for g in ch["heading_groups"]] == ch["all_supplied_chapter_names"]
        assert all(g["is_primary"] is False for g in ch["heading_groups"][1:])
        assert all(len(g["section_numbers"]) > 0 for g in ch["heading_groups"])

    # Chapter 15 and Chapter 16 canonical titles
    assert (
        by_num[15]["heading_en"]
        == "OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS"
    )
    assert by_num[15]["heading_te"] == "ప్రజా ఆరోగ్యం & భద్రత"

    assert by_num[16]["heading_en"] == "OF OFFENCES RELATING TO RELIGION"
    assert by_num[16]["heading_te"] == "మతపరమైన నేరాలు"


def test_bns_chapter_12_and_chapter_16_details():
    # Chapter 12 detail
    res12 = client.get("/chapters/12?act=bns")
    assert res12.status_code == 200
    d12 = res12.json()
    assert d12["chapter_number"] == 12
    assert d12["heading_en"] == "OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS"
    assert d12["heading_te"] == "ప్రజా ప్రశాంతత"
    assert d12["chapter_name_aliases"] == ["ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "]
    assert d12["total_sections"] == 8
    assert d12["heading_groups"] == [
        {
            "heading_te": "ప్రజా ప్రశాంతత",
            "is_primary": True,
            "section_numbers": [198, 199, 200, 201, 202],
        },
        {
            "heading_te": "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ",
            "is_primary": False,
            "section_numbers": [203, 204, 205],
        },
    ]
    sec_by_num = {s["section_number"]: s for s in d12["sections"]}
    for sn in range(198, 203):
        assert sec_by_num[sn]["chapter_name_te"] == "ప్రజా ప్రశాంతత"
    for sn in range(203, 206):
        assert sec_by_num[sn]["chapter_name_te"] == "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "

    # Chapter 16 detail
    res16 = client.get("/chapters/16?act=bns")
    assert res16.status_code == 200
    d16 = res16.json()
    assert d16["chapter_number"] == 16
    assert d16["heading_en"] == "OF OFFENCES RELATING TO RELIGION"
    assert d16["heading_te"] == "మతపరమైన నేరాలు"
    assert d16["chapter_number_supplied"] == "అధ్యాయం-16"
    assert d16["total_sections"] == 5
    assert [sec["section_number"] for sec in d16["sections"]] == [298, 299, 300, 301, 302]
    assert all(sec["chapter_name_te"] == "మతపరమైన నేరాలు" for sec in d16["sections"])
    assert d16["heading_groups"] == [
        {
            "heading_te": "మతపరమైన నేరాలు",
            "is_primary": True,
            "section_numbers": [298, 299, 300, 301, 302],
        }
    ]


def test_bns_all_358_sections_and_ipc_special_cases():
    # All 358 BNS sections accessible across pagination
    collected = []
    for page in range(1, 5):
        resp = client.get(f"/sections/?act=bns&page={page}&page_size=100")
        assert resp.status_code == 200
        body = resp.json()
        assert body["total"] == 358
        collected.extend(body["sections"])
    assert [s["section_number"] for s in collected] == list(range(1, 359))

    # Section 325 IPC split & clean serialization
    sec325 = client.get("/sections/325?act=bns")
    assert sec325.status_code == 200
    d325 = sec325.json()

    assert d325["section_number"] == 325
    assert d325["translation_status"] == "translated"
    assert str(d325["chapter_number"]) == "17"
    assert d325["chapter_name_te"] == "అరాచకాలు "
    assert d325["chapter_heading_te"] == "ఆస్తిపై నేరాలు"
    assert d325["ipc_original"] == "428429"
    assert d325["related_ipc_sections"] == ["428", "429"]
    assert d325["is_new_provision"] is False
    assert isinstance(d325["keywords"], list)
    assert "Cruelty to Animals" in d325["keywords"]
    assert d325["previous_section_number"] == 324
    assert d325["next_section_number"] == 326

    for raw_col in ("keywords_json", "keywords_raw", "related_ipc_json", "translation_provenance"):
        assert raw_col not in d325

    # Section 358 non-applicable IPC ('వర్తించదు ') -> empty list, not new provision
    sec358 = client.get("/sections/358?act=bns")
    assert sec358.status_code == 200
    d358 = sec358.json()
    assert d358["section_number"] == 358
    assert str(d358["chapter_number"]) == "20"
    assert d358["chapter_name_te"] == "రద్దు చేయట భద్రపరచుట "
    assert d358["ipc_original"] == "వర్తించదు "
    assert d358["related_ipc_sections"] == []
    assert d358["is_new_provision"] is False
    assert d358["previous_section_number"] == 357
    assert d358["next_section_number"] is None

    # Section 203 (Chapter 12 secondary heading association)
    sec203 = client.get("/sections/203?act=bns")
    assert sec203.status_code == 200
    d203 = sec203.json()
    assert str(d203["chapter_number"]) == "12"
    assert d203["chapter_heading_te"] == "ప్రజా ప్రశాంతత"
    assert d203["chapter_name_te"] == "ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు "
    assert d203["previous_section_number"] == 202
    assert d203["next_section_number"] == 204

    # Section 298 (Chapter 16 first section cross-chapter navigation)
    sec298 = client.get("/sections/298?act=bns")
    assert sec298.status_code == 200
    d298 = sec298.json()
    assert str(d298["chapter_number"]) == "16"
    assert d298["chapter_name_te"] == "మతపరమైన నేరాలు"
    assert d298["previous_section_number"] == 297
    assert d298["next_section_number"] == 299

    # Section 48 (new provision flag)
    sec48 = client.get("/sections/48?act=bns")
    assert sec48.status_code == 200
    d48 = sec48.json()

    assert d48["section_number"] == 48
    assert d48["translation_status"] == "translated"
    assert str(d48["chapter_number"]) == "4"
    assert d48["chapter_name_te"] == "దుష్ప్రేరణ"
    assert d48["ipc_original"] == "క్రొత్తగా చేర్చబడింది "
    assert d48["related_ipc_sections"] == []
    assert d48["is_new_provision"] is True
    assert "Abetment in India for offence abroad" in d48["keywords"]


def test_bns_language_endpoints_and_search_with_keywords():
    lang_en = client.get("/sections/298/language/en?act=bns")
    assert lang_en.status_code == 200
    assert lang_en.json()["language"] == "en"
    assert len(lang_en.json()["heading"]) > 0

    lang_te = client.get("/sections/298/language/te?act=bns")
    assert lang_te.status_code == 200
    te_payload = lang_te.json()
    assert te_payload["language"] == "te"
    assert te_payload["translation_status"] == "translated"
    assert len(te_payload["heading"]) > 0
    assert len(te_payload["text"]) > 0

    # Exact section search continues to work
    exact = client.get("/sections/?act=bns&search=325")
    assert exact.status_code == 200
    assert exact.json()["total"] == 1
    assert exact.json()["sections"][0]["section_number"] == 325
    assert exact.json()["sections"][0]["related_ipc_sections"] == ["428", "429"]
    assert exact.json()["sections"][0]["ipc_original"] == "428429"

    # Keyword search works in English and Telugu
    kw_en = client.get("/sections/?act=bns&search=Cruelty to Animals")
    assert kw_en.status_code == 200
    assert 325 in [item["section_number"] for item in kw_en.json()["sections"]]

    kw_te = client.get("/sections/?act=bns&search=ఇండియాలో ప్రేరేపణ విదేశీ నేరం")
    assert kw_te.status_code == 200
    assert 48 in [item["section_number"] for item in kw_te.json()["sections"]]


def test_chapters_dynamic_ranges_and_ranked_suffix_search():
    # Dynamic section_range & total_sections on collapsed /chapters/ list
    chs = client.get("/chapters/?act=bns").json()["chapters"]
    by_num = {ch["chapter_number"]: ch for ch in chs}
    assert by_num[12]["section_range"] == "Sections 198–205"
    assert by_num[12]["total_sections"] == 8
    assert by_num[16]["section_range"] == "Sections 298–302"
    assert by_num[16]["total_sections"] == 5
    assert by_num[20]["section_range"] == "Section 358"
    assert by_num[20]["total_sections"] == 1

    bnss_chs = client.get("/chapters/?act=bnss").json()["chapters"]
    assert bnss_chs[0]["section_range"] == "Sections 1–5"
    assert bnss_chs[0]["total_sections"] == 5

    # Numeric suffix search for '5': Priority 1 = 5, Priority 2 = ascending suffix 15, 25, ..., 355
    r5 = client.get("/sections/?act=bns&search=5&include_suffix=true&page_size=100").json()
    nums5 = [s["section_number"] for s in r5["sections"]]
    assert nums5[0] == 5
    expected_suffix5 = [n for n in range(15, 359, 10)]
    assert nums5[1 : 1 + len(expected_suffix5)] == expected_suffix5
    assert len(nums5) == len(set(nums5))
    assert 50 not in nums5[:1 + len(expected_suffix5)]

    # Numeric suffix search for '10' and '25'
    r10 = client.get("/sections/?act=bns&search=10&include_suffix=true&page_size=50").json()
    nums10 = [s["section_number"] for s in r10["sections"]]
    assert nums10[:4] == [10, 110, 210, 310]

    r25 = client.get("/sections/?act=bns&search=25&include_suffix=true&page_size=50").json()
    nums25 = [s["section_number"] for s in r25["sections"]]
    assert nums25[:4] == [25, 125, 225, 325]

    # Chapter heading search finds sections within that chapter & returns chapter_heading_en
    ch_match = client.get("/sections/?act=bns&search=RELATING TO RELIGION&page_size=20").json()
    assert [298, 299, 300, 301, 302] == [
        s["section_number"]
        for s in ch_match["sections"]
        if s["chapter_heading_en"] == "OF OFFENCES RELATING TO RELIGION"
    ]
    assert all(s.get("act_code") == "bns" for s in ch_match["sections"])


def test_translation_progress_and_bnss_bsa_non_regression():
    bns_prog = client.get("/sections/translation/progress?act=bns").json()
    assert bns_prog["total_sections"] == 358
    assert bns_prog["translated_sections"] == 358
    assert bns_prog["remaining_sections"] == 0

    bnss_prog = client.get("/sections/translation/progress?act=bnss").json()
    assert bnss_prog["total_sections"] == 531
    assert bnss_prog["translated_sections"] == 0

    bsa_prog = client.get("/sections/translation/progress?act=bsa").json()
    assert bsa_prog["total_sections"] == 170
    assert bsa_prog["translated_sections"] == 0

    bnss_sec = client.get("/sections/1?act=bnss")
    assert bnss_sec.status_code == 200
    bnss_data = bnss_sec.json()
    assert bnss_data["translation_status"] == "not_translated"
    assert bnss_data["keywords"] == []
    assert bnss_data["related_ipc_sections"] == []
    assert bnss_data["is_new_provision"] is False

    bsa_ch = client.get("/chapters/1?act=bsa")
    assert bsa_ch.status_code == 200
    assert bsa_ch.json()["chapter_name_aliases"] == []
    assert bsa_ch.json()["all_supplied_chapter_names"] == []
    assert bsa_ch.json()["heading_groups"] == []


def test_routes_work_on_unmigrated_fresh_schema(tmp_path, monkeypatch):
    temp_db = tmp_path / "fresh_unmigrated.db"
    monkeypatch.setattr(database, "DATABASE_PATH", temp_db)

    database.create_tables()
    with database.get_connection() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO acts (act_code, official_title, short_name, enactment_year, source, is_active) "
            "VALUES ('bns', 'Bharatiya Nyaya Sanhita', 'BNS', 2023, 'test', 1)"
        )
        conn.execute(
            "INSERT INTO chapters (act_code, chapter_number, heading_en, heading_te, chapter_order, source) "
            "VALUES ('bns', '1', 'PRELIMINARY', '', 1, 'test')"
        )
        conn.execute(
            "INSERT INTO sections (act_code, section_number, heading_en, text_en, heading_te, text_te, "
            "translation_status, chapter_number, source) "
            "VALUES ('bns', '1', 'Short title', 'Full text', 'పేరు', 'పాఠ్యం', 'translated', '1', 'test')"
        )
        conn.commit()

    assert client.get("/sections/?act=bns").status_code == 200
    sec_resp = client.get("/sections/1?act=bns")
    assert sec_resp.status_code == 200
    assert sec_resp.json()["keywords"] == []
    assert sec_resp.json()["related_ipc_sections"] == []
    assert sec_resp.json()["is_new_provision"] is False

    ch_resp = client.get("/chapters/1?act=bns")
    assert ch_resp.status_code == 200
    assert ch_resp.json()["chapter_name_aliases"] == []
    assert ch_resp.json()["heading_groups"] == []
