from datetime import timedelta
from uuid import uuid4

from fastapi.testclient import TestClient

from app.core.jwt_tokens import create_access_token
from app.db.account_models import User, UserSession, utcnow
from app.db.pg_database import get_pg_session_factory
from main import app


def account(role, number, settings):
    with get_pg_session_factory()() as db:
        user = User(public_user_id=f"NM{number:06}", display_name=role,
                    email=f"admin-test-{number}@example.com", role=role, email_verified=True)
        db.add(user)
        db.flush()
        session = UserSession(user_id=user.id, refresh_token_hash=uuid4().hex,
                              expires_at=utcnow() + timedelta(hours=1))
        db.add(session)
        db.flush()
        token, _ = create_access_token(user_id=user.id, session_id=session.id,
                                       role=user.role, settings=settings)
        db.commit()
    return {"Authorization": f"Bearer {token}"}


def test_content_review_and_visibility(staging_auth_settings):
    main = account("admin", 301, staging_auth_settings)
    editor = account("content_admin", 302, staging_auth_settings)
    other = account("content_admin", 303, staging_auth_settings)
    reader = account("user", 304, staging_auth_settings)
    client = TestClient(app)
    section = "/api/v1/admin/content/bns/103/en"
    queue = "/api/v1/admin/requests"
    public = "/api/v1/content/approved"

    assert client.get(section, headers=reader).status_code == 403
    assert client.get(section, headers=editor).json()["base_id"] is None
    document = {"heading": "Reviewed heading", "blocks": [
        {"kind": "text", "text": "Opening line."},
        {"kind": "subsection", "marker": "(1)", "text": "Subsection."},
        {"kind": "clause", "marker": "(a)", "text": "Clause."},
        {"kind": "subclause", "marker": "(i)", "text": "Subclause."},
    ]}
    payload = {"document": document, "reason": "Corrected layout"}
    first = client.post(section, headers=editor, json=payload)
    second = client.post(section, headers=other, json=payload)
    assert first.status_code == second.status_code == 201
    revision = first.json()
    assert revision["before"]["heading"] != document["heading"]
    assert client.get(public).json() == []
    assert [row["id"] for row in client.get(queue, headers=editor).json()] == [revision["id"]]
    assert len(client.get(queue, headers=main).json()) == 2
    assert client.get("/api/v1/admin/stats", headers=editor).status_code == 403
    path = f"{queue}/{revision['id']}/review"
    assert client.post(path, headers=editor, json={"action": "approve"}).status_code == 403
    assert client.post(path, headers=main, json={"action": "approve"}).status_code == 200
    assert client.post(path, headers=main, json={"action": "reject"}).status_code == 409
    stale = f"{queue}/{second.json()['id']}/review"
    assert client.post(stale, headers=main, json={"action": "approve"}).status_code == 409
    assert client.post(stale, headers=main, json={"action": "reject", "note": "Outdated"}).status_code == 200
    published = client.get(public).json()
    assert len(published) == 1 and published[0]["document"]["heading"] == document["heading"]
    assert published[0]["document"]["blocks"][-1]["marker"] == "(i)"
    assert client.get(section, headers=editor).json()["base_id"] == revision["id"]
    assert client.get("/admin/").status_code == 404


def test_main_admin_accounts(staging_auth_settings):
    main = account("admin", 301, staging_auth_settings)
    editor = account("content_admin", 302, staging_auth_settings)
    reader = account("user", 303, staging_auth_settings)
    client = TestClient(app)
    path = "/api/v1/admin/accounts/NM000303"
    suspend = {"action": "suspend", "confirmation": "NM000303", "reason": "Test suspension"}
    assert client.post(path, headers=editor, json=suspend).status_code == 403
    assert client.post(path, headers=main, json=suspend).json()["status"] == "suspended"
    assert client.get("/api/v1/users/me", headers=reader).status_code == 403
    assert client.post(path, headers=main, json={**suspend, "action": "delete"}).json()["status"] == "deleted"
    rows = client.get("/api/v1/admin/accounts", headers=main).json()
    deleted = next(row for row in rows if row["id"] == "NM000303")
    assert deleted["display_name"] == "Deleted User"
    assert deleted["email"].endswith("@anonymized.invalid")
