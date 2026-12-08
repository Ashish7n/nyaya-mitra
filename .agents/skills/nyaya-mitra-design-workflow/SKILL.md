---
name: nyaya-mitra-design-workflow
description: >-
  Executes the mandatory 8-phase Design-First Development Protocol for every
  Nyaya Mitra UI/UX task: read-only analysis, design proposal, image-generator
  artwork creation, design iteration, explicit approval gate, faithful Flutter
  implementation, and live CanvasKit screenshot comparison verification.
---

# Nyaya Mitra — 8-Phase Design-First Development Workflow

Follow every phase sequentially. Never skip a stage.

```text
Requirement Understanding → Existing App Analysis → Explain Understanding & Propose Direction
        ↓
Generate Original Design Image (image-generator) → Present & Explain Image
        ↓
User Feedback Loop (Revise Image preserving approved elements until satisfied)
        ↓
Explicit Implementation Authorization Gate
        ↓
Implement Exact Approved Design → Run Live App & Capture Screenshots → Compare & Fix Mismatches → Final 10-Point Report
```

## Phase 1: Requirement Understanding & Read-Only Analysis

1. Inspect relevant screens, widgets, navigation, models, state management, repositories, and API contracts (**read-only**; zero file edits).
2. Present a **Requirement-Understanding Report** covering:
   - **A. What I understand**
   - **B. Existing application behaviour**
   - **C. What will change**
   - **D. What must remain unchanged**
   - **E. Unresolved requirements** (ask at most ONE focused clarification question if genuinely needed; do not invent requirements).

## Phase 2: Propose & Explain the Design

Before generating any artwork, explain the concrete proposal across:
- **3.1 Visual identity:** direction, personality, colour palette, typography, surfaces, borders, shadows, radii, hierarchy.
- **3.2 Layout architecture:** header composition, main content placement, component arrangement, scroll physics, bottom nav, responsive behaviour.
- **3.3 Interaction design:** tap/selection/expansion/collapse, search, navigation transitions, loading, empty, and error states.
- **3.4 Technical understanding:** reused components, redesigned widgets, live data sources, preserved logic, technical constraints.

## Phase 3: Generate Original Design Image (`image-generator`)

- Always generate a high-resolution original design concept via the `image-generator` subagent (never skip with text, wireframes, Dart snippets, or current app screenshots).
- Render **every requested screen** (use side-by-side layouts when comparing screens helps, or separate images to preserve clarity).
- Use realistic Nyaya Mitra legal content, navigation, search fields, cards, badges, selected states, and empty states—never random placeholder layouts.
- When depicting Indian institutional assets (Sansad Bhavan, Supreme Court, High Courts, State Emblem of India), require authentic Indian references and clearly distinguish the generated concept preview from the verified real photography assets used in Phase 7 implementation.
- If image generation fails/is unavailable, explain the limitation honestly and **stop** without implementing code.

## Phase 4: Explain the Generated Image

Describe the actual generated image across:
1. **Header**
2. **Main visual components**
3. **Colour system**
4. **Typography**
5. **Interactions**
6. **Functional mapping** (live statutory data connections)
7. **Important design decisions**

Ask the user to review the image. Do **not** request implementation approval prematurely unless the user indicates the design is final.

## Phase 5: Feedback & Iteration Loop

Whenever changes are requested:
1. Identify exact critique and affected elements.
2. Preserve all user-approved elements (header, selector, palette, etc.) unless asked to change them.
3. Never repeat a rejected motif (e.g., washed-out gold, tiny hero imagery, generic white flat cards).
4. Generate a **NEW revised image**, explain what changed, and wait for feedback.

## Phase 6: Explicit Design Approval Gate

Do **NOT** touch source files until receiving explicit implementation authorization (e.g., *"I approve this image. Implement exactly this design."* or *"Proceed with implementation."*). Clarify any ambiguous response.

## Phase 7: Faithful Implementation (Developer Role)

Treat the **final approved image as the visual source of truth**:
- Match composition, proportions, colours, gradients, borders, shadows, radii, bundled typography (`PlayfairDisplay`, `Lora`, `NotoSansTelugu`), iconography, and authentic verified photographic/emblem assets (`frontend/assets/images/`).
- Implement real interactive Flutter widgets using existing repositories, controllers, and APIs—never overlay the concept image or hardcode mock content.
- Keep `color: null` whenever `gradient:` is used inside `BoxDecoration` (never combine `Colors.transparent` + `gradient` under Skia/CanvasKit).
- Keep edits tightly scoped; never modify `backend/data/lexindia.db`, workbooks, canonical JSON, or unrelated pages.

## Phase 8: Live Screenshot Verification & Final Report

Code compilation alone is not completion. Verify rendered UI directly:
1. Ensure local backend is running at `http://127.0.0.1:8000` (check health; do not alter DB).
2. Build web profile so localhost HTTP works without relaxing `kReleaseMode` HTTPS security:
   ```powershell
   cd c:\Users\ashis\Desktop\nyaya-mitra\frontend
   flutter build web --profile --dart-define=API_BASE_URL=http://127.0.0.1:8000
   ```
3. Serve `frontend/build/web` locally (and stop any temporary HTTP daemon after verification), capture screenshots covering **mobile + desktop dimensions**, **default states**, **expanded states**, **interactive selections**, and **empty states**.
4. Inspect screenshots side-by-side against the final approved image (`1. Overall layout` through `12. Responsive behaviour`), fix all visual discrepancies, and re-run `flutter analyze`, `flutter test`, and backend tests after the final edit.
5. Present the **10-Section Final Implementation Report**:
   1. Original requirements understood
   2. Final approved design reference used
   3. Screens implemented
   4. Main visual elements implemented
   5. Functional behaviour preserved
   6. Source files modified
   7. Assets added or changed
   8. Tests executed and actual results
   9. Screenshot comparison results (with actual verified screenshots)
   10. Remaining issues or limitations
