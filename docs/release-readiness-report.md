# Nyaya Mitra release readiness

**Decision: hold production sign-off.** Local checks cover the core app. Real email and Google sign-in passed against staging on web and against production on the signed Android APK, including on a physical realme P4 Pro 5G. The owner confirmed that production is Android-only. Sign-off still requires resolving or accepting the hosted API stall and completing the remaining Android acceptance checks.

## Native Android admin update

The owner changed the product requirement to Android only. Administration now opens inside the application from Profile > Admin panel and each section's Edit button. The external website and launcher dependency have been removed. Existing Google and email sessions authorize native requests; Google-only administrators do not need a separate password.

Native screens include scoped request history, author and reason, before/proposed differences, approval/rejection, account statistics, and suspension/deletion with confirmation. The section editor provides heading, text, subsection, clause, and subclause templates with automatic markers and a reader preview. Unsent edits prompt before leaving. Approved-content sync and offline caching are retained.

Local validation: 39 backend tests passed against a fresh disposable local PostgreSQL database. Six new native widget/template checks passed. Full Flutter regression: 333 tests passed; Flutter analysis reports no issues. Real production content approval and destructive account actions have not been exercised on user data. The phone disconnected before replacement installation; the earlier website-link APK on the phone is not the new native-admin build. Commit `4894b00` was pushed to GitHub and Render subsequently returned HTTP 200 with an empty approved-content feed. This confirms the new backend endpoint is deployed without publishing test legal text. Initial CI exposed SDK drift (the unpinned newer Flutter version deprecated existing Material imports) and a startup connection-reset race; CI now pins the locally tested Flutter 3.47.7 and retries container readiness errors within a fixed limit. The follow-up CI run passed all 333 Flutter tests and backend/container checks, but Android compilation exposed the runner default Java 25 incompatibility with Gradle 8.14; the workflow now explicitly selects Java 21 for Flutter.

The final native-admin release APK was built successfully and its v2 signature verified. File: `apks/Nyaya-Mitra-native-admin-release.apk`. SHA-256: `F9F50D25E43B2F31A258B54AED74AB686C8B14FD1F5F5191FE3D10B01E665781`. The final editor correction passed Flutter analysis and the six focused admin checks. Installation is pending because ADB lists no connected phone. GitHub/Render updates do not replace the APK already installed on a device.

Production smoke checks: approved feed HTTP 200; unauthenticated admin stats and requests HTTP 401; retired `/admin/` website HTTP 404. No production account was suspended or deleted, and no test legal edit was published.

Final GitHub CI run [52674970814](https://github.com/Ashish7n/nyaya-mitra/actions/runs/52674970814) passed all three jobs for source commit `300b664`: Flutter formatting, analysis, 333 tests and Android debug compilation; 39 backend tests; and container build/startup smoke checks. The signed APK above contains the same application source (the subsequent commits only adjusted CI and documentation). All changes are pushed to `origin/main`. The working phone acceptance checklist is in [admin-system.md](admin-system.md).

## Admin account provisioning follow-up

Applied migration `0006_content_review` to the configured remote account database. Assigned and independently reread account `NM000303` as `content_admin` and account `NM000305` as `admin`, following the owner's explicit account selections. Both accounts are active and email verified; each role change has an `operator_role_change` security event. The local environment label is staging; this operation alone does not establish which hosted services share that database.

At provisioning, the Main Admin account had Google login only and no password credential. This was a limitation of the former website; the native Android panel uses the existing Google session. No password was created or changed.

The production host returned HTTP 404 for both `/admin/` and `/api/v1/content/approved` after provisioning. The new backend must be deployed before the phone's admin links and approved-content sync can work against production. Database role assignment is complete; live admin acceptance is not complete.

Built the signed release APK with the production API URL and verified its APK Signature Scheme v2 signature. Saved it as `apks/Nyaya-Mitra-admin-release.apk`. ADB installed it successfully as an in-place update on the connected realme phone (`b985d80c`), without uninstalling or clearing app data. This verifies build, signing, and installation; it does not constitute a new login or admin workflow acceptance test.

## Hosted follow-up — 2026-12-29

| Check | Result |
|---|---|
| Production API root | Three later requests returned 200 in about 0.40–0.77 seconds. The original 25-second stall was not reproduced on production during this follow-up. |
| Preview API root | One request completed TLS in 0.078 seconds and timed out after 35 seconds with zero bytes received. Two subsequent requests returned 200. |
| Hosting evidence | Render lists both API services as Free, in Virginia, and displays an idle spin-down warning on both. Preview application logs show successful root responses after the probes. The logs inspected did not establish a process-start timestamp for either timed-out request. |
| Real staging Google and email | Both passed using a release-mode web client on port 7357 connected to the Render staging API. The tester received and entered a real verification email code. Independent email and password login from a fresh session opened Home and showed a Verified account in Settings. After the original localhost session was signed out, Google opened its real account prompt and returned to Home. The profile was Active and Verified, and Active Sessions loaded the current Nyaya Mitra Web session from the staging API. The project has no hosted staging frontend, so final web origins and Android still need their own checks. |
| Production client scope | The owner confirmed Android only. Render hosts the API and its production allowlist is set to none. Hosted browser sign-in is outside this release scope. |
| Physical Android negative auth and recovery | The current Google session's sign-out action returned the phone to the signed-out welcome screen. The corresponding production logout request returned HTTP 200, confirming server-side current-session revocation. A deliberately wrong password was rejected in the app with “Invalid email or password” and in production logs with HTTP 401. The reset request returned 202, the tester received the email and entered its code, the verification endpoint returned 200, and the phone displayed “Password updated.” The new password signed in successfully. The production profile showed Verified and Active Sessions listed the current phone. |
| Back navigation after password recovery | The tester reported that Android Back reopened Login after successful sign-in. Recovery opened a second Login route above the original. The fix returns to the existing Login screen and removes the recovery routes. The widget regression verifies that only one Login remains and that Back returns to the screen that opened it. Flutter analysis and all four auth widget tests passed. The rebuilt signed APK installed on the realme phone and retained its verified session. Repeating the full reset and Back sequence on the updated phone remains open. |
| Signed production Android | APK signature verified using scheme v2. The compiled x86-64 app targets the production Render API. Live email/password and Google sign-in both passed on the dedicated emulator. Each login opened Home, showed a Verified profile, and listed the emulator as the current device in production Active Sessions. |
| Physical phone and Google Play | The owner confirmed that the public listing for in.nyayamitra.app belongs to someone else and chose the signed APK for the phone test. Both email/password and Google sign-in passed on the physical realme P4 Pro 5G. For each method, the app returned to Home and production Active Sessions listed the current phone. After Google sign-in, the production profile showed Active and Verified. This evidence is for the sideloaded signed APK. No Play-distributed login result is recorded. [Public Google Play listing](https://play.google.com/store/apps/details?id=in.nyayamitra.app) |
| Container | The root and bundled Section 42 both returned 200 under local production configuration. CI now runs the same smoke check in Docker. The image run remains pending in CI because this workstation lacks Docker and WSL. |

The root handler returns a fixed response with no PostgreSQL, SQLite, or provider calls. Both APIs are on a tier that spins down when idle. This is the leading explanation for the long first requests, although an individual timeout has not been matched to a process start. Render showed a $7/month always-on option per service. The owner chose to keep both services on Free compute, so idle startup latency remains a release risk. [Render service behavior](https://render.com/docs/faq#why-is-my-free-service-sometimes-slow-to-respond)

The code now exposes app-side time to response headers as the origin entry of the Server-Timing header on the root check. It also logs responses that take at least one second to start using the route template and response status, without query strings or request data. After deployment, compare that origin timing with external time to first byte and Render startup events. A long external wait with a short origin time points to delay before the request reached the app. A long origin time shifts investigation to application scheduling and handler work. The hosted fix remains unverified until the deployment evidence identifies the cause and a retest passes.

## Test evidence

- 326 Flutter tests passed and static analysis reported zero issues.
- 37 backend tests passed with disposable PostgreSQL, including an Alembic upgrade, downgrade, and re-upgrade. One Starlette TestClient deprecation warning remains.
- The new loopback test used real HTTP, Uvicorn, PostgreSQL, and an in-memory email inbox. Registration returned 202. Unverified login returned 403 and a wrong password returned 401. The captured email code verified successfully, correct credentials opened an authenticated profile, and the profile rejected a request without a token.
- Backend tests also cover lockout, OTP expiry and reuse, resend cooldown, provider rejection, refresh, password reset and change, revocation, suspension, and deletion. Email-provider responses and Google identity inputs use controlled fixtures.
- Web release smoke checks in the prior pass exercised guest access, all three laws, numeric and keyword search, accessible typing, Telugu reading, bookmarks, and reload persistence. The signed Android APK opened Section 42 through guest search on a fresh emulator. Flutter source changes in this pass are tests.
- This pass added UI coverage for a rejected profile update, session-list failure and recovery, and the standalone Reading History screen. The widget suite uses controlled responses or bundled data.

## Screen acceptance matrix

| Screen | Exercised locally | Remaining release acceptance |
|---|---|---|
| Welcome and startup | Guest entry, returning guest, account entry points, narrow layout and real Google sign-in on staging web, signed Android emulator and physical phone | Chooser cancellation, revoked-session recovery, and Play build verification if published |
| Home | Law navigation, recent and saved cards, empty and offline data | Cold launch on a low-end physical device |
| Explore | BNS, BNSS, BSA, chapter browsing, numeric and keyword search, accessible typing | Deployed fallback, disconnection and retry on device |
| Section detail | English/Telugu, translation fallback, bookmarks, history, navigation error and retry | Section boundaries and Telugu rendering on signed device builds |
| Bookmarks | Save, open, remove, empty state and persistence | Upgrade over the previous installed release |
| Reading history | Empty state, recorded visit and exact provision navigation | Device storage failure and persistence after upgrade |
| Settings | Theme, language, persistence, account navigation and narrow layout | OS theme change and text size on target devices |
| About | Attribution and disclaimers, back navigation, dark and narrow layout | Content-owner source and translation review |
| Email login | Wrong-password and success in widgets. Unverified, wrong-password, success and authenticated profile over real local HTTP. Verified password login against staging web, signed Android emulator and physical phone. | Offline recovery and production wrong-password feedback |
| Registration | Form validation, accepted submission and verification handoff. Backend duplicate and delivery-failure cases | Real mailbox delivery and provider outage response |
| Email verification | Code paste, countdown, invalid and valid code, resend. Backend expiry and reuse | Mail delivery latency and screen-reader code entry |
| Forgot password | Reset request and code-screen navigation. Backend unknown-account and provider failure handling | Real mail and timeout messaging |
| Reset OTP | Code entry, backspace, invalid code and valid handoff | Expired mail code and resend on deployed staging |
| Reset password | Validation, successful reset and return to login. Backend session invalidation | Old password rejected and new password accepted on both clients |
| Account profile | Guest and registered states, account ID and navigation. Backend rejects invalid and suspended sessions | UI recovery with a real expired session |
| Edit profile | Server rejects update, previous profile stays intact, retry saves | Network disconnect and recovery on staged device |
| Active sessions | Initial fetch fails, refresh recovers, other session is revoked | Two devices, current-session revocation and sign-out-all propagation |
| Change password | Widget success and backend current-password and session-policy cases | Wrong-password feedback and session state on deployed staging |
| Delete account | Confirmation gating and widget deletion. Backend rejects invalid confirmation and failed reauthentication | Disposable staging deletion followed by blocked credentials and sessions |

## Backend speed

The first production HTTPS GET completed TLS in 0.11 seconds and timed out after 25 seconds with zero response bytes. Three subsequent GETs succeeded in 0.682 seconds for the root, 0.626 seconds for the 100-section list, and 0.558 seconds for Section 42. A separate header check confirmed the current host already serves gzip. The small sample confirms an intermittent stall. It does not establish a hosted percentile or determine whether the stall came from startup, queueing, or an upstream problem.

The local benchmark used 40 requests per row with four workers against single-process Uvicorn and bundled SQLite. It measured gzip-negotiated wire body bytes and client-observed latency. This change closes SQLite connections after public reads and adds gzip for public legal responses. Account responses bypass that middleware.

| Route | Before p50 / p95 | After p50 / p95 | Before / after bytes |
|---|---:|---:|---:|
| Root | 9.3 / 14.9 ms | 6.5 / 16.2 ms | 63 / 63 |
| BNS chapters | 47.3 / 58.5 ms | 45.5 / 63.7 ms | 17,088 / 3,360 |
| BNS 100 sections | 106.8 / 190.1 ms | 110.5 / 137.6 ms | 524,159 / 119,659 |
| BNS keyword search | 78.2 / 103.6 ms | 80.7 / 91.7 ms | 167,574 / 41,119 |
| BNS Section 42 Telugu | 28.1 / 32.2 ms | 26.7 / 33.0 ms | 1,851 / 655 |

The large list sent 77% fewer bytes locally. The median did not improve. The current edge already compresses responses, so the local byte reduction does not predict a hosted speed-up. The benchmark script is in [backend/scripts/benchmark_public_api.py](../backend/scripts/benchmark_public_api.py).

## Release work in order

| Priority | Work | Sign-off evidence |
|---|---|---|
| P0 | Rotate the database password exposed in the earlier pytest traceback and update deployment secrets. | Previous password disabled, new connections verified. |
| P0 | Correlate the hosted stall with Render startup, restart and resource events. Monitor first-byte timing and responses during idle and warm periods. If logs confirm sleeping or startup delays, use an always-on service and remeasure. | First-byte distributions and error rates over a representative window. |
| P0 | Complete auth acceptance on a physical Android device using the intended distribution build. Exercise wrong-password feedback, password reset and delivery, relogin, revocation, and deletion with disposable accounts. | Real provider and device outcomes for the remaining success and failure paths. |
| P1 | Measure login by stage. Track request queueing, pool wait, query time, password verification, token issuance, and external provider time where applicable. Compare API and database regions before tuning workers and pool limits. | Staging traces and per-endpoint p50/p95. |
| P1 | Introduce a compatible summary response for browsing clients, fetch full bilingual text on detail, and cache versioned public data if the freshness policy permits it. | Smaller payload with equivalent ranking, navigation, pagination and translation results. |
| P1 | Build and run the backend container with deployment-like settings, verify health checks and rehearse restore and rollback. Install the Visual Studio C++ toolchain if Windows is a release target. | Container and target build evidence, migration and restore logs. |
| P1 | Finish the screen matrix on staging Web and signed Android on a physical device. Check success, validation, empty state, offline, timeout and retry where applicable. | Recorded outcome for every case and retests for defects. |

Provisional staging targets are warm public-read p95 under 500 ms, verified email-login p95 under 1.5 seconds excluding email delivery, and under 1% unexpected errors at an agreed test load. Confirm these targets using representative traffic and network conditions.
