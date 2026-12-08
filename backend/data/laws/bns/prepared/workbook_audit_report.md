# BNS Replacement Workbook Audit Report

**Audit Type:** Strictly Read-Only Audit (`LAW_CODE: BNS`)  
**Audit Date:** 2026-12-06  
**Project Root:** `C:\Users\ashis\Desktop\nyaya-mitra`  
**Canonical English Reference:** `backend/data/laws/bns/sections.json` (`358` sections) & `backend/data/laws/bns/chapters.json` (`20` chapters)

---

## A. Workbook details

- **Discovered Workbook:** `backend/data/laws/bns/DATA for BNS APP mainworkbook 05.12.2026.xlsx` (`346,079` bytes; sole Excel workbook in `backend/data/laws/bns/`)
- **SHA-256:** `c245d458a64358f1beef1bcd05060b3f039b0607fa5f015004985d835d34011f`
- **Worksheet Names Present:** `['ORIGINAL DATA']` *(single worksheet; previously present auxiliary `Sheet1` has been removed)*
- **Selected Worksheet:** `ORIGINAL DATA` (`max_row = 360`, `max_column = 8`; row `1` blank, row `2` headers, rows `3–360` = `358` section rows)

### Detected Column Headers (`ORIGINAL DATA`, Row 2)

| Col | Exact Header | Purpose | Content Language |
|---:|---|---|---|
| 1 | `చట్టం పేరు` | Act name (`'భారతీయ న్యాయ సంహిత-2023'`) | Telugu |
| 2 | `అధ్యాయం_సంఖ్య` | Chapter number (`అధ్యాయం-1` .. `అధ్యాయం-20`) | Telugu label + digits |
| 3 | `అధ్యాయం_పేరు` | Chapter name(s) (`37` chapter-scoped distinct strings) | Telugu |
| 4 | `సెక్షన్_సంఖ్య` | Section identifier (`1` .. `358`, stored as `int`) | Numeric |
| 5 | `సెక్షన్_పేరు` | Statutory section heading | Telugu *(no English heading column present)* |
| 6 | `వివరణ ` *(trailing space)* | Statutory section text / description | Telugu *(no English text column present)* |
| 7 | `కీవర్డ్స్ (Search Terms)` | Bilingual search keywords | Mixed English & Telugu |
| 8 | `పాత IPC సెక్షన్` | Old IPC reference / new provision indicator | String / Integer |

---

## B. Chapter summary

> Supplied Telugu chapter names are preserved **byte-for-byte** (enclosed in backticks so exact internal and trailing spaces remain visible in Markdown, listed in original first-occurrence order within each chapter). Ranges show only `Starting section – Ending section`.

| Chapter number | Chapter name(s) | Section range |
|---|---|---|
| 1 | `ప్రారంభం` | 1–3 |
| 2 | `నేరాలు శిక్షలు ` | 4–13 |
| 3 | `సాదారణ మినహాయింపులు`; `వ్యక్తిగత ఆత్మరక్షణ`; `వ్యక్తిగత ప్రైవేటు  రక్షణ ` | 14–44 |
| 4 | `దుష్ప్రేరణ`; `నేరపూరిత కుట్ర`; `నేర ప్రయత్నం` | 45–62 |
| 5 | `మహిళలు మరియూ పిల్లల పై జరిగే నేరాలు `; `మహిళల పై నేరపూరిత బలప్రయోగం`; `వివాహ సంబంధిత నేరాలు `; `మహిళలు & పిల్లలు` | 63–99 |
| 6 | `మానవ శరీరం`; `మానవ శరీరం పై ప్రబావం చూపే నేరాలు `; `అక్రమ నిర్బంధం`; `చెడు ఉద్దేశంతో బలప్రయోగం ` | 100–146 |
| 7 | `దేశంపై నేరాలు` | 147–158 |
| 8 | `సైనిక దళాల నేరాలు` | 159–168 |
| 9 | `ఎన్నికల నేరాలు` | 169–177 |
| 10 | `నాణేలు, స్టాంపులు` | 178–188 |
| 11 | `ప్రజా ప్రశాంతత` | 189–197 |
| 12 | `ప్రజా ప్రశాంతత`; `ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు ` | 198–205 |
| 13 | `ప్రభుత్వ సేవకుల ధిక్కరణ` | 206–226 |
| 14 | `తప్పుడు సాక్ష్యం` | 227–269 |
| 15 | `ప్రజా ఆరోగ్యం & భద్రత` | 270–297 |
| 16 | `మతపరమైన నేరాలు` | 298–302 |
| 17 | `ఆస్తిపై నేరాలు`; `మోసపూరిత చర్యలు మరియు ఆస్తులపట్ల వ్యవహరించే విధానం `; `అరాచకాలు `; `అఘాయిత్యాలు ` | 303–334 |
| 18 | `పత్రాలు మరియు మార్కులపై నేరాలు`; `ఆస్తులకు   సంభందించిన గుర్తులు ` | 335–350 |
| 19 | `నేర పూరితమైన బెదిరింపు `; `పరువు నష్టం`; `నేరపూరిత బెదిరింపు` | 351–357 |
| 20 | `రద్దు చేయట భద్రపరచుట ` | 358–358 |

**Totals:** `20` sequential chapters (`1–20`), `37` chapter-scoped distinct chapter names (`36` globally distinct strings; `'ప్రజా ప్రశాంతత'` appears in both Chapters `11` and `12`), `358` contiguous section assignments (`1–358`).

---

## C. Validation statistics

Validated against canonical English reference (`backend/data/laws/bns/sections.json` and `chapters.json`):

| Validation Metric | Count / Status | Notes |
|---|---:|---|
| Total workbook rows | **358** | Rows `3–360` of `ORIGINAL DATA` |
| Unique workbook sections | **358** | Integers `1`–`358` (`0` duplicates, `0` invalid IDs) |
| Canonical English section ID matches (`MATCH`) | **358** | All `358` workbook section numbers (`1–358`) match `bns/sections.json` |
| Chapter assignment matches vs canonical `bns/chapters.json` (`MATCH`) | **358** | **`0` chapter discrepancies** (all `20` chapters and all section ranges `1–358` match canonical BNS) |
| English heading comparisons (`heading_en`) | **Not comparable (`REVIEW` — `358`)** | Workbook contains Telugu headings (`సెక్షన్_పేరు`) only; **no English section heading column exists** (Telugu text was not compared to English) |
| English statutory text comparisons (`text_en`) | **Not comparable (column absent)** | Workbook contains Telugu statutory text (`వివరణ `) only; **no English statutory text column exists** |
| Missing canonical sections (`MISSING`) | **0** | `0` workbook sections absent from canonical data; `0` canonical sections absent from workbook |
| Discontinuous / out-of-order / empty chapter assignments | **0** | All `20` chapters are strictly contiguous and sequential |
| Genuine content mismatches (`MISMATCH`) | **0** *(for comparable fields)* | Section IDs & chapter assignments: `0` mismatches; English headings/text: non-comparable |

---

## D. Exception register

1. **No English Statutory Heading or Text Columns (`REVIEW` — `358` rows):**
   - Columns 5 (`సెక్షన్_పేరు`) and 6 (`వివరణ `) hold Telugu headings and Telugu statutory text (`358/358` non-empty, all containing Telugu Unicode characters). English heading and English statutory text comparisons cannot be performed against `bns/sections.json` from this workbook alone.
2. **Chapter 12 (`198–202`) Retains Chapter 11 Telugu Chapter Label (`REVIEW`):**
   - While chapter numbers `1–20` now match canonical BNS 100%, rows for Sections `198–202` under `అధ్యాయం-12` (`OF OFFENCES BY OR RELATING TO PUBLIC SERVANTS`) still carry `అధ్యాయం_పేరు = 'ప్రజా ప్రశాంతత'` (inherited from Chapter `11`), while Sections `203–205` under `అధ్యాయం-12` carry `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '`.
3. **Multiple Supplied Telugu Chapter Names (`8` chapters — preserved as supplied, not treated as structural errors):**
   - Eight chapters carry multiple distinct `అధ్యాయం_పేరు` strings: Chapter `3` (`3`), Chapter `4` (`3`), Chapter `5` (`4`), Chapter `6` (`4`: `మానవ శరీరం`; `మానవ శరీరం పై ప్రబావం చూపే నేరాలు `; `అక్రమ నిర్బంధం`; `చెడు ఉద్దేశంతో బలప్రయోగం `), Chapter `12` (`2`), Chapter `17` (`4`), Chapter `18` (`2`), and Chapter `19` (`3`). Chapters `7` and `13` each now have a single chapter name.
   - `'ప్రజా ప్రశాంతత'` appears under both Chapter `11` (`189–197`) and Chapter `12` (`198–202`).
4. **Source Whitespace & IPC Formatting Details (Preserved Verbatim):**
   - Trailing spaces exist in `105` `అధ్యాయం_పేరు` cells (`13` distinct names), `3` Telugu section headings (`సెక్షన్_పేరు` for Sections `29`, `86`, `157`), and `2` IPC cells (`Section 48 = 'క్రొత్తగా చేర్చబడింది '`, `Section 358 = 'వర్తించదు '`), plus column header `'వివరణ '`.
   - Section `325` `పాత IPC సెక్షన్` remains concatenated integer `428429` (would still require structured splitting into `["428", "429"]` during any future import).
   - Previously blank Section `358` IPC is now populated as `'వర్తించదు '`.

---

## E. Conclusion

The replacement BNS workbook **`DATA for BNS APP mainworkbook 05.12.2026.xlsx`** resolves **all major structural errors** from the prior workbook:

- Restores all **20 canonical BNS chapters (`1–20`)**, including **Chapter 16 (`298–302`, `మతపరమైన నేరాలు`)**.
- Achieves **`358 / 358` exact section ID and chapter-assignment alignment** (`0` section-to-chapter mismatches vs canonical English BNS, down from `105`).
- Removes the extraneous `Sheet1` worksheet and leaves zero blank headings, zero blank statutory texts, zero blank keywords, and zero blank IPC cells.

**Readiness Assessment:** **Structurally ready for chapter/section mapping review**, subject to: (a) confirming whether Sections `198–202` under `అధ్యాయం-12` should retain `'ప్రజా ప్రశాంతత'` or be updated to `'ప్రభుత్వ ఉద్యోగులకు సంబంధించిన నేరాలు '`, and (b) noting that direct automated English heading/text parity cannot be verified from this Telugu-only workbook (nor should any database import be executed without separate explicit approval).
