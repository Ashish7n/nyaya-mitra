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
