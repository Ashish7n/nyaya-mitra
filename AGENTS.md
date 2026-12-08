---
description: Permanent governance rules for all Nyaya Mitra UI/UX tasks, data safeguards, and Flutter visual invariants.
---

# Nyaya Mitra — Permanent Engineering & UI/UX Governance

## 1. Mandatory Design-First Protocol (Every UI/UX Task)

Applies permanently to all new screens, screen redesigns, UI/UX improvements, navigation changes, component redesigns, responsive layouts, visual features, and design-system work.

- **Two Strict Roles (Never Combine Prematurely):**
  1. Operate first as **UI/UX Designer** (read-only codebase analysis → requirement report → visual design proposal → original concept image generation via `image-generator` → design explanation → unlimited user review iterations).
  2. Switch to **Flutter Developer** ONLY after explicit user implementation authorization.
- **Hard Gates:**
  - `NO IMAGE APPROVAL = NO IMPLEMENTATION`
  - `NO EXPLICIT IMPLEMENTATION AUTHORIZATION = NO CODE CHANGES`
  - Inspecting existing code is allowed during design; modifying Dart files, themes, widgets, routing, or creating temporary UI prototypes is **strictly forbidden** until approved.
  - Never interpret "Looks better", "Change X", "Make it more premium", "Explain the design", or answering a detail question with "Yes" as authorization to edit code.
  - Never skip image generation, never substitute wireframes/descriptions/existing screenshots for a newly generated design image, and never declare a design approved on the user's behalf.
- **Actionable Playbook:** At the start of any UI/UX task, read and execute every phase of `.agents/skills/nyaya-mitra-design-workflow/SKILL.md` in strict order, ending with live application screenshot verification against the final approved image.

## 2. Project Data & Functional Safeguards

Unless explicitly authorized by a separate data/backend task, NEVER:
- Modify `backend/data/lexindia.db` or run database migrations/imports.
- Modify statutory Excel workbooks, canonical JSON (`backend/data/laws/*/prepared/`), legal identifiers, or English/Telugu statutory text.
- Break or drop existing APIs, repositories, models, search ranking/hidden-keyword search, bookmarks persistence, history, or navigation flows.
- Hardcode sample statutory text in place of live backend/repository data.

## 3. Flutter / CanvasKit Implementation Guardrail

- Inside any `BoxDecoration`, **never combine a non-null `color:` (including `Colors.transparent`) with `gradient:`**; always leave `color: null` when `gradient` is active so Skia/CanvasKit does not multiply shader alpha to `0x00` or fade solid fills.
