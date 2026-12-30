# Administration is native Android

The admin website has been replaced by native Flutter screens. No /admin/ website is served.
Open Profile > Admin panel using the existing verified Google or email session.
Content Admin sees their own requests; Main Admin sees all requests, differences,
review controls, account statistics, and suspension/deletion actions.
Open any section and tap Edit to use structured content templates and a reader preview.
Approved edits sync to the device and remain available offline.

Apply Alembic migration 0006_content_review before deploying the backend.
Normal signups start at NM000301. For an empty installation only, bootstrap
the first verified account with `python backend/scripts/set_admin_role.py NM000301`.
After that, use Profile > Admin panel > Accounts > Change access. Only a
verified Main Admin can assign access to another verified active account.
Main Admin IDs are 001–040, Content Admin 041–150 and tester 151–300.
Testers have reader permissions. Changing access assigns a new public ID,
keeps the same internal account and signs out its sessions.

A password credential is not required for Google accounts. Role authorization is
checked against the database on every request. Account suspension and deletion
require a sign-in within five minutes, the target ID, and an operator reason.

## Phone acceptance checklist

1. Install the native-admin signed APK as an update, then sign in with the designated admin account.
2. Open Profile > Admin panel. Content Admin sees My requests; Main Admin also sees Statistics and Accounts.
3. Open a section, tap Edit, and add the numbered template. Fill the text and reason, preview, then submit.
4. Check that Content Admin sees the pending request while ordinary readers still see the published content.
5. Sign in as Main Admin, inspect the author, reason and differences, then approve or reject the intended request.
6. Connect a reader device to sync approved content, then disconnect and reopen the same section to check offline reading.

Only submit real legal changes after checking their wording. Use disposable accounts for suspension and deletion testing.

## Profile search and traffic

Use Accounts to search verified and unverified profiles by name, email or NM ID.
Search terms travel in a POST body to keep them out of URL logs. Only Main Admin
can search accounts, change roles or view the Statistics and Traffic tabs.

Apply Alembic revision `0007_daily_traffic` before starting the updated API.
The two Render hostnames select production and staging respectively. Other deployments
use TRAFFIC_SOURCE, their Render hostname or local.
Run with ASGI lifespan enabled. Each worker batches counts for up to 30 seconds
and flushes on graceful shutdown. An abrupt stop can lose the last batch.

The seven-day report uses India time. API counts include background sync and
exclude health checks, admin calls and preflights. Timing measures the server
interval to response headers. Missing request totals mean no report for that day.
Registrations and successful sign-ins include only events tagged with the same
source. Earlier unlabelled events are excluded. Unique sign-ins count distinct accounts per day. Offline activity
and individual page views are outside this report.
