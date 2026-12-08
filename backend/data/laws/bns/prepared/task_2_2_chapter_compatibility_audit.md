# Task 2.2 — Fast BNS Chapter Compatibility Audit Report

**Date:** 2026-12-04  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Audit Mode:** **READ-ONLY** *(Zero database writes, imports, migrations, or file edits)*  
**Explicit Recommendation:** **NOT READY FOR IMPORT** *(0 errors in the 105 section-to-chapter diffs themselves, **but** 2 critical English chapter-card title mismatches on Chapters 14 & 15 and 2 partial-scope titles on Chapters 7 & 13 require pre-import `chapters.heading_en` alignment)*

---

## 1. Executive Summary

A read-only audit of `import_telugu_workbook.py --act bns` against `backend/data/lexindia.db`, `DATA for BNS APP mainworkbook.xlsx` (`ORIGINAL DATA`), `bns_prepared.json`, and `bns_chapters_prepared.json` verified:

1. **All 105 Section-to-Chapter Warnings Are Expected (0 Importer Errors):**
   - Every single one of the 105 `CHAPTER_ASSIGNMENT_DIFF` warnings stems from the approved 19-chapter workbook structure (`1–15`, `17–20`) replacing the legacy canonical 20-chapter boundaries (`chapters.json`).
   - Zero section records are missing (`0`), duplicated (`0`), or unmatched (`0`).
2. **All 9 Multi-Name Chapters & Sections 298–302 Are Faithful:**
   - All 36 distinct workbook Telugu chapter names (including exact trailing spaces and internal spacing) are preserved verbatim across all 19 chapters.
   - Sections `298–302` map strictly to workbook Chapter `15` (`మతపరమైన నేరాలు`), and Chapter `16` is completely excluded.
3. **Blocker Discovered in English Chapter-Card Titles (`chapters.heading_en`):**
   - Because `import_telugu_workbook.py` (`_sync_chapters_in_tx`) preserves existing `chapters.heading_en` without modifying English titles, running `--apply` today would leave **Chapter 14** (`270–297`, Public Health & Safety) displaying `"OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE"` and **Chapter 15** (`298–302`, Religious Offences) displaying `"OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS"` on BNS English chapter cards.
   - **Chapters 7 and 13** also retain partial canonical English titles that omit absorbed sections (`126–146` in Ch 7; `227–269` in Ch 13).

---

## 2. All 105 Section-to-Chapter Differences (`DB Ch` vs. `Workbook Ch`)

### A. Compact Grouped Summary (105 Sections Total)

| Section Range | Count | Existing DB Ch | Workbook Ch | Exact Workbook Telugu Chapter Name (`'...'` shows exact spaces) | Expected? |
|---|---:|---:|---:|---|---|
| `126–127` | 2 | `6` | `7` | `'అక్రమ నిర్బంధం'` | **Expected** (Workbook Ch 7 boundary starts at 126) |
| `128–146` | 19 | `6` | `7` | `'చెడు ఉద్దేశంతో బలప్రయోగం '` *(trailing space)* | **Expected** (Workbook Ch 7 spans 126–158) |
| `168` | 1 | `8` | `9` | `'ఎన్నికల నేరాలు'` | **Expected** (Workbook Ch 9 spans 168–175) |
| `176–177` | 2 | `9` | `10` | `'నాణేలు, స్టాంపులు'` | **Expected** (Workbook Ch 10 spans 176–188) |
| `198–202` | 5 | `12` | `11` | `'ప్రజా ప్రశాంతత'` | **Expected** (Workbook Ch 11 spans 189–202) |
| `227–269` | 43 | `14` | `13` | `'తప్పుడు సాక్ష్యం'` | **Expected** (Workbook Ch 13 merges 206–269) |
| `270–297` | 28 | `15` | `14` | `'ప్రజా ఆరోగ్యం & భద్రత'` | **Expected** (Workbook Ch 14 spans 270–297) |
| `298–302` | 5 | `16` | `15` | `'మతపరమైన నేరాలు'` | **Expected** (Approved Ch 15 assignment; no Ch 16) |
| **Total** | **105** | — | — | — | **105/105 Expected (0 errors)** |

### B. Complete Section-Level Table (All 105 Sections)

| Section | DB Ch | WB Ch | Exact Workbook Telugu Chapter Name | Status |
|---|---:|---:|---|---|
| `126` | `6` | `7` | `'అక్రమ నిర్బంధం'` | Expected |
| `127` | `6` | `7` | `'అక్రమ నిర్బంధం'` | Expected |
| `128`–`146` *(19 secs: `128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 144, 145, 146`)* | `6` | `7` | `'చెడు ఉద్దేశంతో బలప్రయోగం '` | Expected |
| `168` | `8` | `9` | `'ఎన్నికల నేరాలు'` | Expected |
| `176` | `9` | `10` | `'నాణేలు, స్టాంపులు'` | Expected |
| `177` | `9` | `10` | `'నాణేలు, స్టాంపులు'` | Expected |
| `198` | `12` | `11` | `'ప్రజా ప్రశాంతత'` | Expected |
| `199` | `12` | `11` | `'ప్రజా ప్రశాంతత'` | Expected |
| `200` | `12` | `11` | `'ప్రజా ప్రశాంతత'` | Expected |
| `201` | `12` | `11` | `'ప్రజా ప్రశాంతత'` | Expected |
| `202` | `12` | `11` | `'ప్రజా ప్రశాంతత'` | Expected |
| `227`–`269` *(43 secs: `227, 228, 229, 230, 231, 232, 233, 234, 235, 236, 237, 238, 239, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254, 255, 256, 257, 258, 259, 260, 261, 262, 263, 264, 265, 266, 267, 268, 269`)* | `14` | `13` | `'తప్పుడు సాక్ష్యం'` | Expected |
| `270`–`297` *(28 secs: `270, 271, 272, 273, 274, 275, 276, 277, 278, 279, 280, 281, 282, 283, 284, 285, 286, 287, 288, 289, 290, 291, 292, 293, 294, 295, 296, 297`)* | `15` | `14` | `'ప్రజా ఆరోగ్యం & భద్రత'` | Expected |
| `298` | `16` | `15` | `'మతపరమైన నేరాలు'` | Expected |
| `299` | `16` | `15` | `'మతపరమైన నేరాలు'` | Expected |
| `300` | `16` | `15` | `'మతపరమైన నేరాలు'` | Expected |
| `301` | `16` | `15` | `'మతపరమైన నేరాలు'` | Expected |
| `302` | `16` | `15` | `'మతపరమైన నేరాలు'` | Expected |

*(Verification: `2 + 19 + 1 + 2 + 5 + 43 + 28 + 5 = 105` sections; every remaining section `1–125`, `147–167`, `169–175`, `178–197`, `203–226`, `303–358` [253 sections] matches its existing DB chapter number.)*

---

## 3. All 9 Multi-Name Chapters (Exact Supplied Strings & Trailing Spaces)

Every distinct supplied string below is preserved byte-for-byte in `bns_chapters_prepared.json` and `import_telugu_workbook.py` (using `'...'` delimiters to show trailing/internal spaces verbatim):

| WB Ch | Sec Range | Primary `chapter_name` (First Encountered) | `chapter_name_aliases` (Exact Verbatim Strings) |
|---:|---|---|---|
| `3` | `14–44` | `'సాదారణ మినహాయింపులు'` | `['వ్యక్తిగత ఆత్మరక్షణ', 'వ్యక్తిగత ప్రైవేటు  రక్షణ ']` *(double internal + trailing space)* |
| `4` | `45–62` | `'దుష్ప్రేరణ'` | `['నేరపూరిత కుట్ర', 'నేర ప్రయత్నం']` |
| `5` | `63–99` | `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు '` *(trailing space)* | `['మహిళల పై నేరపూరిత బలప్రయోగం', 'వివాహ సంబంధిత నేరాలు ', 'మహిళలు & పిల్లలు']` *(trailing space on 2nd alias)* |
| `6` | `100–125` | `'మానవ శరీరం'` | `['మానవ శరీరం పై ప్రబావం చూపే నేరాలు ']` *(trailing space)* |
| `7` | `126–158` | `'అక్రమ నిర్బంధం'` | `['చెడు ఉద్దేశంతో బలప్రయోగం ', 'దేశంపై నేరాలు']` *(trailing space on 1st alias)* |
| `13` | `206–269` | `'ప్రభుత్వ సేవకుల ధిక్కరణ'` | `['ప్రభుత్వ ఉద్యోగి చట్టం ప్రకారం చేయగల హక్కులు/పనులు', 'తప్పుడు సాక్ష్యం']` |
| `17` | `303–334` | `'ఆస్తిపై నేరాలు'` | `['మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం ', 'అరాచకాలు ', 'అఘాయిత్యాలు ']` *(trailing spaces on all 3)* |
| `18` | `335–350` | `'పత్రాలు మరియు మార్కులపై నేరాలు'` | `['ఆస్తులకు   సంభందించిన గుర్తులు ']` *(triple internal + trailing space)* |
| `19` | `351–357` | `'నేర పూరితమైన బెదిరింపు '` *(trailing space)* | `['పరువు నష్టం', 'నేరపూరిత బెదిరింపు']` |

*(Single-name chapters with trailing space preserved verbatim: Ch `2` `'నేరాలు శిక్షలు '` and Ch `20` `'రద్దు చేయట భద్రపరచుట '`.)*

---

## 4. Verified English Chapter-Card Title Mapping (All 19 Chapters)

Per Decision #4, chapter cards display English titles (`chapters.heading_en`) while the opened chapter displays its supplied Telugu name (`chapters.heading_te` + aliases). Below is the audit of existing `lexindia.db` `chapters.heading_en` against the **actual sections** inside each of the 19 workbook chapters:

| WB Ch | Secs (Cnt) | Current DB `chapters.heading_en` | Actual Content / Canonical Scope of WB Sections | Compatibility Assessment |
|---:|---:|---|---|---|
| `1` | `1–3` (3) | `PRELIMINARY` | Preliminary (`1–3`) | **OK** (Exact match) |
| `2` | `4–13` (10) | `OF PUNISHMENTS` | Of Punishments (`4–13`) | **OK** (Exact match) |
| `3` | `14–44` (31) | `GENERAL EXCEPTIONS` | General Exceptions (`14–44`) | **OK** (Exact match) |
| `4` | `45–62` (18) | `OF ABETMENT, CRIMINAL CONSPIRACY AND ATTEMPT` | Abetment, Criminal Conspiracy & Attempt (`45–62`) | **OK** (Exact match) |
| `5` | `63–99` (37) | `OF OFFENCES AGAINST WOMAN AND CHILD` | Offences Against Woman and Child (`63–99`) | **OK** (Exact match) |
| `6` | `100–125` (26) | `OF OFFENCES AFFECTING THE HUMAN BODY` | Human Body — Culpable Homicide, Murder, Hurt (`100–125`) | **OK** (Subset of Human Body; title accurate) |
| `7` | `126–158` (33) | `OF OFFENCES AGAINST THE STATE` | Restraint/Confinement/Force/Kidnapping (`126–146`) + State (`147–158`) | **WARNING (Partial Title)** — omits `126–146` |
| `8` | `159–167` (9) | `OF OFFENCES RELATING TO THE ARMY, NAVY AND AIR FORCE` | Army, Navy & Air Force (`159–167`) | **OK** (Accurate for contained sections) |
| `9` | `168–175` (8) | `OF OFFENCES RELATING TO ELECTIONS` | Army token (`168`) + Elections (`169–175`) | **OK** (Minor boundary shift of `168`; 7/8 are Elections) |
| `10` | `176–188` (13) | `OF OFFENCES RELATING TO COIN, CURRENCY-NOTES, BANK-NOTES, AND GOVERNMENT STAMPS` | Election payments/accounts (`176–177`) + Coin/Stamps (`178–188`) | **OK** (11/13 are Coin/Stamps) |
| `11` | `189–202` (14) | `OF OFFENCES AGAINST THE PUBLIC TRANQUILLITY` | Public Tranquillity (`189–197`) + Public Servant disobedience/trade (`198–202`) | **OK** (Minor boundary shift of `198–202`; 9/14 are Public Tranquillity) |
| `12` | `203–205` (3) | `OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS` | Public Servant bidding/impersonation (`203–205`) | **OK** (Subset of Public Servants; title accurate) |
| `13` | `206–269` (64) | `OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS` | Contempts of Public Servants (`206–226`, 21 secs) + False Evidence & Public Justice (`227–269`, 43 secs) | **WARNING (Partial Title)** — omits majority (`227–269`) |
| `14` | `270–297` (28) | `OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE` | **Public Health, Safety, Convenience, Decency and Morals (`270–297`)** | **BLOCKER (Wrong Title)** — False Evidence is in WB Ch 13! |
| `15` | `298–302` (5) | `OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS` | **Of Offences Relating to Religion (`298–302`)** | **BLOCKER (Wrong Title)** — Public Health is in WB Ch 14! |
| `17` | `303–334` (32) | `OF OFFENCES AGAINST PROPERTY` | Offences Against Property (`303–334`) | **OK** (Exact match) |
| `18` | `335–350` (16) | `OF OFFENCES RELATING TO DOCUMENTS AND TO PROPERTY MARKS` | Documents and Property Marks (`335–350`) | **OK** (Exact match) |
| `19` | `351–357` (7) | `OF CRIMINAL INTIMIDATION, INSULT, ANNOYANCE, DEFAMATION, ETC.` | Criminal Intimidation, Insult, Defamation (`351–357`) | **OK** (Exact match) |
| `20` | `358` (1) | `REPEAL AND SAVINGS` | Repeal and Savings (`358`) | **OK** (Exact match) |

---

## 5. Verification of Sections 298–302 & Chapter 16 Exclusion

- **Workbook (`ORIGINAL DATA`):** Sections `298`, `299`, `300`, `301`, `302` all have `అధ్యాయం_సంఖ్య = 'అధ్యాయం-15'` and `అధ్యాయం_పేరు = 'మతపరమైన నేరాలు'`.
- **Prepared JSON (`bns_prepared.json` & `bns_chapters_prepared.json`):** All 5 sections have `chapter_number = "15"`, `chapter_name = "మతపరమైన నేరాలు"`, and Chapter `"15"` contains `["298", "299", "300", "301", "302"]`. Chapter `"16"` is absent.
- **Importer Preview (`import_telugu_workbook.py`):** `BNS_WORKBOOK_PROFILE` configures `exclude_chapters={"16"}` and `sync_chapters=True`. `preview.parsed_chapters` produces 19 chapters (`1–15`, `17–20`) with Chapter `15` holding `298–302` and zero Chapter `16`.

---

## 6. Importer & Migration English-Heading Safety Assessment

1. **`backend/scripts/database/migrate_workbook_schema.py`:**
   - **Safe (`0` changes to English fields):** Only executes `ALTER TABLE ... ADD COLUMN` for 3 `chapters` columns and 7 `sections` columns with safe defaults. Touches zero existing `heading_en`, `text_en`, or `chapters.heading_en` values.
2. **`backend/scripts/database/import_telugu_workbook.py`:**
   - **`sections.heading_en` and `sections.text_en` — SAFE:** `apply_workbook_import()` updates only Telugu/metadata columns (`heading_te`, `text_te`, `translation_status`, `source`, etc.) and explicitly asserts `pre_english == post_english` before committing (`lines 1068–1077`), rolling back automatically on any mismatch.
   - **`chapters.heading_en` — SAFE FROM UNINTENDED OVERWRITE, BUT CAUSES STALE MISMATCH:** `_sync_chapters_in_tx()` (`lines 862`, `900–927`) preserves `prev["heading_en"]` verbatim on existing chapter rows. While it does not overwrite `heading_en`, leaving `prev["heading_en"]` unchanged on BNS Chapters `14` and `15` leaves wrong English titles attached to shifted workbook sections `270–297` and `298–302`.

---

## 7. Blockers & Exact Corrections Required Before Import

### A. Blockers (Must Resolve Before `--apply`)
1. **Correct `chapters.heading_en` for Workbook Chapters 14 and 15:**
   - **Chapter `14`** (`270–297`, `ప్రజా ఆరోగ్యం & భద్రత`): Must be updated from `"OF FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE"` to:
     `"OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS"`
   - **Chapter `15`** (`298–302`, `మతపరమైన నేరాలు`): Must be updated from `"OF OFFENCES AFFECTING THE PUBLIC HEALTH, SAFETY, CONVENIENCE, DECENCY AND MORALS"` to:
     `"OF OFFENCES RELATING TO RELIGION"`

### B. Strongly Recommended Pre-Import Alignments (Chapters 7 & 13)
- **Chapter `7`** (`126–158`): Confirm whether to keep `"OF OFFENCES AGAINST THE STATE"` or align to `"OF WRONGFUL RESTRAINT, CRIMINAL FORCE, KIDNAPPING AND OFFENCES AGAINST THE STATE"`.
- **Chapter `13`** (`206–269`): Confirm whether to keep `"OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS"` or align to `"OF CONTEMPTS OF THE LAWFUL AUTHORITY OF PUBLIC SERVANTS, FALSE EVIDENCE AND OFFENCES AGAINST PUBLIC JUSTICE"`.
- *(Implementation mechanism once approved: add an optional `chapter_heading_en_overrides: dict[str, str]` map on `WorkbookMappingConfig` / `BNS_WORKBOOK_PROFILE` so `_sync_chapters_in_tx` sets those exact approved English card titles deterministically without affecting BNSS/BSA.)*

### C. Explicit Recommendation
**NOT READY FOR IMPORT** — All 105 section-to-chapter diffs are expected and validated (`0` errors), **but** importing right now would leave Chapters 14 and 15 displaying incorrect English titles on BNS chapter cards. Once you approve the Chapter 14 & 15 (and optional 7 & 13) `heading_en` overrides, the importer is ready to run.

---

## 8. Non-Interference SHA-256 Verification (Before & After Audit)

All files and SQLite database remained completely unmodified:

| Artifact | SHA-256 (Verified After Creating Report) | Status |
|---|---|---|
| `backend/data/lexindia.db` | `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` | **Unchanged** |
| `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx` | `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c` | **Unchanged** |
| `backend/data/laws/bns/sections.json` | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` | **Unchanged** |
| `backend/data/laws/bns/chapters.json` | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` | **Unchanged** |
| `backend/data/laws/bns/prepared/bns_prepared.json` | `ef6baa690b47b554b0487204133d7d2c19b3ca4d062156ec2a4ff852b799f106` | **Unchanged** |
| `backend/data/laws/bns/prepared/bns_chapters_prepared.json` | `1c14ff17ff7e8ea52fc626c6d1af8c7cc2c2f314dfd382734da33adc25c2633c` | **Unchanged** |
| `backend/scripts/database/import_telugu_workbook.py` | `4a528ec96e081c0f597bea94990a896f843d81e7308dcc309f785c07f9ea9874` | **Unchanged** |
| `backend/scripts/database/migrate_workbook_schema.py` | `b44f147d74e2716fc5e4d565637c2930d649b5755d3d75f33a08fd907cc4101d` | **Unchanged** |
| `backend/scripts/database/workbook_profiles.py` | `02467e337dc6ea80fc713e7fb2e8e7d6fdbcefc6ab7798d65e425d5aacd95e6c` | **Unchanged** |
