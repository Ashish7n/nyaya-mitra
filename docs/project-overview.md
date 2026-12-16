# Nyaya Mitra --- Project Overview

## Purpose

Nyaya Mitra is a Flutter application for browsing and reading India's
three criminal law statutes: Bharatiya Nyaya Sanhita (BNS), Bharatiya
Nagarik Suraksha Sanhita (BNSS), and Bharatiya Sakshya Adhiniyam (BSA). A
FastAPI backend serves statutory data from SQLite alongside a bundled
offline dataset (`legal_data.json.gz`), and uses Supabase PostgreSQL
for optional user accounts and authentication. The app is a
legal-information reference, not a substitute for advice from a qualified
legal professional.

## Goals

-   Find provisions by section number, heading, or text.
-   Read long legal text comfortably.
-   Switch between English and Telugu where content exists.
-   Clearly communicate translation availability and review status.
-   Save bookmarks and recent sections locally.
-   Keep the architecture simple and testable before adding advanced
    features.

## Users

-   Law students and competitive-exam aspirants.
-   Members of the public looking up legal provisions.

## MVP scope

Browse/search BNS, BNSS, and BSA chapters and sections (online and
offline); server-side pagination; section details; English/Telugu
selection; translation availability notices; local bookmarks and recent
history; guest access, Google Sign-In, and email/OTP authentication;
language and theme preferences; loading, empty, offline, and error
states; tests and documentation.

## Not established as implemented

AI legal answers, semantic/vector search, cloud-synced bookmarks or
reading history, and legally verified review of every Telugu
translation. Do not present these as working features until
implemented and tested.

## Current data snapshot

The SQLite legal reference database (`nyaya_mitra.db`) contains:
- **BNS:** 358 sections (`315` marked `translated` with Telugu heading and body, `43` marked `not_translated` for Sections 316–358 with English fallback, `0` `failed`).
- **BNSS:** 531 sections (English).
- **BSA:** 170 sections (English).
This reflects automated character and pipeline status checks, not certified legal review. Source attribution cites the Gazette of India / India Code. Automated verification confirms 268 frontend tests passing.

## Confirmed design direction

Professional legal identity: navy `#14253F`, ivory `#F8F5EE`, restrained
antique gold `#B58B3B`, white surfaces `#FFFFFF`, body text `#354153`.
Light mode is default; dark and system modes are options. Reading
comfort is the primary design priority.

Primary navigation: Home, Browse, Saved, Settings. Section Details is
opened from search results, recent items, or bookmarks.

## Success criteria

A user can find a section, read the correct content, switch language
when available, bookmark it, and return later. Errors and translation
limitations are clearly explained, and unverified content is not
misrepresented as legally approved.
