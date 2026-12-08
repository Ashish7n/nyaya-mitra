# BNS Data Preparation — Task 1.5: Exact Workbook Source-Fidelity Repair Report

**Date:** 2026-12-01  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Authoritative Workbook:** `backend/data/laws/bns/DATA for BNS APP mainworkbook.xlsx` (`ORIGINAL DATA` sheet)  
**Repaired Files:**
1. `backend/data/laws/bns/prepared/bns_prepared.json`
2. `backend/data/laws/bns/prepared/bns_chapters_prepared.json`

**Final Status:** **PASS** *(0 unresolved mismatches; all comparisons executed byte-for-byte without trimming or normalization)*

---

## 1. File Integrity Hashes (Before & After Repair)

| File | Before SHA-256 (Size) | After SHA-256 (Size) | Status |
|---|---|---|---|
| `DATA for BNS APP mainworkbook.xlsx` | `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c` (283,903 B) | `97cc6af99a767e3730a67143043e5ee66a2c661dc26df7afa970a970c5036d0c` (283,903 B) | **Unchanged** |
| `bns_prepared.json` | `787cc49a0f3675421539cc811cf8b6d1decb01225ce6a6483bbc3b42b5cba670` (1,989,868 B) | `ef6baa690b47b554b0487204133d7d2c19b3ca4d062156ec2a4ff852b799f106` (1,989,974 B) | **Repaired (+106 B)** |
| `bns_chapters_prepared.json` | `e5d29c2408c988da1964fdb31b664056e855f93d407d93db7ac4e233b3bc9337` (28,785 B) | `1c14ff17ff7e8ea52fc626c6d1af8c7cc2c2f314dfd382734da33adc25c2633c` (28,809 B) | **Repaired (+24 B)** |
| `sections.json` (canonical EN) | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` (1,271,886 B) | `bcdaf1718d01c7e0d738e8a2c36ef2d8f27e89b8e34663ffcc6f2ac2105c3b79` (1,271,886 B) | **Unchanged** |
| `chapters.json` (canonical EN) | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` (5,654 B) | `fb9bb95598015ab667c2ab0250ad332764060a6507adc547aa752763ae7f14f1` (5,654 B) | **Unchanged** |
| `backend/data/lexindia.db` | `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` (4,464,640 B) | `745defb6ead3f930ae2f673ca401ee4354ecb51de2af8d08eae4ad3637b94f1f` (4,464,640 B) | **Unchanged** |
| `bns_data_issues.json` | `a3f8671af9daa153cbaf24eff12075d43fe39781e597794e14dbeaf2a84ae6b5` (18,441 B) | `a3f8671af9daa153cbaf24eff12075d43fe39781e597794e14dbeaf2a84ae6b5` (18,441 B) | **Unchanged** |
| `backend/data/bns/prepared/bns_prepared.json` | `673d63087e6fd51cf215588710c68bd9a43215e6da513d0116926a3737d7863e` (1,875,891 B) | `673d63087e6fd51cf215588710c68bd9a43215e6da513d0116926a3737d7863e` (1,875,891 B) | **Unchanged** |

---

## 2. Exact Mismatches Found & Restored Values by Field

### A. `bns_prepared.json` (358 Records Inspected Without `.strip()`)

| Field (Workbook Column) | Mismatches Found Before Repair | Restored Count | Exact Details |
|---|---:|---:|---|
| `act_name_te` (`చట్టం పేరు`) | 0 | 0 | All 358 matched `'భారతీయ న్యాయ సంహిత-2023'` |
| `chapter_number_supplied` (`అధ్యాయం_సంఖ్య`) | 0 | 0 | All 358 matched verbatim |
| `chapter_number` | 0 | 0 | All 358 matched verbatim |
| `chapter_name` (`అధ్యాయం_పేరు`) | **102** | **102** | Trailing space `' '` restored on 102 records across 9 chapters (see Section 2B) |
| `heading_te` (`సెక్షన్_పేరు`) | **3** | **3** | Trailing space `' '` restored on Sections `"29"`, `"86"`, `"157"` |
| `text_te` (`వివరణ `) | 0 | 0 | All 358 already matched verbatim (including newlines) |
| `keywords_raw` (`కీవర్డ్స్ (Search Terms)`) | 0 | 0 | All 358 already matched verbatim |
| `ipc_original` (`పాత IPC సెక్షన్`) | **1** | **1** | Trailing space `' '` restored on Section `"48"` (`'క్రొత్తగా చేర్చబడింది' -> 'క్రొత్తగా చేర్చబడింది '`) |
| **Total Section Field Repairs** | **106** | **106** | **0** mismatches remain after repair |

### B. Exact List of Repaired Records in `bns_prepared.json`

1. **`chapter_name` (102 sections — trailing space `' '` restored):**
   - **Chapter `"2"`** (`10` sections: `"4"`–`"13"`): `'నేరాలు శిక్షలు'` $\rightarrow$ `'నేరాలు శిక్షలు '`
   - **Chapter `"3"`** (`2` sections: `"43"`–`"44"`): `'వ్యక్తిగత ప్రైవేటు  రక్షణ'` $\rightarrow$ `'వ్యక్తిగత ప్రైవేటు  రక్షణ '`
   - **Chapter `"5"`** (`19` sections total):
     - Sections `"63"`–`"73"` (`11` sections): `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు'` $\rightarrow$ `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు '`
     - Sections `"80"`–`"87"` (`8` sections): `'వివాహ సంబంధిత నేరాలు'` $\rightarrow$ `'వివాహ సంబంధిత నేరాలు '`
   - **Chapter `"6"`** (`25` sections: `"101"`–`"125"`): `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు'` $\rightarrow$ `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు '`
   - **Chapter `"7"`** (`19` sections: `"128"`–`"146"`): `'చెడు ఉద్దేశంతో బలప్రయోగం'` $\rightarrow$ `'చెడు ఉద్దేశంతో బలప్రయోగం '`
   - **Chapter `"17"`** (`15` sections total):
     - Sections `"320"`–`"323"` (`4` sections): `'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం'` $\rightarrow$ `'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం '`
     - Sections `"324"`–`"328"` (`5` sections): `'అరాచకాలు'` $\rightarrow$ `'అరాచకాలు '`
     - Sections `"329"`–`"334"` (`6` sections): `'అఘాయిత్యాలు'` $\rightarrow$ `'అఘాయిత్యాలు '`
   - **Chapter `"18"`** (`6` sections: `"345"`–`"350"`): `'ఆస్తులకు   సంభందించిన గుర్తులు'` $\rightarrow$ `'ఆస్తులకు   సంభందించిన గుర్తులు '`
   - **Chapter `"19"`** (`5` sections: `"351"`–`"355"`): `'నేర పూరితమైన బెదిరింపు'` $\rightarrow$ `'నేర పూరితమైన బెదిరింపు '`
   - **Chapter `"20"`** (`1` section: `"358"`): `'రద్దు చేయట భద్రపరచుట'` $\rightarrow$ `'రద్దు చేయట భద్రపరచుట '`

2. **`heading_te` (3 sections — trailing space `' '` restored):**
   - **Section `"29"`** (Row 31): `'వ్యక్తిగత హాని కలిగించే చర్యలకు మినహాయిపుల పరిమితి'` $\rightarrow$ `'వ్యక్తిగత హాని కలిగించే చర్యలకు మినహాయిపుల పరిమితి '`
   - **Section `"86"`** (Row 88): `'ఒక వ్యక్తి పట్ల లేదా మహిళ పట్ల కనికరం లేకుండా, కఠినంగా ప్రవర్తించడం. గురించి నిర్వచనాలు'` $\rightarrow$ `'ఒక వ్యక్తి పట్ల లేదా మహిళ పట్ల కనికరం లేకుండా, కఠినంగా ప్రవర్తించడం. గురించి నిర్వచనాలు '`
   - **Section `"157"`** (Row 159): `'ప్రభుత్వ ఉద్యోగి అజాగ్రత్త వల్ల ఒక ఖైదీ జైలు లేదా కస్టడీ నుండి పారిపోవడం కోసం అవకాశం కల్పించడం'` $\rightarrow$ `'ప్రభుత్వ ఉద్యోగి అజాగ్రత్త వల్ల ఒక ఖైదీ జైలు లేదా కస్టడీ నుండి పారిపోవడం కోసం అవకాశం కల్పించడం '`

3. **`ipc_original` (1 section — trailing space `' '` restored):**
   - **Section `"48"`** (Row 50): `'క్రొత్తగా చేర్చబడింది'` $\rightarrow$ `'క్రొత్తగా చేర్చబడింది '`

### C. `bns_chapters_prepared.json` (Rebuilt Exact Deduplicated Chapter Names & Aliases)
Rebuilding `chapter_name`, `chapter_name_aliases`, and `all_supplied_chapter_names` with exact string comparison (no `.strip()`) updated **9 chapters** (0 alias collisions/merges; all 36 distinct strings preserved):

| Chapter | Field(s) Repaired | Exact Restored Value(s) |
|---|---|---|
| `"2"` | `chapter_name`, `all_supplied_chapter_names` | `'నేరాలు శిక్షలు '` |
| `"3"` | `chapter_name_aliases`, `all_supplied_chapter_names` | Alias `'వ్యక్తిగత ప్రైవేటు  రక్షణ '` |
| `"5"` | `chapter_name`, `chapter_name_aliases`, `all_supplied_chapter_names` | Primary `'మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు '`; Alias `'వివాహ సంబంధిత నేరాలు '` |
| `"6"` | `chapter_name_aliases`, `all_supplied_chapter_names` | Alias `'మానవ శరీరం పై ప్రబావం చూపే నేరాలు '` |
| `"7"` | `chapter_name_aliases`, `all_supplied_chapter_names` | Alias `'చెడు ఉద్దేశంతో బలప్రయోగం '` |
| `"17"` | `chapter_name_aliases`, `all_supplied_chapter_names` | Aliases `'మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం '`, `'అరాచకాలు '`, `'అఘాయిత్యాలు '` |
| `"18"` | `chapter_name_aliases`, `all_supplied_chapter_names` | Alias `'ఆస్తులకు   సంభందించిన గుర్తులు '` |
| `"19"` | `chapter_name`, `all_supplied_chapter_names` | Primary `'నేర పూరితమైన బెదిరింపు '` |
| `"20"` | `chapter_name`, `all_supplied_chapter_names` | Primary `'రద్దు చేయట భద్రపరచుట '` |

*(Chapters 1, 4, 8, 9, 10, 11, 12, 13, 14, 15 had 0 trailing-whitespace differences and remained byte-identical.)*

---

## 3. IPC Handling & Section 325 Confirmed Integration Decision

- **Section 325 (`428429`):**
  - **Source Preservation:** Retained verbatim in `bns_prepared.json` (`ipc_original: "428429"`, `related_ipc_sections: ["428429"]`).
  - **Confirmed User Decision for Later Integration:** The user confirmed that workbook value `428429` on Section 325 represents **two IPC references: `428` and `429`**. Per Task 1.5 scope restrictions, `related_ipc_sections` was **not** modified during this source-fidelity repair; this confirmed interpretation is recorded here for implementation during the later database import / display integration task (while keeping `ipc_original = "428429"` intact).
- All other IPC raw values and `related_ipc_sections` arrays remain unchanged.

---

## 4. Independent Validation Results (No Trimming or Normalization Used)

| # | Validation Requirement | Result | Evidence |
|---|---|---|---|
| 1 | Exactly 358 unique BNS section records remain | **PASS** | `len(secs) == 358`, `set(section_number) == {"1".."358"}` |
| 2 | Every workbook-sourced field matches workbook cell exactly, including whitespace | **PASS** | 0 mismatches across all 358 rows (`act_name_te`, `chapter_number_supplied`, `chapter_number`, `chapter_name`, `heading_te`, `text_te`, `keywords_raw`, `ipc_original`) |
| 3 | String comparison performed without trimming or normalization | **PASS** | Direct `==` against `str(cell.value)` (`None` for empty IPC on Sec 358); verified Sec 48 `'క్రొత్తగా చేర్చబడింది '`, Secs 29/86/157 trailing spaces, and Sec 4 `'నేరాలు శిక్షలు '` |
| 4 | All 19 workbook chapter identifiers remain unchanged | **PASS** | `["1".."15", "17".."20"]` |
| 5 | Chapter 16 remains absent | **PASS** | `"16"` not present in `bns_chapters_prepared.json` |
| 6 | Sections 298–302 assignments remain under Chapter 15 | **PASS** | All 5 sections assigned to `chapter_number: "15"`, `chapter_name: "మతపరమైన నేరాలు"` |
| 7 | All supplied chapter names and aliases preserved exactly | **PASS** | Exact string deduplication matches all 36 distinct workbook names across all 19 chapters |
| 8 | English headings and text still match canonical `sections.json` | **PASS** | 0 mismatches across all 358 records |
| 9 | Section 325 retains raw IPC value `428429` | **PASS** | `ipc_original == "428429"` and `related_ipc_sections == ["428429"]` |
| 10 | No other IPC values or mappings changed | **PASS** | 357/357 non-Sec-48 `ipc_original` and 358/358 `related_ipc_sections` / `is_new_provision` identical to pre-repair baseline |
| 11 | JSON parses successfully and no duplicate section records exist | **PASS** | Both JSON files parsed cleanly; 358 unique section IDs |

- **Unresolved Mismatches:** **None (0)**

---

## 5. Strict Scope Confirmation

Only the two authorized JSON files (`backend/data/laws/bns/prepared/bns_prepared.json` and `backend/data/laws/bns/prepared/bns_chapters_prepared.json`) and this new report (`backend/data/laws/bns/prepared/bns_task_1_5_source_fidelity_repair_report.md`) were modified/created. The original workbook, `sections.json`, `chapters.json`, `lexindia.db`, `bns_data_issues.json`, `backend/data/bns/`, backend Python code, API contracts, frontend code, BNSS, and BSA remain completely untouched.
