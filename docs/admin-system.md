# Administration is native Android

The admin website has been replaced by native Flutter screens. No /admin/ website is served.
Open Profile > Admin panel using the existing verified Google or email session.
Content Admin sees their own requests; Main Admin sees all requests, differences,
review controls, account statistics, and suspension/deletion actions.
Open any section and tap Edit to use structured content templates and a reader preview.
Approved edits sync to the device and remain available offline.

Apply Alembic migration 0006_content_review before deploying the backend.
Assign an existing active, verified account using its public account ID:

    python backend/scripts/set_admin_role.py NM000300 admin
    python backend/scripts/set_admin_role.py NM000301 content_admin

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
